"""Builds the looping ambient sounds that ship in assets/sounds/.

Run from the project root (needs numpy and ffmpeg with libvorbis):

    pip install numpy
    python tools/ambient_sounds.py synth            # (re)generate all built-in sounds
    python tools/ambient_sounds.py synth rain fire  # only some of them
    python tools/ambient_sounds.py prep my_cafe.wav --name cafe --seconds 45
    python tools/ambient_sounds.py check            # measure every file in assets/sounds

Provenance: everything `synth` produces is generated from random noise by this
script, so there are no third-party recordings and no licence obligations.
`prep` is for REAL recordings you add later (e.g. a CC0 cafe ambience): it
trims, cross-fades the seam so the loop is gapless, sets the level and encodes
OGG. Keep a note of each recording's source and licence next to the original.

Why the sounds are mono 32 kHz Ogg Vorbis: ~200-450 KB per minute instead of
~3.8 MB for stereo 44.1 kHz WAV, and ambience does not need more.

Steady noise is the hardest thing for a lossy codec: at Vorbis quality 3 the
white / pink / brown files came out with ~7 % "spectral holes" (bins far below
their neighbours, heard as a watery, swirling hiss) against ~0.8 % in the clean
signal. Quality 7 brings that back to the clean figure, so the noises are
encoded at 7 (see QUALITY below). `check` prints the figure for every file.

Seamless loops: every sound is built with circular (FFT) filtering and
wrap-around event placement, so the last sample flows into the first one
without a click. `prep` achieves the same with an equal-power cross-fade.
"""
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np

SR = 32000
OUT_DIR = Path("assets/sounds")

# (file name, seconds, target A-weighted RMS in dBFS, Vorbis quality). Matching the A-weighted
# level (not the raw RMS) keeps white / brown / rain at a similar *perceived*
# loudness. -27.3 dB(A) is what white noise at -26 dBFS RMS measures. The levels
# come from calculation, not from listening: the in-app slider covers the rest.
SOUNDS = {
    "rain": ("rain.ogg", 60, -27.0, 3),
    "waves": ("waves.ogg", 60, -27.0, 3),
    "fire": ("fire.ogg", 60, -28.0, 3),
    "white": ("white_noise.ogg", 30, -27.5, 7),
    "pink": ("pink_noise.ogg", 30, -27.0, 7),
    "brown": ("brown_noise.ogg", 30, -27.0, 7),
}


# ---------------------------------------------------------------- DSP helpers
def fft_filter(x, lo=None, hi=None, tilt_db_per_oct=0.0, order=3):
    """Circular band-pass with an optional spectral tilt (periodic by design)."""
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = f[1]
    gain = np.ones_like(f)
    if lo:
        gain *= 1 - 1 / (1 + (f / lo) ** (2 * order))
    if hi:
        gain *= 1 / (1 + (f / hi) ** (2 * order))
    if tilt_db_per_oct:
        gain *= (f / 1000.0) ** (tilt_db_per_oct / 6.0206)
    spec *= gain
    spec[0] = 0
    return np.fft.irfft(spec, n)


def norm(x):
    return x / (np.max(np.abs(x)) + 1e-12)


def smooth_noise(n, rng, rate_hz, depth=1.0):
    """Slow random curve in [0, 1] with ~rate_hz changes per second (periodic)."""
    y = fft_filter(rng.normal(size=n), hi=rate_hz, order=2)
    y = (y - y.min()) / (y.max() - y.min() + 1e-12)
    return 1 - depth + depth * y


def periodic_lfo(n, cycles, phase=0.0):
    t = np.arange(n) / n
    return np.sin(2 * np.pi * (cycles * t + phase))


def add_event(buf, start, ev):
    """Add `ev` at `start`, wrapping past the end so the loop stays seamless."""
    n = len(buf)
    idx = (start + np.arange(len(ev))) % n
    np.add.at(buf, idx, ev)


