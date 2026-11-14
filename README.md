# iRecorder

Automatic recorder for internet calls (WhatsApp, Google Meet, Zoom, Instagram, ...) on **Nothing phones**.

Android does not let a normal app hear the other person in a call. Nothing's own Recorder is a system app and
can, so iRecorder does not record anything itself: it notices that a call has started, presses Nothing
Recorder's record button for you, and stops and saves when the call ends. Both voices end up in Nothing
Recorder.

Built with **Flutter** (UI) and **Kotlin** (call detection and the Nothing Recorder trigger).
Current version: see [`pubspec.yaml`](pubspec.yaml) and [`CHANGELOG.md`](CHANGELOG.md).

> Not affiliated with Nothing Technology. It relies on how the Nothing Recorder app works today and can stop
> working after an update of that app.

---

## What it does

- **Records internet calls by itself.** A call is detected from Android's audio mode and the call
  notification; there is nothing to press.
- **Both voices.** The other person (the phone's playback) and you (the microphone).
- **Blinking red dot in the status bar**, at the right of the battery, while a call is being recorded.
- **Choose which apps** are recorded: WhatsApp, WhatsApp Business, Meet, Zoom, Instagram, and a switch for
  any other calling app.
- **Manual record** from the app or from the Quick Settings tile "Record call".
- **Light on battery.** No foreground service and no notification: detection runs inside Android's own
  notification listener and reacts to audio-mode changes. Nothing runs on a timer while the phone is idle.
- **Logs screen** inside the app (what was detected and what iRecorder did), to find problems without a PC.

SIM (phone-line) calls are left alone: while a SIM call is active iRecorder does nothing, so it never
clashes with a dialer that records them.

## Requirements

- A Nothing phone with the **Nothing Recorder** app (`com.nothing.soundrecorder`). Developed and tested on a
  Nothing Phone (A001), Android 16, Nothing Recorder 4.0.3.
- Android 12 or newer (`minSdk 31`).

## Setup

Install the APK, open iRecorder and tap **Fix** on each row of the Setup card:

1. **Notification access**: lets iRecorder be told when a call starts and which app it belongs to.
2. **Display over other apps**: needed for the red dot, and **also needed so your own voice is recorded**
   (see below).
3. **Phone permission**: only used to tell a SIM call from an internet call.
4. *(Optional)* **Battery: Unrestricted**, if calls are ever missed on your phone.

Then leave **Auto-record calls** on. Recordings are saved by Nothing Recorder: open it to listen.

## How it works

1. `CallNotificationListener` (a notification listener, kept alive by Android itself) hosts `CallMonitor`.
2. `CallMonitor` listens for audio-mode changes. Internet calls put Android into `MODE_IN_COMMUNICATION`.
   A start needs the mode for 1.5 s and a stop needs it gone for 3 s, so short blips are ignored.
3. `Session` shows the red dot and calls `NothingRec`.
4. `NothingRec` asks Nothing's quick-record card provider
   (`content://com.nothing.soundrecorder.widget.quick_record`, card id `91`) for the card's tap action, a
   `PendingIntent` owned by Nothing Recorder, and sends it. That starts Nothing Recorder's internal
   recording. It is stopped with Nothing Recorder's own "save" broadcast.
5. It then checks that Nothing's microphone input is not silenced (`AudioRecordingConfiguration`) and reports
   a problem in the app if it is.

### Why the dot is more than a dot

If the card is pressed from the background, Android logs `Foreground service started from background can not
have ... microphone access` and silences Nothing Recorder's microphone, so only the other person is recorded.
When the real home-screen widget is tapped the sender is the visible launcher, and it works. iRecorder makes
itself visible the same way: the dot is a small window of its own, shown just before the card is pressed.
Without "Display over other apps", recordings still start but your own voice may be missing.

## Status

| | |
|---|---|
| WhatsApp audio call, both voices | Verified |
| Auto start / stop, dot, no notification, SIM calls skipped | Verified |
| Google Meet, Zoom, Instagram calls | Same mechanism, **not tested yet** |
| Bluetooth earbuds / smartwatch as the call device | **Not tested yet** |
| Video-call screen recording | **Not implemented yet** |

## Privacy and legal

- iRecorder never records audio itself and the release build does not request the Internet permission. It
  keeps no recordings and sends nothing anywhere.
- In many places recording a call needs the other person's consent. Check the rules where you live.

## Build

```
flutter pub get
flutter analyze
flutter build apk --release
```

The APK is `build/app/outputs/flutter-apk/app-release.apk`. The release build is currently signed with the
Android **debug** key (see `android/app/build.gradle.kts`): add your own keystore before distributing it.

## Debugging

- In the app: the Logs screen (top right).
- Which input is silenced during a call: `adb shell dumpsys audio` and look at the `rec start / update`
  lines (`silenced` / `not silenced`) for `com.nothing.soundrecorder`.
- Why a start was refused: `adb logcat | grep "Background started FGS"`.

## Project layout

```
android/app/src/main/kotlin/com/mstudio/irecorder/
  CallMonitor.kt    call start / end detection (audio-mode listener, no polling)
  Helpers.kt        notification listener (hosts the monitor) and the Quick Settings tile
  Session.kt        one recording at a time: start, stop, state, errors
  NothingRec.kt     starts / stops Nothing Recorder and checks that the microphone is not silenced
  OverlayDot.kt     the blinking red status-bar dot
  Prefs.kt          settings and the list of known calling apps
  AppLog.kt         small log file shown in the Logs screen
  MainActivity.kt   bridge between the Flutter UI and Kotlin
lib/                Flutter UI (home page, logs page, logo)
assets/logo/        logo (SVG + PNG)
```
