import 'package:ezphones/battery_probe_main.dart';
import 'package:ezphones/headset/data/android_battery_probe_transport.dart';
import 'package:ezphones/headset/data/battery_probe.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _commands = MethodChannel('ezphones/headset');
const _events = MethodChannel('ezphones/headset_events');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('battery probe closes each connection and can read again', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(_commands, null);
      messenger.setMockMethodCallHandler(_events, null);
    });

    Future<void> event(Map<String, Object?> payload) =>
        messenger.handlePlatformMessage(
          _events.name,
          const StandardMethodCodec().encodeSuccessEnvelope(payload),
          (_) {},
        );

    final calls = <String>[];
    final reply = Uint8List.fromList([
      0xaa,
      0x0d,
      0,
      0,
      6,
      0x81,
      0,
      6,
      0,
      0,
      2,
      1,
      82,
      2,
      0xcc,
    ]);
    int? previousSession;
    messenger.setMockMethodCallHandler(_events, (call) async {
      calls.add(call.method);
      if (call.method == 'listen') await event({'type': 'ready'});
      return null;
    });
    messenger.setMockMethodCallHandler(_commands, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'listPaired':
          return [
            {'id': 'test-air5', 'name': 'realme Buds Air 5'},
          ];
        case 'connect':
          final id = call.arguments['sessionId'] as int;
          expect(call.arguments['deviceId'], 'test-air5');
          expect(id, isNot(previousSession));
          if (previousSession != null) {
            await event({'type': 'closed', 'sessionId': previousSession});
          }
          previousSession = id;
          // A partial reply can arrive before connect() returns to Dart.
          await event({
            'type': 'bytes',
            'sessionId': id,
            'bytes': reply.sublist(0, 3),
          });
        case 'write':
          expect(call.arguments['bytes'], [0xaa, 7, 0, 0, 6, 1, 0, 0, 0]);
          expect(call.arguments['sessionId'], previousSession);
          await event({
            'type': 'bytes',
            'sessionId': previousSession,
            'bytes': reply.sublist(3),
          });
        case 'disconnect':
          expect(call.arguments['sessionId'], previousSession);
      }
      return null;
    });

    final probe = AndroidBatteryProbeTransport();
    for (var attempt = 0; attempt < 2; attempt++) {
      expect(await readBatteryOnce(probe), {
        1: (percent: 82, charging: false),
        2: (percent: 76, charging: true),
      });
    }
    const exchange = [
      'listPaired',
      'listen',
      'connect',
      'write',
      'disconnect',
      'cancel',
    ];
    expect(calls, [...exchange, ...exchange]);
  });

  testWidgets('probe explains when no transport is available', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: BatteryProbePage(transport: null)),
    );

    expect(
      find.text('Live battery reads aren’t available on this platform yet.'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
