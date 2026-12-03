import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:ezphones/headset/data/headset_session.dart';
import 'package:ezphones/headset/data/headset_snapshot.dart';
import 'package:ezphones/headset/presentation/headset_cubit.dart';
import 'package:ezphones/headset/presentation/headset_state.dart';
import 'package:ezphones/headset/protocol/air5.dart';
import 'package:ezphones/headset/protocol/codec.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_headset_transport.dart';

const _batteryReply = [
  0xaa,
  0x0f,
  0,
  0,
  6,
  0x81,
  0,
  8,
  0,
  0,
  3,
  1,
  82,
  2,
  0xcc,
  3,
  91,
];

void _reportInitialState(FakeHeadsetTransport transport) {
  transport.receive(_batteryReply.sublist(0, 3));
  transport.receive(_batteryReply.sublist(3));
  transport.receive(encodeFrame(Air5.listeningModeReply, 1, [0, 1, 1, 8]));
  transport.receive(
    encodeFrame(Air5.featuresReply, 2, [0, 3, 6, 1, 0x1a, 0, 0x1d, 1]),
  );
  transport.receive(
    encodeFrame(Air5.notificationCapabilitiesReply, 3, [0, 2, 1, 0xff]),
  );
}

HeadsetSession _session(FakeHeadsetTransport transport) => HeadsetSession(
  transport,
  writeSpacing: Duration.zero,
  syncSpacing: Duration.zero,
  confirmationDelay: const Duration(milliseconds: 10),
  readTimeout: const Duration(milliseconds: 100),
);

List<Packet> _packets(List<Uint8List> writes) => [
  for (final write in writes) FrameDecoder().push(write).single,
];

void main() {
  group('headset session', () {
    late FakeHeadsetTransport transport;
    late HeadsetSession session;

    setUp(() {
      transport = FakeHeadsetTransport();
      session = _session(transport);
    });

    tearDown(() => session.dispose());

    Future<void> connectReady() async {
      await session.connect(FakeHeadsetTransport.device);
      final ready = session.snapshots.firstWhere(
        (snapshot) => snapshot.connection == HeadsetConnection.ready,
      );
      _reportInitialState(transport);
      await ready;
    }

    test(
      'initial request order, split battery reply, and advertised registration',
      () async {
        final registration = session.snapshots.firstWhere(
          (snapshot) => snapshot.diagnostics.any(
            (event) => event.message == 'Sent command 0x0201',
          ),
        );
        await connectReady();
        await registration;
        expect(transport.writes.first, [0xaa, 7, 0, 0, 6, 1, 0, 0, 0]);
        final packets = _packets(transport.writes);
        expect(packets.map((packet) => packet.command), [
          0x0106,
          0x010c,
          0x010d,
          0x0200,
          0x0201,
        ]);
        expect(packets.map((packet) => packet.transfer), [0, 1, 2, 3, 4]);
        expect(packets.last.payload, [1]);
        expect(session.currentSnapshot.battery, {
          1: (percent: 82, charging: false),
          2: (percent: 76, charging: true),
          3: (percent: 91, charging: false),
        });
      },
    );

    test('keeps the confirmed mode until a matching read comes back', () async {
      await connectReady();
      await session.setMode(ListeningMode.transparency);
      expect(session.currentSnapshot.mode, ListeningMode.anc);
      expect(session.currentSnapshot.pendingMode, ListeningMode.transparency);
      final queried = session.snapshots.firstWhere(
        (state) =>
            state.diagnostics
                .where((event) => event.message == 'Sent command 0x010c')
                .length ==
            2,
      );
      await queried;
      final confirmed = session.snapshots.firstWhere(
        (state) =>
            state.mode == ListeningMode.transparency &&
            state.pendingMode == null,
      );
      // The device's transfer ID is not assumed to echo the request.
      transport.receive(encodeFrame(Air5.listeningModeReply, 99, [0, 1, 1, 2]));
      await confirmed;
    });

    test(
      'independent feature timeout leaves its previous value intact',
      () async {
        await connectReady();
        await session.setFeature(Air5Feature.windNoiseControl, true);
        await session.setFeature(Air5Feature.dynamicBass, false);
        final bassConfirmed = session.snapshots.firstWhere(
          (state) => state.features[Air5Feature.dynamicBass] == false,
        );
        transport.receive(encodeFrame(Air5.featuresReply, 0, [0, 1, 0x1d, 0]));
        final snapshot = await bassConfirmed;
        expect(snapshot.pendingFeatures, {Air5Feature.windNoiseControl: true});
        final timedOut = await session.snapshots.firstWhere(
          (state) => state.error == 'Couldn’t confirm the change.',
        );
        expect(timedOut.features[Air5Feature.windNoiseControl], false);
        expect(timedOut.pendingFeatures, isEmpty);
        expect(timedOut.features[Air5Feature.dynamicBass], false);
      },
    );

    test(
      'link loss while pending clears state and reconnect starts fresh',
      () async {
        await connectReady();
        await session.setMode(ListeningMode.off);
        expect(session.currentSnapshot.pendingMode, ListeningMode.off);
        final lost = session.snapshots.firstWhere(
          (state) => state.error == 'Bluetooth link lost.',
        );
        await transport.disconnect();
        final disconnected = await lost;
        expect(disconnected.battery, isEmpty);
        expect(disconnected.mode, isNull);
        expect(disconnected.pendingMode, isNull);
        transport.writes.clear();
        await session.connect(FakeHeadsetTransport.device);
        expect(session.currentSnapshot.battery, isEmpty);
        expect(_packets(transport.writes).first.transfer, 0);
        final synced = session.snapshots.firstWhere(
          (state) => state.connection == HeadsetConnection.ready,
        );
        _reportInitialState(transport);
        expect((await synced).mode, ListeningMode.anc);
      },
    );

    test(
      'initial read deadlines make refresh available with unknown readings',
      () async {
        await session.connect(FakeHeadsetTransport.device);
        final ready = await session.snapshots.firstWhere(
          (state) => state.connection == HeadsetConnection.ready,
        );
        expect(ready.battery, isEmpty);
        expect(ready.features, isEmpty);
        expect(ready.mode, isNull);
        await session.refresh();
        expect(session.currentSnapshot.connection, HeadsetConnection.syncing);
      },
    );
  });

  final transport = FakeHeadsetTransport();
  blocTest<HeadsetCubit, HeadsetState>(
    'Cubit publishes connecting, syncing, then ready',
    build: () => HeadsetCubit(_session(transport)),
    act: (cubit) async {
      await cubit.connect(FakeHeadsetTransport.device);
      final ready = cubit.stream.firstWhere(
        (state) => state.snapshot.connection == HeadsetConnection.ready,
      );
      _reportInitialState(transport);
      await ready;
    },
    verify: (cubit) => expect(cubit.state.snapshot.battery[1]?.percent, 82),
    expect: () => predicate<List<HeadsetState>>((states) {
      final phases = states.map((state) => state.snapshot.connection);
      return phases.toSet().join(',') ==
          [
            HeadsetConnection.connecting,
            HeadsetConnection.syncing,
            HeadsetConnection.ready,
          ].join(',');
    }, 'connecting, syncing, then ready'),
  );
}