def burst(rng, length, lo, hi, decay_ms):
    t = np.arange(length) / SR
    env = np.exp(-t / (decay_ms / 1000.0))
    env[: max(1, int(0.0004 * SR))] *= np.linspace(0, 1, max(1, int(0.0004 * SR)))
    noise = rng.normal(size=length)
    spec = np.fft.rfft(noise)
    f = np.fft.rfftfreq(length, 1 / SR)
    mask = np.ones_like(f)
    if lo:
        mask *= f > lo
    if hi:
        mask *= f < hi
    return np.fft.irfft(spec * mask, length) * env


def a_weight(n):
    """A-weighting magnitude per rfft bin (IEC 61672), 0 dB at 1 kHz."""
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = 1
    ra = (12194 ** 2 * f ** 4) / (
        (f ** 2 + 20.6 ** 2) * np.sqrt((f ** 2 + 107.7 ** 2) * (f ** 2 + 737.9 ** 2)) * (f ** 2 + 12194 ** 2))
    return ra * 10 ** (2 / 20)


def level(x, a_db, max_rms_db=-16.0, peak=0.93):
    """Remove inaudible sub-bass, set the A-weighted level, cap the raw RMS."""
    x = fft_filter(x, lo=30, order=3)
    n = len(x)
    a_rms = np.sqrt(np.mean(np.fft.irfft(np.fft.rfft(x) * a_weight(n), n) ** 2)) + 1e-12
    gain = 10 ** (a_db / 20) / a_rms
    gain = min(gain, 10 ** (max_rms_db / 20) / (np.sqrt(np.mean(x ** 2)) + 1e-12))
    x = x * gain
    x = np.tanh(x * 1.4) / 1.4  # transparent soft limiter for rare peaks
    m = np.max(np.abs(x))
    if m > peak:
        x = x * (peak / m)
    return x


# ------------------------------------------------------------------- sounds
def noise_color(n, rng, power, corner=1.0):
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = 1
    fe = np.maximum(f, corner)  # flat below `corner`
    spec = (rng.normal(size=f.size) + 1j * rng.normal(size=f.size)) * fe ** (-power / 2)
    spec[0] = 0
    return norm(np.fft.irfft(spec, n))


def make_rain(secs, rng):
    n = SR * secs
    bed = fft_filter(rng.normal(size=n), lo=700, hi=9000, tilt_db_per_oct=-3)
    bed *= 1 + 0.12 * periodic_lfo(n, 3, 0.2) + 0.08 * periodic_lfo(n, 7, 0.6)
    drops = np.zeros(n)
    for _ in range(int(secs * 70)):  # fine drops
        ln = int(rng.uniform(0.003, 0.012) * SR)
        amp = rng.lognormal(mean=-1.2, sigma=0.7)
        add_event(drops, int(rng.integers(0, n)), amp * burst(rng, ln, 2000, 8000, 3.0))
    for _ in range(int(secs * 7)):  # heavier drips on a surface
        ln = int(rng.uniform(0.012, 0.03) * SR)
        amp = rng.uniform(0.5, 1.2)
        add_event(drops, int(rng.integers(0, n)), amp * burst(rng, ln, 800, 3500, 7.0))
    x = norm(bed) * 0.8 + norm(drops) * 0.8
    return x


def make_waves(secs, rng):
    n = SR * secs
    rumble = fft_filter(rng.normal(size=n), lo=50, hi=450, tilt_db_per_oct=-3)
    hiss = fft_filter(rng.normal(size=n), lo=1200, hi=7000, tilt_db_per_oct=-2)
    env = np.zeros(n)
    t = np.arange(n) / SR
    period = secs / round(secs / 9.0)  # ~9 s per swell, whole number per loop
    for i in range(int(round(secs / period))):
        centre = (i + 0.5) * period + rng.uniform(-1.2, 1.2)
        rise, fall = rng.uniform(2.0, 3.2), rng.uniform(4.0, 6.0)
        d = ((t - centre + secs / 2) % secs) - secs / 2  # circular distance
        swell = np.where(d < 0, np.exp(-(d / rise) ** 2), np.exp(-(d / fall) ** 2))
        env += rng.uniform(0.65, 1.0) * swell
    env = norm(env)
    delay = int(0.7 * SR)
    foam = np.roll(env, delay) ** 1.6  # foam hiss trails the crest
    x = norm(rumble) * (0.25 + 0.75 * env) + 0.55 * norm(hiss) * foam
    return x


