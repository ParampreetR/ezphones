# Task 06 · Connect the real app and verify it

**You will build** the production Android transport and an installable debug APK. **You need** two successful battery reads from Task 02 and the fake-backed app from Task 05. Keep the fake wired into tests so you can reproduce failures without a phone.

## 1. Turn the probe into a long-lived transport

Create `lib/headset/data/android_headset_transport.dart` to implement `HeadsetTransport`. Move the reusable Kotlin socket code from the probe into `android/app/src/main/kotlin/com/example/ezphones/AndroidHeadsetBridge.kt`, registered in `MainActivity.configureFlutterEngine`. Keep the two manifest permissions from Task 02.

Use this channel contract. Method arguments and results use Flutter’s default channel codec. Dart `Uint8List` maps to Kotlin `ByteArray`.

| Lane | Message | Meaning |
| --- | --- | --- |
| MethodChannel `ezphones/headset` | `listPaired` → `[{id, name}]` | Read bonded devices after checking permission and Bluetooth state. Keep IDs out of logs. |
| MethodChannel | `connect` with `{deviceId, sessionId}` | Look up the selected bonded device by ID. Open the secure RFCOMM socket from Task 02. Return once it opens. |
| MethodChannel | `write` with `{sessionId, bytes}` | Write raw bytes on the output worker. Complete on success or an I/O error. |
| MethodChannel | `disconnect` with `{sessionId}` | Close the current socket if it belongs to this ID. Calling it twice should succeed. |
| MethodChannel | `openBluetoothSettings`, `openAppSettings` | Open the appropriate Android settings page for pairing or permission recovery. |
| EventChannel `ezphones/headset_events` | `ready` | Emitted from Kotlin’s `onListen` so Dart knows the native listener is installed. |
| EventChannel | `{type: bytes, sessionId, bytes}`, `{type: closed, sessionId}`, or `{type: error, sessionId, message}` | Forward a copy of the current read, closure, or error. Ignore older session IDs in Dart. |

In Dart start with these channel declarations:

```dart
import 'package:flutter/services.dart';

const commands = MethodChannel('ezphones/headset');
const events = EventChannel('ezphones/headset_events');
```

Use `events.receiveBroadcastStream().listen(...)` once for the adapter. Have `connect` wait for the `ready` marker with a timeout before invoking the connect method. Create a fresh `StreamController<Uint8List>` before connect and return its stream after it succeeds, so early bytes can queue until the session subscribes. On a matching `closed` event close the byte stream. On a matching `error` event add the error before closing it. On failure close the stream and cancel the native socket through `disconnect`. Cancel the event subscription when disposing the adapter.

In Kotlin, register an `EventChannel.StreamHandler`. Save the `EventSink` in `onListen`, send `mapOf("type" to "ready")`, and clear the sink in `onCancel`. Use the exact UUID `00001101-0000-1000-8000-00805f9b34fb`. Keep blocking socket connect, input and output off the UI thread. A blocked read and a write need separate workers. Use one serial output worker to maintain write ordering. In the read loop, copy the bytes before posting them to the UI thread.

```kotlin
val buffer = ByteArray(1024)
while (true) {
    val count = openedSocket.inputStream.read(buffer)
    if (count == -1) break
    if (count == 0) continue
    val bytes = buffer.copyOf(count)
    activity.runOnUiThread {
        // eventSink is the bridge's current EventChannel.EventSink.
        eventSink?.success(mapOf("type" to "bytes", "sessionId" to sessionId, "bytes" to bytes))
    }
}
```

Wrap the loop to report EOF and I/O failure, and close the socket on teardown to unblock reads. Use structured method errors such as `permission_denied`, `bluetooth_off`, `device_unavailable` and `io_failed`. The permission request should complete when Android returns its result. Give permission-denied UI a route to app settings. Choose the transport where you create the session in `lib/main.dart`. Add the native and fake implementations before using this block.

