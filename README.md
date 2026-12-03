# Lecture Sync

Offline live lecture transcription for a class group.

- One **host phone** under the teacher's desk records and transcribes live (on-device, no internet).
- Every student phone **joins by QR code** over the host's hotspot and sees the text live.
- Each word has a timestamp: **tap a word** to hear that moment again (same day only).
- **Long-press a word** (or ✎ a sentence) to fix it. Fixes are learned per teacher:
  - fixed words are **boosted** in the very next sentence (hotwords)
  - the same fix made 2× becomes an **auto-correction**
  - fixed / ✓ sentences are saved as **training clips** (audio + correct text)
- **Hold-to-pause** (on the host or the controller student's phone) skips off-topic talk. Slide up to lock. Pressing also drops the last 2 s.
- Lecture audio is deleted the next day; text and training clips stay.

---

## 1. Put the files in a Flutter project

Needs **Flutter 3.27 or newer** (`flutter --version`).

```bash
flutter create --org com.roshan --platforms android lecture_sync
```

Then copy from this folder into the project, replacing what's there:

| Copy this | To |
| --- | --- |
| `lib/` (whole folder) | `lecture_sync/lib/` |
| `assets/` (whole folder) | `lecture_sync/assets/` |
| `pubspec.yaml` | `lecture_sync/pubspec.yaml` (if your project has another name, keep your own `name:` line; the code uses only relative imports) |
| `android/app/src/main/AndroidManifest.xml` | same path |

Then open `android/app/build.gradle.kts` (or `build.gradle`) and set:

```kotlin
minSdk = 24
```

(`record` needs 24; a Snapdragon 750G phone runs Android 10+, so this is fine.)

Then:

```bash
cd lecture_sync
flutter pub get
```

If Gradle complains about the NDK version, copy the exact `ndkVersion = "..."` line it prints into `android/app/build.gradle.kts` inside `android { }`.

## 2. Run on your phone with wireless debugging (VS Code)

1. Phone: Settings → Developer options → **Wireless debugging** ON → *Pair device with pairing code*.
2. Mac terminal (same Wi-Fi):
   ```bash
   adb pair <ip>:<pairing-port>     # enter the 6-digit code
   adb connect <ip>:<debug-port>    # the port shown on the Wireless debugging screen
   flutter devices                  # your phone should be listed
   ```
3. VS Code: pick the phone in the bottom-right device selector → **Run → Start Debugging** (or `flutter run`).

Speech is slow in debug mode. To test real speed, use `flutter run --release`.

## 3. Build the APK

```bash
flutter build apk --release --split-per-abi
```

Install `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (the right one for Snapdragon 750G).
For one APK that runs on any phone: `flutter build apk --release` (bigger file).

## 4. First use

1. **MODELS** → Download **English small 20M** (~46 MB, needs internet once).
   Direct link (files are downloaded one by one from here):
   https://huggingface.co/csukuangfj/sherpa-onnx-streaming-zipformer-en-20M-2023-02-17/tree/main
   Mirror used automatically if Hugging Face is blocked: `hf-mirror.com`.
   The *English medium* model (~75 MB) is more accurate but slower.
2. **TEACHERS** → rename the 7 slots to your teachers.
3. Host phone: turn on **mobile hotspot** → **HOST** → pick teacher → **OPEN DESK MODE**.
4. Students: connect Wi-Fi to that hotspot → **JOIN CLASS** → scan the QR.
5. One student taps **BE CONTROLLER** → gets START/STOP and the hold-to-pause button.
6. Host phone: tap the moon icon for a black screen (double-tap to wake). Keep it on a charger.

## 5. Training a teacher's model (on your laptop / Colab)

1. Fix mistakes and tick ✓ on correct sentences (on any phone while connected, or later on the host phone).
2. **TRAINING** → Export → you get `train_<teacher>_<date>.zip` with `wavs/*.wav` (16 kHz) and `transcripts.tsv`.
3. Fine-tune the base model with icefall (k2-fsa) using that data, export to ONNX, and quantize to int8.
   This app doesn't include the training script.
4. Put the exported files in a public folder (e.g. a Hugging Face repo) with a `pack.json`:
   ```json
   {
     "id": "sharma-v1",
     "name": "Sharma v1",
     "encoder": "encoder.int8.onnx",
     "decoder": "decoder.onnx",
     "joiner": "joiner.int8.onnx",
     "tokens": "tokens.txt",
     "modelType": "zipformer"
   }
   ```
   (Add `"bpeVocab": "bpe.vocab"` if you changed the vocabulary. Otherwise the bundled one is used.)
5. **MODELS** → Install from URL → paste the folder URL (for Hugging Face: `https://huggingface.co/<you>/<repo>/resolve/main/`).
6. **TEACHERS** → open the teacher → pick the new model.

## Files

```
lib/
  main.dart                    app start
  core/
    services.dart              app-wide services, settings, edit/learn/clip/replay
    db.dart                    SQLite tables (teachers, rules, lectures, segments, clips)
    models.dart                Word / Segment / Lecture / Teacher / Rule
    asr_engine.dart            sherpa-onnx streaming recognizer + hotwords, tokens -> words
    model_manager.dart         model download links, install, teacher packs
    audio_store.dart           lecture audio (mu-law, 58 MB/h), WAV clip cutting
    learning.dart              auto-correction rules, sentence re-alignment, hotwords
  net/
    group_net.dart             WebSocket server/client over hotspot, QR join code
    host_session.dart          desk phone: mic -> 2 s buffer -> model -> segments -> group
    client_session.dart        student phone: live view, edits, controller
  ui/
    theme.dart                 black + dark green, pixel fonts
    widgets.dart               3D buttons, hold-to-pause, panels, dialogs, scanlines
    transcript_view.dart       live / saved transcript with tap & long-press
  screens/                     home, host, join, client live, lectures, teachers, models, training
assets/
  fonts/                       Press Start 2P + VT323 (SIL Open Font License)
  model/bpe.vocab              vocabulary for hotwords (English models above)
android/app/src/main/AndroidManifest.xml   permissions (mic, network, camera)
```

## Known limits (v1)

- Tested against the packages' source code, not compiled yet: expect to fix a small thing or two on the first `flutter run`.
- English models only. Hindi/Hinglish needs a different base model.
- The host must stay on the app screen (screen is kept awake; use the black screen). No background recording service yet.
- If the host phone dies mid-lecture, start desk mode again on another phone (there's no automatic takeover).
- Corrections made on a student phone after leaving the group stay on that phone only. Make training corrections while connected, or on the host phone.
- One hotspot handles about 8–10 phones reliably.
- Speech recognition runs on the UI thread. It's fine with the small model; if the UI stutters with the medium model, set CPU threads to 1–2 in TRAINING → settings.
