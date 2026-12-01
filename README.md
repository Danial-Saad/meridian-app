# Meridian

A local-first productivity app for Android, built with Flutter. Meridian puts
planning, tasks, habits, focus sessions and analytics in one place, and keeps
all of it on your device.

## Highlights

- **Private by design.** No account, no backend, no analytics SDK. Data lives
  on the device and the app's own manifest requests no `INTERNET` permission.
- **Planner.** A time-blocking day view with drag-to-reorder and resize, and a
  "Plan my day" wizard that schedules tasks around the busy times you enter.
- **Tasks.** Filter by date, category, status and priority; subtasks and
  recurring tasks.
- **Focus.** Pomodoro timers tied to a task, resilient to the app being
  backgrounded, with optional offline ambient sounds (rain, waves, fireplace,
  white / pink / brown noise) or a song of your own from the device.
- **Habits.** Streaks, best streak, and an honest history: missed days are
  shown as missed, a tappable month calendar lets you correct a day you
  forgot to log, and an optional duration goal ("day 34 of 90") tracks a
  commitment. Completion rates never penalise days before a habit existed,
  and an unfinished today is neither a hit nor a miss.
- **Analytics.** Custom-painted charts for focus, categories, completion and
  habit consistency, with Today / Week / Month ranges that agree with each
  other.
- **Resources.** A small library of links and references with cover images.
- **Backup.** Full JSON export and import; stored data is versioned and
  migrated forward (currently data version 3).
- **Alex.** The wolf mascot greets you in onboarding and shows up in the
  empty states, a thumbs up when the day is done.
- **"New version available" (Android).** Each time the app opens, a few seconds
  in, it asks Google Play whether a newer version was published
  (`lib/services/app_update_service.dart`, package `in_app_update`). If so a
  dialog offers "Update" / "Later" (at most once a day for the same version; a
  newer version is announced at once). "Update" lets Play download it in the
  background, then a banner says it is downloaded with a Restart button. Works
  only for a build installed from Google Play (internal / closed / production),
  and the new build needs a higher `versionCode` (the number after `+` in
  `pubspec.yaml`). Play shows the update to a device only after it has rolled
  the release out to it (can take hours). Does nothing on Windows, in a debug
  build or when installed with `adb`.
- **No overlapping tasks.** A task can be set "from 5:00 to 7:15" (pick the
  start and end time, or type the minutes: they stay in sync; an end earlier
  than the start means the next day). Saving a task whose time runs into one
  that is still going on is refused, with the clashing task named and a
  one-tap "Start at ..." for the first free time (`lib/utils/schedule_conflicts.dart`).
  Completed / skipped tasks never block anything, and editing an old task that
  already overlaps is not blocked unless its time changes. In the Planner a
  dropped block never starts inside a running one, and a banner offers to
  slide already-overlapping tasks apart.
- **Last-7-days "This week".** In Analytics (and in the Habits percentages) "This week"
  means the last 7 days, today included, not the calendar week: on a Tuesday it
  covers Tue, Mon, Sun, Sat, Fri, Thu, Wed. The "Week starts on" setting only
  sets the first column of the habit calendar.
- **Victory card (shareable).** When the day has a task done or some focus time,
  the Today screen offers "Share today's win": a dark, glassy 9:16 (story) or
  1:1 (post) card with the day's focus time, tasks, streak and habits, Alex and
  the app name (`lib/widgets/share/`). It is drawn as a widget and captured with
  a `RepaintBoundary` at 1080 px wide (`lib/services/victory_card_export.dart`),
  then saved to the gallery (package `gal`; a file in Downloads on desktop) or
  shared through the system share sheet (`share_plus`). The streak is days in a
  row with a task done or focus time (`lib/store/active_streak.dart`).
- **Calmer look.** Cards use a faint hairline (and, on light, a soft shadow)
  instead of the full-strength border: see `lib/theme/surfaces.dart` and
  `lib/widgets/shared/soft_card.dart`. The Today screen is built from them; the
  other screens still use the older bordered cards and can be moved over one by
  one. Dark-theme text is `0xFFE6EBF3` and the light page `0xFFF2F5FA` (both
  checked by `test/theme/contrast_test.dart`).
- **Guided tour.** Alex walks a new person through every screen, arrow by
  arrow. It opens by itself the first time the app is used (right after
  onboarding, or on the first launch of a version that has it; the "seen" flag
  is `meridian_has_seen_tour`, see `lib/services/tour_prefs.dart`) and can be
  replayed from Settings or with F1.
- **Three languages.** English, Arabic (full right-to-left layout) and
  Russian, plus light and dark themes.

## Architecture

```
lib/
  models/      Plain domain objects and JSON (de)serialisation
  store/       MeridianStore (Provider/ChangeNotifier), persistence and
               migrations, backup, and pure logic such as habit_math.dart
  analysis/    Analytics computations and the custom chart painters
  services/    Local notifications (exact alarms with an inexact fallback)
  screens/     One file per top-level screen
  widgets/     Reusable widgets, grouped by feature
  theme/       Colour tokens and theme controller
  l10n/        ARB sources and generated localisations
  utils/       Date, format and geometry helpers
```

Design choices worth knowing:

- **Rules live in pure functions.** How a habit day is classified, how a
  completion rate is counted and how goal progress is derived are plain
  functions in `store/habit_math.dart`, so every screen shares one definition
  and the rules are unit-tested without any UI.
- **Persistence is defensive.** Saved data is validated on load, migrated
  through explicit versioned steps, and parsed off the UI thread; a corrupt
  save is recovered rather than crashing the app.
- **Notifications fail soft.** A notification problem never blocks startup;
  exact alarms fall back to inexact scheduling if the permission is not granted.
