# Task 00 · Run the starter app

**You will see** a screen that says “ezphones.” **You need** this project and one Flutter run target. Any text editor works.

## 1. Open the project

Run the commands in a terminal. A code block labeled `sh` goes in the terminal. A block labeled `dart` goes in the file named just above it.

```sh
cd ~/Documents/ezphones
ls pubspec.yaml lib/main.dart
export PATH="$HOME/Public/flutter/bin:$PATH"
flutter --version
flutter doctor -v
```

The project already points at the Flutter SDK in `~/Public/flutter` on this machine. The cached Flutter version is **3.50.1** and its bundled Dart was checked as **3.14.0**, which satisfies the project’s `^3.14.0` constraint. The `export` command applies to the current terminal. If using a different computer, point it at that computer’s Flutter SDK. If the SDK is absent, download a Flutter SDK with Dart 3.14 or compatible Dart 3.x, extract it and add its `bin` folder to PATH. The link is for obtaining the SDK. [Flutter SDK downloads](https://docs.flutter.dev/install/archive)

## 2. Pick one target

- **Android phone (needed for Task 02).** Install Android Studio if missing. In Android Studio, open **SDK Manager** and install an Android SDK Platform plus **Android SDK Platform-Tools**, **Build-Tools** and **Command-line Tools (latest)**. If Flutter cannot find the SDK, copy **Android SDK Location** from SDK Manager and run `flutter config --android-sdk "/path/from/sdk-manager"`. Run `flutter doctor --android-licenses` and review the prompts. On your phone, open **Settings → About phone**, tap **Build number** seven times, then enable **USB debugging** under **Developer options**. Connect with a USB data cable, unlock the phone and accept the debugging prompt. [Android Studio download](https://developer.android.com/studio)
- **Chrome (good for this task).** Open Chrome normally once, then check whether Flutter lists `chrome`. If Chrome is installed under a different binary name, set `CHROME_EXECUTABLE` to its full path before running Flutter.
- **Linux desktop (if Flutter already lists it).** Use its listed ID. If the Linux build is missing tools, try another listed target for this task.

```sh
flutter pub get
flutter devices
flutter run -d DEVICE_ID
```

Replace `DEVICE_ID` with the actual ID, for example `chrome` or the short ID shown beside your phone. The first build can take longer while dependencies download. Once it runs, the starter shows “Hello World!”. If the phone is absent, check `adb devices` (under the Android SDK’s `platform-tools` directory if it is outside PATH). `unauthorized` means unlock the phone and accept the prompt. A browser or emulator verifies the UI loop only.

## 3. Make one edit

Open `lib/main.dart`. Change `Text('Hello World!')` to `Text('ezphones')`. The app structure is `runApp → MaterialApp → Scaffold → Center → Text`. Each element is a **widget**, a description of part of the screen. Save the file and press `r` in the running terminal to hot reload. Press `q` to exit.

```sh
dart format lib/main.dart
flutter analyze
```

**Expected** The running screen shows “ezphones” and the analyzer reports “No issues found!”. If package restore fails with an SDK constraint error, recheck `flutter --version` and `command -v flutter` before changing the project’s SDK constraint.

## How a senior Flutter developer approaches this

Get a baseline before adding dependencies. The tempting shortcut is to paste a whole dashboard into a scaffold you have never run. Start with one visible edit so a build failure has a small set of possible causes. Record the working SDK and device ID so you can reproduce it. Use hot reload for Dart UI edits and stop/re-run after changing native code or the Android manifest.

**Done when** the app runs, hot reload shows your edit, and analysis passes. Save the Flutter version and device ID in your work notes.
