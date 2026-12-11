![Lecture Sync](docs/banner.png)

# Lecture Sync

Live lecture transcription for a whole class, running **on-device by default**
on ordinary Android phones.

One phone sits under the teacher's desk and listens. Every student's phone
shows the words as they are spoken. Anyone can fix a mistake, and the app
learns that correction for that teacher — so the same word comes out right
tomorrow.

Built for a classroom with no Wi-Fi, no data, and old phones.

---

## What it does

| | |
| --- | --- |
| **Offline** | Speech recognition runs on the phone by default. Internet is needed to download models. |
| **Live** | Words appear as the teacher speaks, each tagged with its time. |
| **Shared** | Students join over the host phone's hotspot by scanning a QR code. |
| **Replayable** | Tap any word to hear that moment of the lecture again. |
| **Learns** | Corrections become boosted words and auto-fixes, per teacher. |
| **Skips** | Hold the pause button to stop recording during off-topic talk. |
| **Private by default** | Audio stays on-device unless you configure an online transcription endpoint. Audio is deleted the next day. |

## Requirements

- Android 7.0 or newer (`minSdk 24`). Tested on a Snapdragon 720G.
- Flutter **3.22 or newer** (this project is pinned to packages that still
  support Dart 3.4 — see [Version pins](#version-pins)).
- About 150 MB free on the phone, plus roughly 60 MB per hour of lecture audio
  kept overnight.

## Setup

```bash
flutter pub get
flutter run --release -d <your-device>
```

`--release` matters. In debug mode the speech model is far too slow to keep up
with live speech, and the app will look broken.

### Android build settings

In `android/app/build.gradle`, inside `android { }`:

```groovy
    compileSdk 34
    ndkVersion "25.1.8937393"

    compileOptions {
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = '17'
    }
    defaultConfig {
        minSdk 24
        targetSdk 34
    }
```

In `android/settings.gradle`:

```groovy
    id "com.android.application" version "8.3.2" apply false
    id "org.jetbrains.kotlin.android" version "1.9.24" apply false
```

In `android/gradle/wrapper/gradle-wrapper.properties`:

```properties
distributionUrl=https\://services.gradle.org/distributions/gradle-8.7-bin.zip
```

Anything older than AGP 8 fails to compile the audio recorder plugin.

### Build the APK

```bash
flutter build apk --release --split-per-abi
```

Install `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.
For the latest published release APK, see
[GitHub Releases](https://github.com/roshanm21/Lecture-Sync-App/releases/latest).

To build the release app bundle for Google Play:

```bash
flutter build appbundle --release
```

## First run

1. **MODELS** → download a speech model (needs internet, this once).
   The app recommends a model based on the phone's RAM: 20M INT8 for low-memory
   phones, 70M INT8 for mid-range phones, and 70M full precision for phones
   with at least 8 GB RAM. These are recommendations; performance varies by device.
2. **TEACHERS** → rename the slots to your teachers.
3. For each teacher, **Add from book (PDF)** → pick their textbook. The app
   pulls out the subject's technical words so the model expects them.
4. Host phone: turn on its **mobile hotspot** → **HOST** → pick teacher →
   **OPEN DESK MODE**.
5. Students: connect Wi-Fi to that hotspot → **JOIN CLASS** → scan the QR code.
6. One student taps **BE CONTROLLER** to get start/stop and hold-to-pause.
7. On the host, tap the moon icon for a black screen. Double-tap to wake.

### Where to put the host phone

This decides your accuracy more than any setting in the app.

- An open shelf under the desk, microphone facing where the teacher stands.
  Not inside a closed drawer.
- On a cloth or foam pad, so knocks on the desk are not recorded as thuds.
- On a charger. It runs the mic, the model and the hotspot all day.
- Ask the teacher first.

A ₹200 clip-on microphone plugged into the host is the cheapest accuracy
upgrade available.

## How it works

```
Host phone (under the desk)                 Student phones
───────────────────────────                 ──────────────
mic → sherpa-onnx ─── words ──▶ live transcript
          │                                 tap word → replay
   audio saved (mu-law)         ◀── edits ── fix a word / ✓ a sentence
          │
   corrections → boosted words + auto-fixes (per teacher)
          └──── (audio, correct text) ────▶ training clips
```

- **Recognition**: [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)
  streaming Zipformer, int8, running on the phone's CPU.
- **Group**: a WebSocket server inside the host app, over its own hotspot.
  No server, no internet.
- **Storage**: SQLite for text, raw mu-law for audio (about 58 MB per hour),
  deleted the next day.
- **Hold-to-pause**: captured audio is processed immediately; pausing stops
  new capture and closes the current sentence without discarding buffered audio.
- **Online transcription**: Settings can optionally send each completed WAV
  sentence to a configured endpoint using multipart field `audio`; the endpoint
  must return JSON containing a string `text` field.

## Making it more accurate

Three levers, in the order worth pulling:

1. **Choose the best available English model.** MODELS lists the installed
   sherpa-onnx streaming models.
2. **Feed each teacher's textbook.** TEACHERS → Add from book (PDF). Keep the
   list to a few hundred genuinely technical terms — boosting ordinary English
   causes false matches.
3. **Fine-tune on the teacher's voice.** Only once you have 5+ hours of
   corrected audio for that teacher. See [TRAINING.md](TRAINING.md).

Below about 2 hours of data, fine-tuning makes things *worse*: the model
memorises your few clips and forgets ordinary English. Correct diligently for
a month first; a class splitting the work across subjects builds it quickly.

## Storage

| | |
| --- | --- |
| App + engine | ~55 MB |
| One speech model | 46–75 MB |
| Lecture audio | ~58 MB/hour, deleted next day |
| Text + timestamps | ~2.5 MB per day, kept |
| Training clips | ~16 MB per 2 hours, until exported |

Student phones that only watch keep the text, not the audio.

## Project layout

```
lib/
  main.dart                  app entry
  core/
    services.dart            app-wide services, settings, edit/learn/replay
    db.dart                  SQLite: teachers, rules, lectures, segments, clips
    models.dart              Word / Segment / Lecture / Teacher / Rule
    asr_engine.dart          sherpa-onnx recognizer, tokens → timed words
    model_manager.dart       model downloads, teacher packs
    audio_store.dart         lecture audio, WAV clip cutting
    learning.dart            auto-fix rules, sentence re-alignment
    pdf_terms.dart           textbook PDF → subject vocabulary
  net/
    group_net.dart           WebSocket server/client, QR join code
    host_session.dart        desk phone: mic → model → segments → group
    client_session.dart      student phone: live view, edits, controller
  ui/                        retro theme, 3D buttons, transcript view
  screens/                   home, host, join, live, lectures, teachers,
                             models, training, book terms
tools/                       training scripts (run on a laptop, not the phone)
```

## Version pins

This project targets Flutter 3.22 / Dart 3.4. These are the newest versions of
each package that still support it — do not bump them without upgrading
Flutter first:

| Package | Pin | Why |
| --- | --- | --- |
| `record` | `^5.2.1` | 6.x needs Dart 3.5 |
| `mobile_scanner` | `5.2.3` | 6+ demands Android SDK 36 |
| `share_plus` | `^10.1.4` | 11+ changed the API |
| `file_picker` | `^8.3.2` | 8.3.3+ pulls `win32` needing Dart 3.5 |
| `syncfusion_flutter_pdf` | `29.1.38` | newer needs Dart 3.7 |
| `archive` | `>=3.6.0 <5.0.0` | both majors work |

Also: `dependency_overrides: record_linux: ^1.1.0` — `record` 5.2 pulls an
older Linux plugin that will not compile, even though Android never uses it.

## Troubleshooting

| Message | Fix |
| --- | --- |
| `Build failed due to use of deleted Android v1 embedding` | the `android/` folder is incomplete — regenerate it with `flutter create --platforms android .` |
| `Sealed classes are not supported as program classes` | AGP too old — move to AGP 8.3.2 + Gradle 8.7 |
| `Inconsistent JVM-target compatibility (1.8 and 17)` | set both `compileOptions` and `kotlinOptions` to 17 |
| `One or more plugins require a higher Android NDK version` | add `ndkVersion "25.1.8937393"` |
| `requires Android SDK version 36` | pin `mobile_scanner: 5.2.3` |
| `RecordLinux is missing implementations` | add the `record_linux` override above |
| Gradle download times out | download the zip in a browser and point `distributionUrl` at `file:///path/to/gradle-8.7-bin.zip` |
| `Dart library 'dart:ui' is not available` | you ran `dart main.dart` — use `flutter run` |
| Students cannot join | they are not on the host's hotspot, or the hotspot has client isolation enabled |

## Limits

- English models only. Hindi or heavy Hinglish needs a different base model.
- The host must stay on the app screen. There is no background service yet.
- If the host phone dies mid-lecture, no other phone takes over automatically.
- One hotspot handles roughly 8–10 phones.
- Corrections made on a student phone after leaving the group stay on that
  phone. Correct while connected, or on the host.
- Check your college's rules on recording lectures before using it.

## Credits

- Speech recognition: [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)
  and [icefall](https://github.com/k2-fsa/icefall) (Apache-2.0)
- Fonts: Press Start 2P and VT323 (SIL Open Font License)
