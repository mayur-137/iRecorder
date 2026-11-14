# iRecorder changelog

The version is set in `pubspec.yaml` as `version: X.Y.Z+N`.
- `X.Y.Z` is the version name shown on the phone.
- `N` is the build number (Android `versionCode`). It must go up by 1 for every APK installed over another.
- Bump `Z` for fixes, `Y` for new features.

## 1.0.0 (build 1) - 2026-11-14 (release)
First release.

- Records internet calls (WhatsApp, WhatsApp Business, Google Meet, Zoom, Instagram, and any other calling
  app if switched on) with Nothing Recorder, both voices, started and stopped by itself.
- Call detection from Android's audio mode (`MODE_IN_COMMUNICATION`) and the call notification. A start needs
  1.5 s of call and a stop 3 s without it, so short blips are ignored.
- SIM calls are skipped while the phone line is busy.
- Blinking red dot in the status bar, at the right of the battery, while recording. It is also what lets
  Android give Nothing Recorder the microphone when the record card is pressed from the background; without
  "Display over other apps" your own voice may be missing. The app reports when the microphone is silenced.
- No foreground service and no notification: the call monitor runs inside the notification listener and
  reacts to audio-mode changes. No polling and no timers while idle.
- Quick Settings tile "Record call" and a "Record now" button for manual recording.
- Per-app switches and an "other calling apps" switch.
- Modern Material 3 UI: status card with a pulsing recording indicator and timer, Setup checklist that
  collapses to "All set", Preview button for the dot, Logs screen.
- New logo: red recording dot with ripple rings in a white circle (adaptive and themed launcher icon,
  Quick Settings tile icon, in-app header).
- Cleans up the "Watching for calls" notification that earlier test builds left behind.

Known limits: Meet, Zoom, Instagram and Bluetooth earbuds / smartwatch calls are not tested yet, video-call
screen recording is not implemented, and the release APK is signed with the Android debug key.
