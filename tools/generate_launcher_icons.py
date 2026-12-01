"""Regenerates the Android launcher icons.

Two variants exist (the app swaps between them with activity-aliases, see
AndroidManifest.xml + AppIconService):
  default  assets/icon/app_icon.png        -> ic_launcher*
  pink     assets/icon/app_icon_pink.png   -> ic_launcher_pink*  (Pink theme)

Run from the project root (needs Pillow and numpy):

    pip install pillow numpy
    python tools/generate_launcher_icons.py          # both variants
    python tools/generate_launcher_icons.py pink     # only the Pink variant

Why this exists: flutter_launcher_icons produced the adaptive-icon
foreground at 48-192 px. Android draws that layer into a 108 dp canvas, i.e.
108/216/324/432 px (x2.25 larger than what was supplied), so the system
stretched a small bitmap and the logo looked soft and tiny. This script
sizes every layer for the canvas it is actually drawn into, and centres the
logo by its real artwork instead of by the image's (uneven) margins.

Output (all under android/app/src/main/res/):
  mipmap-*dpi/ic_launcher_foreground.png  adaptive foreground, 108 dp canvas
  mipmap-*dpi/ic_launcher.png             legacy icon (Android < 8, some
                                          launchers / installers)
  values/colors.xml                       ic_launcher_background is set to the
                                          source's own background colour so
                                          there is no visible seam
"""
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / 'android' / 'app' / 'src' / 'main' / 'res'

# name -> (source image, mipmap base name, colour resource for the background)
VARIANTS = {
    'default': ('app_icon.png', 'ic_launcher', 'ic_launcher_background'),
    'pink': ('app_icon_pink.png', 'ic_launcher_pink',
             'ic_launcher_pink_background'),
}

# density -> multiplier relative to mdpi
DENSITIES = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0}

# Adaptive layer: 108 dp canvas, system keeps a 66 dp circle (radius 33 dp).
# The logo's farthest point from its centre is placed at 32 dp.
ADAPTIVE_CANVAS_DP = 108
ADAPTIVE_RADIUS_DP = 32
# Legacy icon: 48 dp square; logo fits in a circle of 88% of the side so it
# survives any launcher mask (circle, squircle, rounded square).
LEGACY_CANVAS_DP = 48
LEGACY_RADIUS_FRACTION = 0.44


def measure(im: Image.Image):
    """Centre of the artwork's bounding box and its farthest ink pixel."""
    a = np.asarray(im).astype(int)
    ink = a.min(axis=2) < 235
    ys, xs = np.nonzero(ink)
    cx = (xs.min() + xs.max()) / 2
    cy = (ys.min() + ys.max()) / 2
    radius = float(np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2).max())
    border = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]])
    bg = tuple(int(v) for v in np.median(border, axis=0))
    return cx, cy, radius, bg


def render(im, cx, cy, radius, bg, size_px, radius_px):
    scale = radius_px / radius
    w, h = round(im.width * scale), round(im.height * scale)
    resized = im.resize((w, h), Image.LANCZOS)
    canvas = Image.new('RGB', (size_px, size_px), bg)
    canvas.paste(resized, (round(size_px / 2 - cx * scale),
                           round(size_px / 2 - cy * scale)))
    return canvas


def set_color(name, hexbg):
    colors = RES / 'values' / 'colors.xml'
    text = colors.read_text(encoding='utf-8')
    pattern = r'(<color name="%s">)[^<]*(</color>)' % re.escape(name)
    if re.search(pattern, text):
        new = re.sub(pattern, r'\g<1>' + hexbg + r'\g<2>', text)
    else:
        new = text.replace(
            '</resources>',
            '    <color name="%s">%s</color>\n</resources>' % (name, hexbg))
    if new != text:
        colors.write_text(new, encoding='utf-8', newline='')


def generate(variant):
    src_name, base, color_name = VARIANTS[variant]
    im = Image.open(ROOT / 'assets' / 'icon' / src_name).convert('RGB')
    cx, cy, radius, bg = measure(im)
    print(f'[{variant}] artwork centre=({cx:.0f},{cy:.0f}) '
          f'radius={radius:.0f}px background={bg}')

    for name, mult in DENSITIES.items():
        folder = RES / f'mipmap-{name}'
        folder.mkdir(parents=True, exist_ok=True)

        fg = round(ADAPTIVE_CANVAS_DP * mult)
        render(im, cx, cy, radius, bg, fg, ADAPTIVE_RADIUS_DP * mult).save(
            folder / f'{base}_foreground.png', optimize=True)

        legacy = round(LEGACY_CANVAS_DP * mult)
        render(im, cx, cy, radius, bg, legacy,
               LEGACY_RADIUS_FRACTION * legacy).save(
            folder / f'{base}.png', optimize=True)
        print(f'  {name}: foreground {fg}px, legacy {legacy}px')

    hexbg = '#%02X%02X%02X' % bg
    set_color(color_name, hexbg)
    print(f'{color_name} =', hexbg)


def main():
    wanted = sys.argv[1:] or list(VARIANTS)
    for v in wanted:
        if v not in VARIANTS:
            sys.exit(f'unknown variant {v!r}; choose from {list(VARIANTS)}')
        generate(v)


if __name__ == '__main__':
    sys.exit(main())