def make_fire(secs, rng):
    n = SR * secs
    roar = fft_filter(rng.normal(size=n), lo=60, hi=420, tilt_db_per_oct=-3)
    flame = fft_filter(rng.normal(size=n), lo=180, hi=1500)
    flicker = smooth_noise(n, rng, rate_hz=6.0, depth=0.8)
    base = norm(roar) * 0.55 + norm(flame) * flicker * 0.35
    cr = np.zeros(n)
    k = 0
    while k < secs * 14:  # small crackles, often in short clusters
        start = int(rng.integers(0, n))
        for j in range(int(rng.integers(1, 4))):
            ln = int(rng.uniform(0.0008, 0.004) * SR)
            amp = rng.lognormal(mean=-1.0, sigma=0.8)
            add_event(cr, (start + int(j * rng.uniform(0.01, 0.05) * SR)) % n, amp * burst(rng, ln, 2500, None, 0.9))
            k += 1
    for _ in range(int(secs * 0.8)):  # bigger pops
        ln = int(rng.uniform(0.01, 0.028) * SR)
        amp = rng.uniform(1.4, 2.6)
        s = int(rng.integers(0, n))
        add_event(cr, s, amp * burst(rng, ln, 900, 6500, 4.5))
        add_event(cr, (s + int(rng.uniform(0.02, 0.06) * SR)) % n, 0.35 * amp * burst(rng, ln, 900, 6500, 3.0))
    return base + 0.9 * norm(cr)


def make_white(secs, rng):
    """White noise without the harsh top octave: flat to ~3 kHz, then a gentle
    1.5 dB/octave tilt and a soft cut above 11 kHz. Still reads as "white"."""
    x = noise_color(SR * secs, rng, 0)
    return fft_filter(x, hi=11000, tilt_db_per_oct=-1.5, order=2)


def make_pink(secs, rng):
    """Pink noise (equal energy per octave), band-limited to 40 Hz - 12 kHz."""
    x = noise_color(SR * secs, rng, 1, corner=40)
    return fft_filter(x, lo=40, hi=12000, order=2)


def make_brown(secs, rng):
    """Deep noise that still carries enough mid body to be heard on a phone
    speaker (true brown, 1/f^2, is almost all below 200 Hz, which phone speakers
    cannot reproduce). Spectrum falls ~5.4 dB/octave instead of 6."""
    x = noise_color(SR * secs, rng, 1.8, corner=150)
    return fft_filter(x, lo=45, hi=6000, order=2)


BUILDERS = {
    "rain": make_rain,
    "waves": make_waves,
    "fire": make_fire,
    "white": make_white,
    "pink": make_pink,
    "brown": make_brown,
}


# ----------------------------------------------------------------------- I/O
def write_wav(path, x):
    pcm = np.clip(x * 32767, -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def encode_ogg(x, out_path, quality=3):
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / "x.wav"
        write_wav(wav, x)
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-c:a", "libvorbis",
             "-q:a", str(quality), "-ar", str(SR), "-ac", "1", str(out_path)],
            check=True,
        )


def decode(path):
    """Any audio file -> mono float array at SR (via ffmpeg)."""
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / "x.wav"
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", str(path), "-ac", "1", "-ar", str(SR),
             "-c:a", "pcm_s16le", str(wav)],
            check=True,
        )
        with wave.open(str(wav), "rb") as w:
            raw = w.readframes(w.getnframes())
    return np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0