```dart
const demo = bool.fromEnvironment('EZPHONES_DEMO');
final HeadsetTransport transport = demo
    ? DemoHeadsetTransport()
    : AndroidHeadsetTransport();
```

Use `flutter run -d chrome --dart-define=EZPHONES_DEMO=true` for a simulated preview. On Android, leave the flag off to exercise the real transport. Desktop Chrome can also use the live dashboard without the flag. Pair the Air 5 in the computer’s Bluetooth settings and select its Bluetooth serial port when Chrome prompts.

## 2. Run the physical-device checklist

```sh
flutter devices
flutter run -d PHONE_ID
```

Replace `PHONE_ID` with the device ID, then check each row on the phone. For the first run, start with battery before sending any setting writes.

| Check | What to do | What to see |
| --- | --- | --- |
| Access and connect | Deny Nearby devices, then allow it. Try with Bluetooth off, then on. | Each condition explains what to do next. The paired device list appears when available. |
| Battery | Connect and refresh. Test one bud or case unavailable if you can. | Plausible values per role, Charging as reported, no fake 0% values. |
| Listening mode | Tap ANC, Transparency and Off individually. If notifications are advertised, also change mode from the earbuds. | Pending until reported. Valid notifications can update the display. |
| Feature switches | Turn Game mode, Wind noise control and Dynamic bass each on and off. | A returned setting confirms each change. Unsupported or missing features show as unavailable. |
| Find | Take the buds out of your ears. Tap Start sound and then Stop sound. | Verify physically that both actions work. UI describes sent requests. |
| Recovery | Lose the connection, then reconnect and issue a fresh read. | Pending work stops and stale readings clear. Fresh readings return after reconnect. |
| Diagnostics | Toggle raw frames, restart the app and clear the log. | The toggle persists. Clear removes entries and the log exposes no hardware address. |

If Dart shows “MissingPluginException”, stop the old run and run again after the Kotlin changes. If battery works but a setting times out, record the command and status reply before changing timings or code. If no bytes come back, repeat the Task 02 probe to distinguish a platform issue from a full-app issue.

## 3. Build and install

```sh
flutter analyze
flutter test
flutter build apk --debug
ls -lh build/app/outputs/flutter-apk/app-debug.apk
adb -s PHONE_ID install -r build/app/outputs/flutter-apk/app-debug.apk
```

Use the ID from `adb devices` for the install command. If `adb` is outside PATH, use `platform-tools/adb` under the Android SDK directory. Open **ezphones** on the phone and repeat Connect and battery refresh on the installed APK. The APK is for development testing.

In your work notes record Flutter/Dart versions, Android version, phone model, earbud firmware if visible, and pass/fail/unverified for each row. Record short redacted command/reply examples for unexpected behavior. Other platform runners can display the fake UI. Live control on another platform needs a demonstrated path to this specific service.

## How a senior Flutter developer approaches this

Run the same UI against the fake and the Android transport. A developer might see one successful connection and call the feature done. Check denying permission, closing the socket during a read, and reconnecting while an old reply is still queued. Keep unit tests for packet correctness and hardware observations for evidence about the actual firmware. A green unit test suite and an installable APK are separate milestones from confirmed hardware support.

## Verification record · 2026-12-04

Flutter 3.50.1 and Dart 3.14.0 on Windows. After installing Temurin JDK 17 and the Android SDK, Flutter Doctor passed the Android toolchain check. `flutter build apk --debug --no-pub` produced `build/app/outputs/flutter-apk/app-debug.apk`, and `apksigner verify` passed. No physical Android phone was available. Phone model, Android version, earbuds firmware, both probe reads, APK installation, and all physical checklist rows are unverified.

Static analysis was clean, all 34 Flutter tests passed, and the production web build succeeded. A headless Chrome check used a mocked Web Serial port to verify that the built dashboard opened the chooser from a click, displayed reported battery and settings, and confirmed a Dynamic bass change after reading it back.

**Done when** the APK installs, its battery path works, and every capability presented as supported has been verified on the physical phone.
