# What to learn and what ezphones will use

Learning the basics helps you read the framework and debug the packages. The app itself uses the architecture below from the first real feature.

| Learn this first | Use this in ezphones | Why |
| --- | --- | --- |
| `setState` marks one widget for rebuild. It suits a temporary probe or local expansion state. | **flutter_bloc** with `HeadsetCubit`, `BlocProvider`, `BlocBuilder` and `BlocListener` | Device state is shared across screens and changes asynchronously. Cubit gives it one owner and a state stream we can test. Cubit methods fit actions such as Connect. |
| `Future` gives one result. `Stream` gives a sequence. | A Dart transport interface, `MethodChannel` for requests, `EventChannel` for ongoing socket events, and Kotlin's secure RFCOMM socket | The Air 5 control path uses Bluetooth Classic SPP. Flutter's own channel APIs let us call the exact Android API without depending on a BLE plugin. |
| A plain map or field can hold a temporary setting. | **shared_preferences** via `SharedPreferencesAsync` for the raw-frames toggle | This preference should survive app restarts. Earbud battery and modes still come from the device. |
| `expect` checks a value, and `testWidgets` checks a screen. | **flutter_test** and **bloc_test** | Byte fixtures catch protocol errors, and ordered Cubit expectations catch missing or extra states. |
| Compose `Text`, `Row`, and `Column` into widgets. | Flutter's official **material_ui** package with Material 3 and `ThemeData` | The scaffold already uses `package:material_ui/material_ui.dart`. The installed Flutter SDK deprecates the old `package:flutter/material.dart` import. The official package provides accessible switches, buttons, dialogs and theming. |
| `Navigator.push` opens a page and Android Back closes it. | `Navigator` and `MaterialPageRoute` | Three local screens share one Cubit and have no deep-link requirement. |

Install each dependency in the lesson that uses it. Use `flutter pub add` to resolve a version compatible with the project's SDK, review changes to `pubspec.yaml` and `pubspec.lock`, and keep the lockfile with the app. Package installation can need network access on the first run.

## How the pieces fit

```text
Widgets → HeadsetCubit → HeadsetSession → HeadsetTransport → Kotlin RFCOMM
   ↑              ↑             ↑               │
   └─ UI state ───┘      decoded reports    FakeTransport (tests/preview)
```

- **Widgets** render a snapshot and forward taps. They can own small presentation details such as an expanded row.
- **Cubit** maps user actions and session snapshots to immutable screen state. Put one provider above the routes so the device picker and diagnostics use the same connection.
- **Session** owns the current device state, write queue, deadlines, transfer IDs, subscriptions and reconnect cleanup. The session is the data source for Cubit.
- **Transport** moves bytes and reports connection events. Android and fake transports implement the same interface. Kotlin owns permission and socket I/O.
- **Protocol** is pure Dart. It translates bytes and typed Air 5 values. It can be tested independently from the session and the UI.

```text
lib/main.dart                     App entry and dependency wiring
lib/headset/protocol/             Generic framing and Air 5 codec
lib/headset/data/                 Session, transport adapters, preferences
lib/headset/presentation/         Cubit, immutable state and screens
test/headset/                     Protocol, session, Cubit and widget tests
```

### What changes when you write production code

1. Start by proving a real behavior. The read-only probe proves transport before the dashboard sends settings writes.
2. State ownership follows the lifetime of the data. A temporary busy label may live in a widget. Confirmed earbud mode belongs to the session and is available to every screen.
3. Depend on a replaceable boundary. A constructor can accept the fake or Android transport without the UI knowing which one it got.
4. Test the failures a user sees. A fake can report a short frame, a delayed reply or a dropped connection while a switch is pending.
5. Use an abstraction when it removes a real dependency or repeated behavior. The transport interface earns its place because hardware and fake implementations already exist in the plan.

[Flutter architecture](https://docs.flutter.dev/app-architecture/guide) · [flutter_bloc](https://pub.dev/packages/flutter_bloc) · [bloc_test](https://pub.dev/packages/bloc_test) · [shared_preferences](https://pub.dev/packages/shared_preferences) · [material_ui](https://pub.dev/packages/material_ui)