- **Ambient sound is a small state machine.** `AmbientController` applies one
  rule (play when a sound is chosen, a focus session is running or the sound
  sheet is previewing, and the system has not interrupted us) and talks to an
  `AmbientEngine` interface, so the logic is unit-tested with a fake. The real
  engine (`flutter_soloud` + `audio_session`) starts lazily on first play and
  every failure degrades to "no sound", never to a broken Focus screen.

## Ambient sounds

- **Built-in sounds** are mono 32 kHz Ogg loops in `assets/sounds/` (about 2 MB
  in total), generated by `python tools/ambient_sounds.py synth`. They are made
  from random noise by that script, so there are no recordings and no licences
  to track. Rain, waves and fireplace are procedural approximations; replace
  them with real recordings when you have them (below). The three noises are
  encoded at Vorbis quality 7: at quality 3 steady noise comes out with a
  watery, swirling hiss (the codec starves it), so do not lower it.
  `python tools/ambient_sounds.py check` measures every file in the folder.
- **Adding a sound:** put real recordings through
  `python tools/ambient_sounds.py prep input.wav --name cafe --seconds 45`
  (trims, cross-fades the seam so the loop is gapless, sets the level, encodes
  Ogg), then add an `AmbientSound` entry in `lib/models/ambient_sound.dart`, a
  label in the three ARB files and in `ambientLabel`, and note the source and
  licence of the recording. `test/assets/sounds_test.dart` fails if a file and
  an entry get out of step. Ids are stored in settings and backups: never
  rename one.
- **The user's own songs** are picked with the system file picker and *copied*
  into the app's private folder (no storage permission, survives the original
  being moved). They are kept as a list (newest first, up to `kAmbientMaxTracks`
  = 15): tap one to select and play it, tap it again to play / pause, the bin
  removes it (after a confirmation) and deletes its copy. Adding the same file
  twice reuses the copy already stored. Each song remembers a **start point**:
  drag the slider under the selected song and release; focus sessions begin
  there and every repeat jumps back to it, not to 0:00. The list, titles and
  start points live in `UserSettings.ambientLibrary` (so they are in backups);
  a single song saved by an older build is migrated into the list on load.
  MP3, M4A/AAC, WAV, OGG, Opus and FLAC are accepted. Files stream from disk; if
  the platform cannot stream an M4A, files up to 20 MB are decoded into memory
  instead.
- **When it plays:** only while a focus session counts down. Pause, reset, skip,
  finish and the end of the session stop it with a short fade; breaks are
  silent. A phone call pauses it, a navigation prompt lowers it, and another
  app taking audio focus or unplugging headphones stops it until the next
  session.
- **Background limit:** there is no foreground service, so Android decides how
  long audio keeps playing after the screen locks (some phones cut it sooner
  than others). The engine schedules a stop at the session's end on its own
  clock, so the sound still ends on time. The "session finished" notification is
  likewise handed to the OS when a session starts (an exact alarm when the
  permission is granted, otherwise Android may deliver it late) and cancelled
  on pause, reset, skip, finish and completion, so it arrives even if the app
  was backgrounded. If audio dying on lock turns out to
  matter, the fix is a `mediaPlayback` foreground service, which also needs the
  `FOREGROUND_SERVICE_MEDIA_PLAYBACK` permission, a persistent notification and
  a declaration in Play Console.

## Development

Requires the Flutter SDK (Dart `>=3.3.0 <4.0.0`).

```
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter run
```

Continuous integration (`.github/workflows/ci.yml`) runs analysis and the full
test suite on every push and pull request.

## Windows and large screens

From 900 px wide (Windows, Chrome OS, tablets, a phone on its side) the bottom
bar gives way to a sidebar that lists all eight places, with the page title and
the actions that matter most (New task, Plan my day) above the page, and each
page fills the rest of the window. Below 1180 px the sidebar shrinks to icons.

Keyboard: `Ctrl+1` to `Ctrl+8` jump to a page, `Ctrl+N` starts a new task,
`F1` opens the guided tour, `F11` toggles full screen and `Esc` leaves it (the
header has a button for it too). Full screen uses the `window_manager` plugin and
is desktop only.

```
flutter create --platforms=windows .   # once, adds the windows/ folder
flutter run -d windows
flutter build windows --release        # build\windows\x64\runner\Release
```

Scheduled reminders are not available on Windows (the notification plugin has
no scheduler there); everything else works. `windows/runner/resources/app_icon.ico`
is the app icon; change the window title in `windows/runner/main.cpp`.

## Releasing

Signing uses an upload keystore that is **not** kept in the repository. Copy
`android/key.properties.example` to `android/key.properties`, fill it in, then
from PowerShell:

```
.\build_release.ps1 -Bundle      # dist\Meridian.aab for Google Play
.\build_release.ps1              # per-phone APKs for sideloading
```

Debug builds (`flutter run`, `flutter build apk --debug`) install as
`com.danialsaad.meridian.debug` with the name "Meridian Dev", so they can sit
on a phone next to the copy installed from Google Play.

Raise the build number in `pubspec.yaml` (`version: x.y.z+N`) for every upload;
Google Play requires each upload to have a higher version code than the last.
Settings -> About shows `kAppVersionName` / `kAppBuildNumber` from
`lib/constants.dart`: change them with the pubspec version (a test fails if
they drift apart). The Play package name (`applicationId`) must stay
`com.danialsaad.meridian` for an update to reach the existing listing; it is
set once in `android/app/build.gradle.kts` and must match the `namespace`, the
folder and `package` line of `MainActivity.kt`, and the manifest.
`android/` is generated by `flutter create` plus the committed manifest, Gradle
and ProGuard configuration. Launcher icons are produced by
`python tools/generate_launcher_icons.py`.
