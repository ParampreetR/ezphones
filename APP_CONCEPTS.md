# How ezphones works

Start with [main.dart](lib/main.dart), then trace one tap through the dashboard. The default app runs a simulated Air 5. The separate battery probe can attempt a real battery read over Android Bluetooth or desktop Chrome Web Serial. The full dashboard uses simulator replies today.

## 1. The layers and their jobs

| Part | What it owns | Familiar comparison |
| --- | --- | --- |
| Flutter widgets | Layout, text, buttons, and forwarding taps | React components |
| [HeadsetCubit](lib/headset/presentation/headset_cubit.dart) | Screen state and methods the UI can call | A React store exposed through Context, or the presentation-facing part of a Go controller |
| [HeadsetSession](lib/headset/data/headset_session.dart) | Connection lifecycle, requests, timeouts, and confirmed settings | A Go service that coordinates an external device |
| [HeadsetTransport](lib/headset/data/headset_transport.dart) | Connecting and moving bytes | A Go interface for an external client |
| [Air 5 profile](lib/headset/protocol/air5.dart) and [codec](lib/headset/protocol/codec.dart) | Building commands, framing bytes, and interpreting replies | A Go client’s custom marshal and unmarshal logic |

These are layers because each has a distinct job and a defined boundary. In Go, a repository often hides storage details. Here, the transport hides how the app reaches an external device. The session takes the transport through its constructor, much like a Go service takes an interface. This is **dependency injection**. The dashboard can work with a simulator because the session uses the interface.

The flow is **one-way**. Actions go toward the device and published state comes back toward the screen.

```text
Tap → Widget → Cubit → Session → Transport → Headset
Headset reply → Transport → Session (decodes and publishes) → Cubit → Widget
```

## 2. Cubit, Bloc, Provider, Builder, and Listener

Cubit and Bloc both emit states. With **Cubit**, the widget calls a method such as `cubit.setMode(...)`. With **Bloc**, the widget sends an event such as `bloc.add(ModeSelected(...))`, and an event handler processes it. This app uses `HeadsetCubit extends Cubit<HeadsetState>`. The shared widgets below come from the `flutter_bloc` package and work with either state manager.

| Flutter widget or call | React comparison | What happens in ezphones |
| --- | --- | --- |
| `BlocProvider` | Context Provider that supplies a store | Creates and shares the Cubit above `MaterialApp`, so routes can use the same session. |
| `context.read<HeadsetCubit>()` | Getting the store to dispatch an action | Looks up the Cubit without subscribing the caller to state updates. |
| `BlocBuilder` | A component subscribed to store state | Builds the dashboard from the current snapshot and rebuilds when the Cubit emits. |
| `BlocListener` | A state-triggered effect, comparable to `useEffect` | Shows a snackbar when `listenWhen` detects a new error. |

In [HeadsetPage](lib/headset/presentation/headset_page.dart), the app bar is a sibling of the body. The body is a `BlocListener` whose child is a `BlocBuilder`. After a link loss, the Builder shows the disconnected dashboard and the Listener displays the snackbar. The Builder describes what should be on screen whenever Flutter builds it. The Listener runs an action when state changes.

In [main.dart](lib/main.dart), the provider’s `create: (_) => ...` callback constructs a demo transport, gives it to a session, and gives that session and the preferences adapter to the Cubit. The underscore marks the callback’s unused `BuildContext` argument. The Dart cascade `..loadPreferences()` calls the method on the new Cubit and leaves the Cubit as the value returned from `create`. The preferences load asynchronously. The provider owns the Cubit’s lifetime. The Cubit cancels its session subscription and disposes the session when it closes.

## 3. Follow the Transparency button

1. Run `flutter run -d chrome --no-pub`. Select **Connect**, then **realme Buds Air 5**. The session subscribes to incoming bytes before requesting battery, listening mode, features, and notification capabilities.
2. Tap **Transparency**. The widget calls `context.read<HeadsetCubit>().setMode(ListeningMode.transparency)`. Cubit forwards that call to the session.
3. The session records Transparency as **pending**, queues the write, and keeps Noise cancelling as the confirmed mode. The screen displays **Applying Transparency…**.
4. The simulator accepts the write. The session schedules a follow-up read, and the simulator replies with its current mode. A matching notification can also confirm a change.
5. The codec validates the reply, the session clears the pending change and publishes a snapshot, and Cubit calls `emit(...)`. The Builder now selects Transparency. If confirmation times out, the last confirmed mode stays visible and the app offers a refresh.

A snapshot is a read-only view of the latest session state. Think of a React store snapshot or a Go response struct. The session keeps mutable connection data internally and publishes snapshots with unmodifiable maps so screens cannot change the session by editing a map. `HeadsetState` adds the diagnostics display preference to the session snapshot.

| State | Example in the UI |
| --- | --- |
| Confirmed | Wind noise control is off because the headset reported off. |
| Pending | A request to switch it on is waiting for confirmation. |
| Unknown | The headset omitted the case reading, so the dashboard shows an em dash with an accessible “Unavailable” label. |
| Request sent | Find shows **Start request sent** or **Stop request sent**. The write alone cannot confirm whether a sound played. |

