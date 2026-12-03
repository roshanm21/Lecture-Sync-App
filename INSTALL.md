# New look — where each file goes

Purple-on-white, solid surfaces, rounded corners, Poppins, plus the
Animus-style sync animation on launch.

Nothing in `core/`, `net/`, `db` or the other screens had to change: the old
colour and widget names (`Retro.green`, `RetroButton`, `RetroPanel` …) are all
still there, they just mean new things now.

## 1. Copy the files

Use the terminal, **not** Finder — dragging a folder in Finder replaces it
instead of merging, which is what wiped your project last time. The `/.` at
the end is what makes `cp` merge:

```bash
cd ~/Desktop/codding/Flutter_app_dev/lecture_sync     # your project

cp -R ~/Downloads/lecture_sync_ui/lib/.     lib/
cp -R ~/Downloads/lecture_sync_ui/assets/.  assets/
cp -R ~/Downloads/lecture_sync_ui/android/. android/
cp -R ~/Downloads/lecture_sync_ui/docs/.    docs/
```

What that lands:

| File | What it is |
| --- | --- |
| `lib/ui/theme.dart` | replaced — purple palette, Poppins, light theme |
| `lib/ui/widgets.dart` | replaced — solid rounded buttons, cards, dialogs |
| `lib/ui/sync_intro.dart` | **new** — the DNA animation, loader and page transition |
| `lib/ui/transcript_view.dart` | replaced — rounded sentence cards, status dot |
| `lib/main.dart` | replaced — plays the intro, then opens the app |
| `lib/screens/home_screen.dart` | replaced — new wordmark header |
| `lib/screens/host_screen.dart` | replaced — colour fixes only |
| `lib/screens/client_live_screen.dart` | replaced — colour fixes only |
| `assets/fonts/Poppins-*.ttf` | **new** — four weights |
| `android/.../mipmap-*/ic_launcher.png` | replaced — new app icon |
| `docs/banner.png`, `docs/logo_512.png`, `logo_1024.png` | for the README and anywhere else |

You can delete `assets/fonts/PressStart2P-Regular.ttf` and `VT323-Regular.ttf`
— nothing uses them now.

## 2. Edit `pubspec.yaml`

Replace the whole `fonts:` block at the bottom with:

```yaml
  fonts:
    - family: Poppins
      fonts:
        - asset: assets/fonts/Poppins-Regular.ttf
        - asset: assets/fonts/Poppins-Medium.ttf
          weight: 500
        - asset: assets/fonts/Poppins-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/Poppins-Bold.ttf
          weight: 700
```

Leave `assets:` as it is.

## 3. Run

```bash
flutter pub get
flutter run --release -d <your-device>
```

The launcher icon only changes on a fresh install. If the old one sticks,
uninstall the app from the phone first.

## The animation

`SyncIntro` plays once on launch: the helix draws in from the left while
twisting fast, slows into place, the microphone resolves in front of it, then
the name fades up. Tapping skips it. It lives in `main.dart`, in `_Boot`.

Two more pieces in `sync_intro.dart` you can use anywhere:

**`SyncLoader`** — a small twisting helix for waits. Good in
`models_screen.dart` while a model downloads, or in `book_terms_screen.dart`
while a PDF is being read. Drop it in place of a `LinearProgressIndicator`:

```dart
const SyncLoader(label: 'reading the book...')
```

**`syncRoute()`** — a softer page transition. Swap any
`MaterialPageRoute(builder: (_) => Page())` for `syncRoute(Page())`:

```dart
Navigator.push(context, syncRoute(const TeachersScreen()));
```

## The palette

| | |
| --- | --- |
| background | `#F6F4FF` |
| cards | `#FFFFFF` |
| violet (primary) | `#6D4AFF` |
| pressed violet | `#5033D6` |
| lavender fill | `#EFEBFF` |
| pink accent | `#FF5FA8` |
| mint (confirmed) | `#17C3A2` |
| text | `#1B1440` |
| secondary text | `#6E6796` |
| amber (edited) | `#F59E0B` |
| red (stop) | `#FF4D6D` |

New code can use the clearer names `Retro.primary`, `Retro.text`,
`Retro.textDim`, `Retro.pink`, `Retro.mint` — they point at the same colours.