def make_loop(x, seconds, fade_seconds=3.0):
    """Gapless loop of `seconds` from a longer recording (equal-power seam)."""
    fade = int(fade_seconds * SR)
    length = int(seconds * SR)
    if len(x) < length + fade:
        raise SystemExit(
            f"Need at least {seconds + fade_seconds:.0f}s of audio, got {len(x) / SR:.1f}s")
    body, tail = x[:length], x[length:length + fade]
    t = np.linspace(0, np.pi / 2, fade)
    out = body.copy()
    out[:fade] = body[:fade] * np.sin(t) + tail * np.cos(t)
    return out


# ------------------------------------------------------------------ commands
def cmd_synth(names):
    names = names or list(SOUNDS)
    for name in names:
        if name not in SOUNDS:
            raise SystemExit(f"Unknown sound '{name}'. Choose from: {', '.join(SOUNDS)}")
        fname, secs, rms_db, quality = SOUNDS[name]
        rng = np.random.default_rng(sum(map(ord, name)) * 7919)  # fixed seed: reproducible output
        x = level(BUILDERS[name](secs, rng), rms_db)
        encode_ogg(x, OUT_DIR / fname, quality=quality)
        print(f"{fname:18} {secs:>3}s  q{quality}  {(OUT_DIR / fname).stat().st_size / 1024:6.0f} KB")


def cmd_prep(args):
    if not args:
        raise SystemExit("usage: ambient_sounds.py prep <input> --name <id> [--seconds 45] [--dba -27]")
    src = args[0]
    opts = {args[i]: args[i + 1] for i in range(1, len(args) - 1, 2)}
    name = opts.get("--name")
    if not name:
        raise SystemExit("--name is required (becomes assets/sounds/<name>.ogg)")
    seconds = float(opts.get("--seconds", 45))
    rms_db = float(opts.get("--dba", -27))
    x = make_loop(decode(src), seconds)
    x = level(x, rms_db)
    out = OUT_DIR / f"{name}.ogg"
    encode_ogg(x, out, quality=int(opts.get("--quality", 5)))
    print(f"{out}  {out.stat().st_size / 1024:.0f} KB  (remember: add an AmbientSound entry, an ARB label and the credit)")


def spectral_holes(x):
    """Percent of FFT bins far below their own neighbourhood (-15 dB against the
    local average of +-16 bins), so a sloped spectrum does not count. Clean noise
    gives ~1-2 %; a lossy encode that starves the signal gives several times that."""
    n, hop, half = 1024, 512, 16
    win = np.hanning(n)
    frames = np.array([x[i:i + n] * win for i in range(0, len(x) - n, hop)])
    db = 10 * np.log10(np.abs(np.fft.rfft(frames, axis=1)) ** 2 + 1e-12)
    csum = np.cumsum(np.pad(db, ((0, 0), (half + 1, half)), mode="edge"), axis=1)
    local = (csum[:, 2 * half + 1:] - csum[:, :-(2 * half + 1)]) / (2 * half + 1)
    local = local[:, : db.shape[1]]
    return float(np.mean(db < local - 15) * 100)


def seam_score(x):
    """How much louder the 2 ms around the loop point is in the high band than
    the same band elsewhere (1.0 = indistinguishable, a click is well above 3)."""
    y = fft_filter(np.concatenate([x, x]), lo=6000, order=2)
    w = int(0.002 * SR)
    seam = np.sqrt(np.mean(y[len(x) - w:len(x) + w] ** 2))
    parts = [np.sqrt(np.mean(y[i:i + 2 * w] ** 2)) for i in range(w * 4, len(y) - w * 6, w * 2)]
    return float(seam / (np.median(parts) + 1e-12))


def cmd_check(_args):
    for path in sorted(OUT_DIR.glob("*.ogg")):
        x = decode(path)
        print(f"{path.name:18} {len(x) / SR:5.1f}s  holes {spectral_holes(x):5.2f} %  "
              f"seam x{seam_score(x):4.2f}  peak {20 * np.log10(np.max(np.abs(x)) + 1e-12):6.1f} dB")


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in ("synth", "prep", "check"):
        raise SystemExit(__doc__)
    {"synth": cmd_synth, "prep": cmd_prep, "check": cmd_check}[sys.argv[1]](sys.argv[2:])
