# iRecorder

Automatic call recorder and call scheduler for **Nothing phones**. Records internet calls (WhatsApp, Google Meet,
Zoom, Instagram, ...) and SIM calls, and places scheduled calls for you. Google Phone stays your dialer.

Android does not let a normal app hear the other person in a call. Nothing's own Recorder is a system app and
can, so iRecorder does not record anything itself: it notices that a call has started, presses Nothing
Recorder's record button for you, and stops and saves when the call ends. Both voices end up in Nothing
Recorder.

Built with **Flutter** (UI) and **Kotlin** (call detection, the Nothing Recorder trigger, the scheduler).
Current version: see [`pubspec.yaml`](pubspec.yaml) and [`CHANGELOG.md`](CHANGELOG.md).

> Not affiliated with Nothing Technology. It relies on how the Nothing Recorder app works today and can stop
> working after an update of that app.

---

## What it does

- **Records internet calls and SIM calls by itself**, both voices. Nothing to press.
- **Blinking red dot in the status bar**, at the right of the battery, while a call is being recorded.
- **Choose what is recorded:** SIM calls (incoming / outgoing), and per app: WhatsApp, WhatsApp Business, Meet,
  Zoom, Instagram, plus a switch for any other calling app.
- **Scheduled calls.** Dial by itself or only remind. Repeat daily, on chosen weekdays, monthly (day 31 = last
  day) or every N days. Pick the SIM per call, or one SIM for all. Auto-redial when a call is not answered.
  Waits while you are on another call or the phone is in a pocket. A call is skipped when you talked to that
  person in the last 20 minutes. Import from an iCaller backup.
- **Manual record** from the app or from the Quick Settings tile "Record call".
- **Light on battery.** No foreground service while idle and no permanent notification: detection runs inside
  Android's own notification listener and reacts to audio-mode and phone-line changes. Nothing runs on a
  timer while the phone is idle.
- **Logs screen** inside the app (what was detected and what iRecorder did), to find problems without a PC.

## Requirements

- A Nothing phone with the **Nothing Recorder** app (`com.nothing.soundrecorder`). Developed and tested on a
  Nothing Phone (A001), Android 16, Nothing Recorder 4.0.3.
- Android 12 or newer (`minSdk 31`). Google Phone (or any dialer) as the default phone app.

## Setup

Install the APK, open iRecorder and tap **Fix** on each row of Setup (Home tab or Settings tab):

1. **Notification access**: lets iRecorder be told when a call starts and which app it belongs to.
2. **Display over other apps**: needed for the red dot, and **also needed so your own voice is recorded**
   (see below).
3. **Phone and call log**: SIM calls, placing scheduled calls, redial, SIM names.
4. **Notifications** and **Exact alarms**: countdown, reminders, and scheduled calls that fire on time.
5. *(Optional)* **Battery: Unrestricted**, if calls are ever missed on your phone.

Then leave **Auto-record calls** on. Recordings are saved by Nothing Recorder: open it to listen.

### Moving scheduled calls from iCaller

In iCaller create a backup (or use its daily auto-backup in `Documents/iCaller/Backups`). In iRecorder open
**Settings > Scheduled calls > Import from iCaller** and pick the file. Finished one-time calls are skipped and
every repeating call gets its next time. Then delete the schedules in iCaller (or uninstall it), otherwise both
apps would place the call.

## How it works

1. `CallNotificationListener` (a notification listener, kept alive by Android itself) hosts `CallMonitor`.
2. `CallMonitor` listens for audio-mode changes (internet calls put Android into `MODE_IN_COMMUNICATION`) and
   for the phone line (`TelephonyCallback`). A start needs the call for 1.5 s and a stop needs it gone for
   3 s, so short blips are ignored.
3. `Session` shows the red dot and calls `NothingRec`.
4. `NothingRec` asks Nothing's quick-record card provider
   (`content://com.nothing.soundrecorder.widget.quick_record`, card id `91`) for the card's tap action, a
   `PendingIntent` owned by Nothing Recorder, and sends it. That starts Nothing Recorder's internal
   recording. It is stopped with Nothing Recorder's own "save" broadcast.
5. It then checks that no call-audio capture is silenced (`AudioRecordingConfiguration`) and reports a problem
   in the app if one is.

