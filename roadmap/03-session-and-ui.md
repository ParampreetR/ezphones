# Session and UI workshop

## Task 04 · Session controller

**You will build** a fake-ready connection session and a Cubit. You can complete this lesson using the codec and test fixtures from Tasks 01 and 03. Read [the project stack](project-stack.md) for why these packages were chosen.

### 1. Create the boundaries

```sh
mkdir -p lib/headset/data lib/headset/presentation
flutter pub add flutter_bloc
flutter pub add --dev bloc_test
```

Create `lib/headset/data/headset_transport.dart`. A **Future** completes once, such as opening a connection. A **Stream** sends multiple events, such as incoming byte chunks. The caller treats end-of-stream or a stream error as link loss. Each call to `connect` creates a fresh stream for that connection. Start listening before the first write.

```dart
import 'dart:typed_data';

typedef PairedDevice = ({String id, String name});

abstract interface class HeadsetTransport {
  Future<List<PairedDevice>> listPaired();
  Future<Stream<Uint8List>> connect(String deviceId);
  Future<void> write(Uint8List bytes);
  Future<void> disconnect();
}
```

Create `test/headset/fake_headset_transport.dart`. Tests decide when a reply appears. For a runnable UI demo, add `DemoHeadsetTransport` under `lib/headset/data/` using the same interface that responds automatically to known requests.

```dart
import 'dart:async';
import 'dart:typed_data';

import 'package:ezphones/headset/data/headset_transport.dart';

class FakeHeadsetTransport implements HeadsetTransport {
  StreamController<Uint8List>? _incoming;
  final writes = <Uint8List>[];

  @override
  Future<List<PairedDevice>> listPaired() async =>
      [(id: 'demo', name: 'realme Buds Air 5')];

  @override
  Future<Stream<Uint8List>> connect(String deviceId) async {
    if (deviceId != 'demo' || _incoming != null) {
      throw StateError('The fake cannot open that connection.');
    }
    final incoming = StreamController<Uint8List>();
    _incoming = incoming;
    return incoming.stream;
  }

  @override
  Future<void> write(Uint8List bytes) async {
    if (_incoming == null) throw StateError('The fake is disconnected.');
    writes.add(Uint8List.fromList(bytes));
  }

  void receive(List<int> bytes) {
    _incoming?.add(Uint8List.fromList(bytes));
  }

  @override
  Future<void> disconnect() async {
    final incoming = _incoming;
    _incoming = null;
    if (incoming != null) unawaited(incoming.close());
  }
}
```

A single-listener controller can wait indefinitely for a never-attached listener to receive its done event. This fake initiates close and returns. The session still cancels its subscription and releases its other resources during teardown.

### 2. Build one battery path through the session

Create `lib/headset/data/headset_session.dart`. Inject a `HeadsetTransport` in the constructor. Build these behaviors in sequence.

| Add this behavior | Test it like this |
| --- | --- |
| `connect(deviceId)` publishes connecting, opens the transport, subscribes to bytes, and publishes syncing. | Connect the fake and verify the first recorded write is `AA 07 00 00 06 01 00 00 00`. |
| A `FrameDecoder` converts chunks into packets. A valid `0x8106` reply updates the battery snapshot. | Feed `AA 0F 00 00 06 81 00 08 00 00 03 01 52 02 CC 03 5B` in two chunks. Expect 82%, 76% charging and 91%. |
| Disconnect cancels the subscription, resets the decoder, clears readings, and closes the socket. | Drop the fake stream, reconnect, and verify that prior readings are gone until the new reply. |

Use an incrementing connection ID or a private object per session. Capture it when work begins and verify it after every async wait before updating state. Increment or replace it before teardown. This prevents an old callback from changing a new connection. Make teardown safe to call twice.

### 3. Extend sync and changes