## 4. Flutter concepts you can see in the app

- **Widgets and layout.** A widget describes part of the UI, much like a React element. `Scaffold` gives a page slots for its app bar and body. `Column` and `Row` resemble vertical and horizontal CSS flex layouts, and `Wrap` can move items onto the next line. `LayoutBuilder` gets constraints from the parent and helps choose between segmented controls and stacked radio rows. `SafeArea` leaves room for system UI.
- **Stateless and stateful widgets.** The dashboard is a `StatelessWidget` whose changing data comes from Cubit. The device picker and battery probe use `StatefulWidget` and `setState` for local concerns such as a retry or a loading label. Think of `setState` here as the local state setter in a React component.
- **Constructors and keys.** In `const BatteryProbePage({super.key, required this.transport})`, braces declare named arguments, `super.key` forwards Flutter’s optional widget identity key, and `this.transport` stores the argument in the widget. `required` means the caller supplies it. The field type’s `?` lets the caller supply `null`. A `const` constructor allows construction with constant arguments. A `StatefulWidget` uses `createState()` to make its separate, mutable `State` object.
- **Context, routes, and dialogs.** `BuildContext` is a widget’s location in the tree. Flutter uses it to look up ancestors such as themes, providers, and navigators. `Navigator.push` opens the device picker or Diagnostics. `showDialog<bool>` returns the result from the Find confirmation. After awaiting a dialog, `context.mounted` checks that the widget still exists.
- **Theme and accessibility.** `ThemeData` and `ColorScheme` work like shared design tokens for Material widgets. `Semantics` supplies labels and live announcements for assistive technology. Width and text scale both affect layout.

## 5. Dart and device I/O

| Concept | Meaning in this repo |
| --- | --- |
| `Future<T>`, `async`, `await` | One result that may arrive later, like a JavaScript Promise. Opening a connection and reading a stored preference each return a Future. |
| `Stream<T>` | Values over time, like an event subscription in React or a receive channel in Go. One stream supplies byte chunks and another supplies session snapshots. |
| `enum` | A fixed set of named choices, such as `ListeningMode.anc`, `transparency`, and `off`. |
| Record and `typedef` | `BatteryReading` names the record `({int percent, bool charging})`. A record groups values like a small Go struct. |
| `Uint8List` | A sequence of bytes, comparable to Go’s `[]byte` or JavaScript’s `Uint8Array`. |
| `abstract interface class` | A contract implemented by adapters. The session calls `HeadsetTransport` without needing the simulator’s concrete type. |

The profile knows which command means “read battery” or “set mode.” The generic codec knows how to wrap a command in a frame and assemble a frame from multiple chunks. Think of reading from a socket in Go. A single read can return half a message or multiple messages, so the decoder keeps unfinished bytes until a complete frame arrives.

The session spaces outgoing writes, gives them transfer IDs, and tracks read and confirmation deadlines. Each connection owns its own buffers and timers. On disconnect, the session invalidates that connection before cleaning it up, so late replies from it cannot change the next connection’s state.

The [battery probe](lib/battery_probe_main.dart) shows where platform code enters. Android’s `MethodChannel` passes calls from Dart to a [Kotlin bridge](android/app/src/main/kotlin/com/example/ezphones/MainActivity.kt), which owns the Bluetooth socket. The browser uses [Dart JavaScript interop](lib/headset/data/web_battery_probe_transport.dart) and a [Web Serial bridge](web/battery_serial.js). Both reuse the same [Dart battery exchange](lib/headset/data/battery_probe.dart). Native desktop adapters and real-device dashboard verification remain future work.

## 6. Preferences, diagnostics, and tests

The [preferences adapter](lib/headset/data/diagnostics_preferences.dart) uses `SharedPreferencesAsync` to persist **Show raw frames**. The session keeps recent diagnostic events in memory. Earbud settings come from headset replies. On the web, preferences and device replies are separate sources of data, much like a local display preference and a response from an API.

| Test | What to look for |
| --- | --- |
| [Codec and framing](test/headset/codec_test.dart), [Air 5 commands](test/headset/air5_test.dart) | Fixed byte fixtures check that requests and replies match the protocol. |
| [Session and Cubit](test/headset/headset_session_test.dart) | A scripted fake feeds replies, simulates a timeout or link loss, and checks the resulting states and reconnect behavior. |
| [Dashboard widgets](test/headset/headset_page_test.dart) | Tests tap the controls and check pending and confirmed rendering, Find, diagnostics, and enlarged text. |
| [Battery probe](test/headset/battery_probe_test.dart) | A mocked platform channel checks that two successive reads each open and close their connection. |

Run `flutter test --no-pub` after dependencies are restored. A passing suite ends with **All tests passed!**. For a short code-reading exercise, search for `setMode` in [headset_page.dart](lib/headset/presentation/headset_page.dart), then use **Go to Definition** on that call, the session method it invokes, and Cubit’s `emit`. Use the same editor action on names such as `BlocProvider` and `FilledButton` to see which package declares them.