Scheduled calls live in `ScheduledCalls` (JSON in the app's preferences) with exact alarms. At the due time
`PocketWaitService` counts down, waits for the right moment and then `TelecomManager.placeCall` hands the call
to the default dialer. `Redial` reads the call log after the call to see whether it was answered.

### Why the dot is more than a dot

If the card is pressed from the background, Android logs `Foreground service started from background can not
have ... microphone access` and silences Nothing Recorder's microphone, so only the other person is recorded.
When the real home-screen widget is tapped the sender is the visible launcher, and it works. iRecorder makes
itself visible the same way: the dot is a small window of its own, shown just before the card is pressed.
Without "Display over other apps", recordings still start but your own voice may be missing.

### SIM calls and Google Phone

iRecorder is not the dialer, so Android tells it a SIM call is on (`OFFHOOK`) when an outgoing call starts
dialing, not when it is answered. An incoming call is recorded from the answer, an outgoing call from dialing
(ringing included). A short unanswered call leaves a short recording in Nothing Recorder.

## Status

| | |
|---|---|
| WhatsApp audio call, both voices | Verified |
| SIM call (incoming and outgoing), both voices | Verified |
| Auto start / stop, dot, no permanent notification | Verified |
| Scheduled calls: alarm, countdown, SIM choice, repeat, redial, import, skip after a recent talk | Verified |
| Google Meet, Zoom, Instagram calls | Same mechanism, **not tested yet** |
| Bluetooth earbuds / smartwatch as the call device | **Not tested yet** |
| Flash messages (data SMS alerts) | UI preview only, **not connected yet** |
| Video-call screen recording | **Not implemented yet** |

## Privacy and legal

- iRecorder never records audio itself and the release build does not request the Internet permission. It
  keeps no recordings and sends nothing anywhere. The scheduled calls stay on the phone.
- Permissions: phone state / numbers / call phone / call log (SIM calls, placing calls, redial), notifications,
  exact alarms, overlay, boot completed, and Nothing's card permission.
- In many places recording a call needs the other person's consent. Check the rules where you live.

## Build

```
flutter pub get
flutter analyze
flutter build apk --release
```

The APK is `build/app/outputs/flutter-apk/app-release.apk`. The release build is currently signed with the
Android **debug** key (see `android/app/build.gradle.kts`): add your own keystore before distributing it.
Fonts (Doto, Space Grotesk, Space Mono) are bundled in `assets/fonts` under the SIL Open Font License
(`assets/fonts/licenses`).

## Debugging

- In the app: Settings > Logs.
- Which input is silenced during a call: `adb shell dumpsys audio` and look at the `rec start / update`
  lines (`silenced` / `not silenced`) for `com.nothing.soundrecorder`.
- Why a start was refused: `adb logcat | grep "Background started FGS"`.

## Project layout

```
android/app/src/main/kotlin/com/mstudio/irecorder/
  CallMonitor.kt         call start / end detection (audio mode + phone line, no polling)
  Helpers.kt             notification listener (hosts the monitor) and the Quick Settings tile
  Session.kt             one recording at a time: start, stop, state, errors
  NothingRec.kt          starts / stops Nothing Recorder and checks that nothing is silenced
  OverlayDot.kt          the blinking red status-bar dot
  ScheduledCalls.kt      scheduled calls: storage, repeat rules, alarms, placing calls, iCaller import
  PocketWaitService.kt   countdown, pocket and busy-line wait (runs only while a call waits)
  Redial.kt              redial of an unanswered scheduled call (call log based)
  Alarms.kt              exact-alarm helper
  Prefs.kt               settings and the list of known calling apps
  AppLog.kt              small log file shown in the Logs screen
  MainActivity.kt        bridge between the Flutter UI and Kotlin
lib/
  main.dart, theme.dart  app shell with the bottom bar, Nothing-style tokens
  app_model.dart         shared state (recorder status, scheduled calls, SIMs)
  models.dart            ScheduledCall and time formatting
  widgets.dart           Nothing-style components
  pages/                 home, schedule (+ new-call sheet), flash (preview), settings, logs
assets/logo/             logo (SVG + PNG)       assets/fonts/   bundled fonts and licenses
```