- Send the initial requests in order `0106 → 010C → 010D → 0200`, with 60 ms spacing between those requests. Register events `01` and `03` only when capability replies advertise them.
- Keep one write queue per connection. Wait at least 50 ms between writes, then allocate the next transfer ID with `(id + 1) & 0xff`. Check the connection again after waiting. A failed write should complete its own future with an error while leaving the queue usable.
- For ANC, Transparency, Off and each feature switch, store the requested value separately from the most recent confirmed value. Schedule a follow-up status query around 180 ms after a successful write. Keep the schedule and deadline separate per control. Start with a five-second timeout for reads and confirmation. Clear pending on a matching current-session report or timeout. Record a timeout as “Couldn’t confirm” and let the user refresh. Validate transfer-ID behavior on hardware before making echo matching mandatory.
- A successful Find write updates request status only. Show Start request sent or Stop request sent. A disconnect clears this local state without inferring what the earbuds did.
- Define an immutable `HeadsetSnapshot` under `data/` and publish snapshots through a Dart stream. Give snapshots named fields for connection, battery, mode, features, pending changes and errors. Start with `ListeningMode? mode` and `bool?` values for features. A null value means unknown. Use an unmodifiable copy for maps stored in a snapshot. Move from syncing to ready after the initial reads return or their deadlines pass. Leave individual unread fields unavailable and make Refresh available.

### 4. Connect the session to Cubit

Create `lib/headset/presentation/headset_cubit.dart`. Treat this as a pattern for your implementation. Add the `HeadsetState` fields and session methods from the previous step before pasting this block. Have the session expose an initial `currentSnapshot` and a `snapshots` stream. Add `HeadsetState.fromSnapshot(HeadsetSnapshot snapshot)` to map those values into screen state. Cubit is the UI owner, and the session drives updates. Surface expected connection errors as states in the session.

```dart
import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/headset_session.dart';
import 'headset_state.dart';

class HeadsetCubit extends Cubit<HeadsetState> {
  HeadsetCubit(this._session)
      : super(HeadsetState.fromSnapshot(_session.currentSnapshot)) {
    _subscription = _session.snapshots.listen(
      (snapshot) => emit(HeadsetState.fromSnapshot(snapshot)),
    );
  }

  final HeadsetSession _session;
  late final StreamSubscription<HeadsetSnapshot> _subscription;

  Future<void> connect(String deviceId) => _session.connect(deviceId);

  @override
  Future<void> close() async {
    try {
      await _subscription.cancel();
      await _session.dispose();
    } finally {
      await super.close();
    }
  }
}
```

Add methods for refresh, mode, switches, Find, and disconnect as thin calls into the session. Keep view state immutable and write new snapshots when values change. For the demo adapter, feed sample replies in a later event loop turn after decoding a write. For battery use the fixture above. For the other initial reads, wrap the example payloads in Task 03 with `encodeFrame(replyCommand, request.transfer, payload)`. When the demo receives a mode or feature write, store the demo value and return it on the follow-up read. In a Cubit test, use `blocTest<HeadsetCubit, HeadsetState>` with `build` to create it, `act` to call a method, and `expect` to return ordered state matchers. For example, expect connecting before syncing, then ready after feeding valid fake reports. For session timing tests, inject the delay/clock where needed, so timeouts do not take five real seconds on every run.

```sh
dart format lib/headset test/headset
flutter test test/headset
flutter analyze
```

### How a senior Flutter developer approaches Task 04

Learn `setState(() => isOpen = true)` with a simple widget because it explains local rebuilds. For this feature, a widget-level `setState(() => anc = true)` after a tap would invent a confirmed value. The Cubit exposes the real sequence instead, **ANC confirmed → Transparency pending → Transparency confirmed**. A test can then prove what happens when the last state never arrives. Keep protocol state in the session and pass dependencies into constructors so tests can run without the phone.

**Done when** tests show initial request order, one confirmed change, timeout with the previous value preserved, link loss while pending, and a clean reconnect.

## Task 05 · Flutter screens

**You will build** the dashboard, device picker, Find confirmation and diagnostics against the fake adapter. Open [the local design board](../design/ezphones-android.svg) if you want to compare your screen visually. The essential layout and behavior are listed here.

### 1. Compose the dashboard

Replace the temporary probe in `lib/main.dart` with app wiring using the existing `package:material_ui/material_ui.dart` import. On the project’s Flutter SDK, Material widgets live in this official package. Wrap the whole `MaterialApp` in `BlocProvider(create: (_) => HeadsetCubit(session), child: ...)` to keep one connection across routes. Create `lib/headset/presentation/headset_page.dart` for the dashboard.

Build this vertical order using a `Scaffold`, `SafeArea` around the body and a padded `ListView`:

