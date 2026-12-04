# Handoff for future AI agents

## Resume from here

1. Read [the roadmap checklist](../roadmap/README.md) and inspect the current code. Use the first unchecked task unless the user gives a different target.
2. Read [the wire contract](../reference/protocol.md) before editing Bluetooth or device-state behavior. The source files, tests and analysis it cites live inside this project.
3. Read [the UI spec](../DESIGN.md) and open [the design board](../design/README.md) before editing screens. Treat the board's readings as illustrative.
4. Implement and verify the requested task. Update the checklist only after its acceptance criteria are met. Record hardware observations in the project's handoff notes or next relevant task.

## State at handoff

- Tasks 00 and 01 are complete. On Windows, Flutter 3.50.1 with Dart 3.14.0 restored dependencies and ran the starter on the `chrome` target. Hot reload updated the rendered label to `ezphones`. The battery codec fixture tests and static analysis passed. Flutter doctor did not locate an Android SDK.
- Task 02 has a standalone battery probe at `lib/battery_probe_main.dart` and a Kotlin RFCOMM bridge. Flutter detected no physical Android phone, so two physical reads are pending.
- The probe screen and battery exchange accept a `BatteryProbeTransport` that moves raw bytes. The app entry point supplies the Android or Web Serial implementation when available. Desktop Chrome can select a paired Bluetooth serial device on localhost or HTTPS. Native desktop adapters are pending.
- Task 03 is complete. The Air 5 profile owns the known requests and reply decoders. Exact-byte fixtures and frame-stream tests passed. Unsupported fragments are skipped by the decoder and logged by the session.
- Tasks 04 and 05 are complete against the simulated headset. The dashboard opens with Cubit, session, device picker, Find and diagnostics. Pass `--dart-define=EZPHONES_DEMO=true` to use the simulator on Android or Chrome.
- Task 06 transport wiring is implemented for Android and Chrome. Flutter Doctor passed the Android toolchain check with Temurin JDK 17 and Android SDK 36. The debug APK built and passed signature verification. APK installation and the physical control checklist remain unverified.
- The local JS reference fixtures run with Node's built-in test runner. No physical Air 5 test was performed for this handoff.
- Android is the first live target because the analyzed Air 5 path is RFCOMM/SPP. A web or Linux fake preview is optional. Live iOS is open pending evidence for a supported path to this specific service.
- MVP matches the web reference for battery, noise modes, game mode, wind noise control, dynamic bass, Find and local diagnostics. The APK's wider feature list is future research.

## Production implementation boundaries

Use [the project stack](../roadmap/project-stack.md) for dependency and architecture decisions. The temporary battery probe teaches local widget state. The production feature uses `flutter_bloc` with one `HeadsetCubit` above the routes, a session and injectable transport, official `material_ui` with Material 3, and `SharedPreferencesAsync` for the raw-frame preference. These dependencies are added in their respective tasks.

| Area | Owns |
| --- | --- |
| `lib/headset/protocol/` | Pure Dart framing, packet codecs and Air 5 commands |
| `lib/headset/data/` session and transport interface | Queue, timeouts, notification registration, confirmed values and failures |
| Android Kotlin bridge | Permission, bonded-device selection data, secure RFCOMM, background socket I/O and structured errors |
| `lib/headset/presentation/` Cubit and screens | Present connection and setting state, route user actions and expose accessibility labels |
| `test/` | Byte fixtures, scripted sessions and widget interactions |

Keep platform channel names and event/error payloads documented when you add them. Scope bindings to a connection and subscribe before first write. Release streams, sockets and timers on teardown. Keep all Air 5 wire constants in the profile and keep Android transport independent of the Air 5 packet format.

Distinguish **confirmed**, **pending**, **unknown** and **unsupported**. An unavailable case reading or a missing feature response cannot be interpreted as zero or off. Avoid marking noise or feature changes complete based on a successful write. Handle Find as the explicitly unconfirmed action described in the contract. Preserve the minimum write spacing. Avoid assuming BLE is a replacement for SPP.

## How to work with the owner

The owner is learning Flutter. Give one bounded task at a time, name the first file to edit, give the command to verify it, and explain what successful output looks like. Reuse the current scaffold. Keep changes to dependency versions, SDK constraints and supported platforms tied to a demonstrated need. When showing Bluetooth evidence, redact addresses and distinguish fake fixtures from hardware captures.
