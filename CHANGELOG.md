# iRecorder changelog

The version is set in `pubspec.yaml` as `version: X.Y.Z+N`.
- `X.Y.Z` is the version name shown on the phone.
- `N` is the build number (Android `versionCode`). It must go up by 1 for every APK installed over another.
- Bump `Z` for fixes, `Y` for new features.

## 1.1.1 (build 3) - 2026-12-14 (release)
- **Skip a scheduled call when you just talked to that person.** If the newest answered call with that number
  ended within the last 20 minutes, the scheduled call (or reminder) is dropped and a quiet notification says
  "Skipped call to <name>, you talked to them at <time>". If you are still on a call with them when it is due,
  it waits, and is checked again once that call ends (just before dialing). A repeating call only loses that
  one occurrence. "Call now" and the notification's Call button still call. Setting: Settings > Scheduled
  calls > "Skip if I just talked to them" (on by default). Uses the call log.
- Incoming SIM calls checked: recorded from the answer, stopped about 3 s after the call.
- The Flash tab is marked as a preview.

## 1.1.0 (build 2) - 2026-12-14 (release)
SIM-call recording, scheduled calls and a new look. Google Phone stays the dialer.

**SIM calls**
- Phone-line calls are recorded too, with the same Nothing Recorder trigger as internet calls. It follows the
  phone state (event driven, no polling); incoming calls are recorded from the answer, outgoing calls from
  dialing (a non-dialer app is not told when the other side answers, so ringing is included).
- Settings: record SIM calls on/off, incoming / outgoing.
- The "your voice is silenced" check now looks at every call-audio capture, not only internet-call ones.
- Fixed: a recording that finished starting after its call had already ended stayed on until the next call
  event; it now stops within 3 s.

**Scheduled calls** (ported from iCaller)
- Dial by itself (after a 5 s countdown, 10 s when locked, with Call now / Cancel) or only remind. Repeat:
  daily, days of the week, monthly (day 31 = last day), every N days; skip next, snooze, done, undo delete.
- The call is placed through the system (`TelecomManager.placeCall`), so Google Phone shows it. Choose the SIM
  per call or set one SIM for all scheduled calls; the SIM is shown next to the time. Optional speaker.
- Waits while you are on another call or the phone is in a pocket. Auto-redial of an unanswered scheduled
  call (tries 1-10, gap 5-60 s, decided from the call log). Alarms are exact and survive a reboot.
- Number from the phone's contact picker, or typed. Import from an iCaller backup file.
- Runs only while needed: no foreground service while idle (the waiting service lives from the due time to
  the call), no permanent notification.

**New UI**
- Nothing-style design: black / white, dot-matrix numbers (Doto), one red that only means "recording / alert",
  four tabs (Home, Schedule, Flash, Settings). Fonts are bundled, so the app needs no Internet.
- Home shows the status, the next scheduled call and what is missing in Setup.
- The Flash tab is a **preview**: sending and receiving are not connected yet.

New permissions: phone, phone numbers (SIM names), call phone, call log, notifications, exact alarms.

Known limits: Meet, Zoom, Instagram and Bluetooth earbuds / smartwatch calls are not tested yet, flash messages
are not connected yet, video-call screen recording is not implemented, a short unanswered call leaves a short
recording in Nothing Recorder, and the release APK is signed with the Android debug key.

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