1. An app bar titled **ezphones** with a **Diagnostics** action.
2. A dark pine device panel with the connection label, **realme Buds Air 5**, and three battery readings. Use visible Left bud, Right bud and Case labels. Show an em dash with an accessible “Unavailable” label for missing readings. Add Connect or Disconnect and Refresh battery where appropriate.
3. A **Listening mode** section for Noise cancelling, Transparency and Off. Use a `SegmentedButton<ListeningMode>` with `emptySelectionAllowed: true` and an empty selected set when unknown. At narrow widths or large text, switch to stacked radio-style rows.
4. A **Sound controls** section with Game mode, Wind noise control and Dynamic bass. Use `SwitchListTile` only when the value is known. Use a plain disabled row with “Unavailable” otherwise.
5. A **Find earbuds** row that opens a confirmation. Show a Stop sound action after a start request. Disable commands when disconnected and provide a retry action when an operation times out.

Use light surface `0xFFF4F6F2`, light primary `0xFF174C37`, panel `0xFF142D24` and dark surface `0xFF111B18`. Start with 20 dp horizontal padding, 24 dp between groups, and at least 48 dp tap targets. Theme shared widgets with `ThemeData(useMaterial3: true, colorScheme: ...)`. For dark theme set `brightness: Brightness.dark` and use mint `0xFFA9E9C0` as the primary. Keep the device panel text pale with good contrast.

### 2. Use Cubit state in widgets

Use `BlocBuilder<HeadsetCubit, HeadsetState>` to render values and `context.read<HeadsetCubit>()` in tap callbacks. For example, once `windEnabled`, `windPending`, and `setWind` are implemented:

```dart
BlocBuilder<HeadsetCubit, HeadsetState>(
  builder: (context, state) {
    final enabled = state.windEnabled;
    if (enabled == null) {
      return const ListTile(
        title: Text('Wind noise control'),
        subtitle: Text('Unavailable'),
        enabled: false,
      );
    }
    return SwitchListTile(
      title: const Text('Wind noise control'),
      subtitle: state.windPending ? const Text('Applying…') : null,
      value: enabled,
      onChanged: state.connected && !state.windPending
          ? context.read<HeadsetCubit>().setWind
          : null,
    );
  },
)
```

Use `BlocListener` for one-time effects such as displaying an error with `ScaffoldMessenger.of(context).showSnackBar`. Keep confirmed values visible while a change is pending. Use readable status text alongside selection color.

### 3. Add the picker and diagnostics

- To open a page, use `Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DevicePickerPage()))`. List paired devices by name and use their IDs on selection. Handle empty list, denied permission, Bluetooth off and failed connection as distinct states. When the user selects a device, start Connect through Cubit and close the picker. For Android's settings action, use Kotlin `startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))`.
- For Find, use `showDialog<bool>` with an `AlertDialog`, Cancel returning `false`, and Start sound returning `true` via `Navigator.pop`. Tell the user to remove the earbuds before playing a sound. Check `context.mounted` after awaiting the result before calling Cubit.
- Diagnostics shows timestamped connection and command events, a Clear action, and a Show raw frames preference. Keep the recent log bounded and in memory. Omit Bluetooth addresses. To persist the preference, run `flutter pub add shared_preferences`, then use `SharedPreferencesAsync().getBool('showRawFrames')` (default to false if null) and `setBool('showRawFrames', value)` on the same preferences object. Store it outside the widget, in a small preferences adapter.

### 4. Verify fake flows before Bluetooth

```sh
dart format lib test
flutter analyze
flutter test
flutter run -d DEVICE_ID
```

In widget tests use `tester.pumpWidget` with a `MaterialApp` and a fake-backed provider. Use `find.text('Connect')`, `tester.tap(...)`, and `tester.pump()` to inspect the next frame. Test unknown battery, a pending change, and a disconnected screen. Check a phone-sized view at 320 dp, enlarged text, light/dark mode, and Android Back. Check TalkBack item names on an Android build.

### How a senior Flutter developer approaches Task 05

Learn to compose a widget from `Row`, `Expanded` and `Text`. Then build production widgets from the state outward. Put an unknown battery value in the fake before declaring the panel finished. Keep the Bluetooth call out of the widget and inject the Cubit above navigation so opening diagnostics cannot reconnect the earbuds. Use Material switches, dialogs, and buttons so Flutter supplies interaction and semantics you would otherwise have to recreate.

**Done when** the fake app supports Connect, accurate battery presentation, a confirmed setting change, Find request/stop, and diagnostics. The narrow layout remains usable with enlarged text.
