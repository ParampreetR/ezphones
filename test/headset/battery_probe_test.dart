import 'package:ezphones/headset/data/android_battery_probe_transport.dart';
import 'package:ezphones/battery_probe_main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('battery probe closes each connection and can read again', (
    tester,
  ) async {
    const channel = MethodChannel('ezphones/probe');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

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
    var reads = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'open':
          reads = 0;
        case 'write':
          expect(call.arguments, [0xaa, 7, 0, 0, 6, 1, 0, 0, 0]);
        case 'read':
          return reads++ == 0 ? reply.sublist(0, 3) : reply.sublist(3);
      }
      return null;
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: BatteryProbePage(transport: AndroidBatteryProbeTransport()),
      ),
    );
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.text('Read battery'));
      await tester.pumpAndSettle();
      expect(
        find.text('Left: 82%\nRight: 76% (charging)\nCase: Unavailable'),
        findsOneWidget,
      );
    }
    const exchange = ['open', 'write', 'read', 'read', 'close'];
    expect(calls, [...exchange, ...exchange]);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));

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
