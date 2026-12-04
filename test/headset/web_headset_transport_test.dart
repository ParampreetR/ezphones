import 'dart:async';
import 'dart:typed_data';

import 'package:ezphones/headset/data/battery_probe.dart';
import 'package:ezphones/headset/data/headset_session.dart';
import 'package:ezphones/headset/data/headset_snapshot.dart';
import 'package:ezphones/headset/data/web_headset_transport.dart';
import 'package:ezphones/headset/protocol/air5.dart';
import 'package:ezphones/headset/protocol/codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'browser dashboard reads current settings and confirms a write',
    () async {
      final port = _MockSerial();
      final transport = WebHeadsetTransport(port);
      final session = HeadsetSession(
        transport,
        writeSpacing: Duration.zero,
        syncSpacing: Duration.zero,
        confirmationDelay: Duration.zero,
      );
      addTearDown(session.dispose);

      final device = (await transport.listPaired()).single;
      final ready = session.snapshots.firstWhere(
        (state) => state.connection == HeadsetConnection.ready,
      );
      await session.connect(device);
      final initial = await ready;
      expect(initial.features[Air5Feature.dynamicBass], false);
      expect(initial.features[Air5Feature.gameMode], true);
      expect(initial.battery[1]?.percent, 54);
      expect(initial.battery[3], isNull);

      final confirmed = session.snapshots.firstWhere(
        (state) =>
            state.features[Air5Feature.dynamicBass] == true &&
            state.pendingFeatures.isEmpty,
      );
      await session.setFeature(Air5Feature.dynamicBass, true);
      await confirmed;
      await session.disconnect();
      expect(port.closes, 1);
    },
  );

  test(
    'cancelling a browser chooser releases the dashboard connection',
    () async {
      final port = _MockSerial()..opening = Completer<void>();
      final transport = WebHeadsetTransport(port);
      final session = HeadsetSession(transport);
      addTearDown(session.dispose);

      final device = (await transport.listPaired()).single;
      final opening = session.connect(device);
      await session.disconnect();
      await opening;
      expect(
        session.currentSnapshot.connection,
        HeadsetConnection.disconnected,
      );
      expect(port.closes, 1);
      port.opening!.complete();
    },
  );
}

class _MockSerial implements BatteryProbeTransport {
  Completer<void>? opening;
  Completer<Uint8List>? _read;
  final _replies = <Uint8List>[];
  bool _bass = false;
  int closes = 0;

  @override
  Future<void> open() async => await opening?.future;

  @override
  Future<void> write(Uint8List bytes) async {
    final packet = FrameDecoder().push(bytes).single;
    final (command, payload) = switch (packet.command) {
      0x0106 => (Air5.batteryReply, [0, 1, 1, 54]),
      0x010c => (Air5.listeningModeReply, [0, 1, 1, 2]),
      0x010d => (Air5.featuresReply, [0, 2, 6, 1, 0x1d, _bass ? 1 : 0]),
      0x0200 => (Air5.notificationCapabilitiesReply, [0, 0]),
      _ => (null, null),
    };
    if (packet.command == 0x0403) _bass = packet.payload[1] != 0;
    if (command == null || payload == null) return;
    final reply = encodeFrame(command, packet.transfer, payload);
    _replies.addAll([reply.sublist(0, 3), reply.sublist(3)]);
    _read?.complete(_replies.removeAt(0));
    _read = null;
  }

  @override
  Future<Uint8List> read() {
    if (_replies.isNotEmpty) return Future.value(_replies.removeAt(0));
    final read = Completer<Uint8List>();
    _read = read;
    return read.future;
  }

  @override
  Future<void> close() async {
    closes++;
    _read?.complete(Uint8List(0));
    _read = null;
    _replies.clear();
  }
}
