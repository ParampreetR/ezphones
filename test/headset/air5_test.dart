import 'dart:typed_data';

import 'package:ezphones/headset/protocol/air5.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectRequest(Air5Request request, int command, List<int> payload) {
    expect(request.command, command);
    expect(request.payload, payload);
  }

  test('read battery', () {
    final request = Air5.readBattery();
    expectRequest(request, 0x0106, []);
    expect(request.encode(0), [0xaa, 7, 0, 0, 6, 1, 0, 0, 0]);
  });

  test('read listening mode', () {
    expectRequest(Air5.readListeningMode(), 0x010c, [1, 1]);
  });

  test('set listening mode', () {
    final anc = Air5.setListeningMode(ListeningMode.anc);
    expectRequest(anc, 0x0404, [1, 1, 8]);
    expect(anc.encode(0), [0xaa, 0x0a, 0, 0, 4, 4, 0, 3, 0, 1, 1, 8]);
    expectRequest(Air5.setListeningMode(ListeningMode.transparency), 0x0404, [
      1,
      1,
      2,
    ]);
    expectRequest(Air5.setListeningMode(ListeningMode.off), 0x0404, [1, 1, 1]);
  });

  test('read all features or a subset', () {
    expectRequest(Air5.readFeatures(), 0x010d, [3, 6, 0x1a, 0x1d]);
    expectRequest(Air5.readFeatures({Air5Feature.dynamicBass}), 0x010d, [
      1,
      0x1d,
    ]);
  });

  test('set individual features', () {
    final windOn = Air5.setFeature(Air5Feature.windNoiseControl, true);
    expectRequest(windOn, 0x0403, [0x1a, 1]);
    expect(windOn.encode(9), [0xaa, 9, 0, 0, 3, 4, 9, 2, 0, 0x1a, 1]);
    expectRequest(Air5.setFeature(Air5Feature.gameMode, false), 0x0403, [6, 0]);
    expectRequest(Air5.setFeature(Air5Feature.dynamicBass, true), 0x0403, [
      0x1d,
      1,
    ]);
  });

  test('request Find start and stop', () {
    expectRequest(Air5.find(true), 0x0400, [1]);
    expectRequest(Air5.find(false), 0x0400, [0]);
  });

  test('read notification capabilities', () {
    expectRequest(Air5.readNotificationCapabilities(), 0x0200, []);
  });

  test('register a supported notification', () {
    expectRequest(Air5.registerNotification(Air5Event.battery), 0x0201, [1]);
    expectRequest(Air5.registerNotification(Air5Event.listeningMode), 0x0201, [
      3,
    ]);
  });

  test('listening mode reply requires success, the expected action and type, and a known mode', () {
    expect(
      Air5.decodeListeningMode(Uint8List.fromList([0, 1, 1, 2])),
      ListeningMode.transparency,
    );
    for (final invalid in [
      [1, 1, 1, 2],
      [0, 2, 1, 2],
      [0, 1, 2, 2],
      [0, 1, 1, 3],
      [0, 1, 1],
    ]) {
      expect(Air5.decodeListeningMode(Uint8List.fromList(invalid)), isNull);
    }
  });

  test('feature reply ignores unknown IDs and treats nonzero as on', () {
    final payload = Uint8List.fromList([0, 4, 6, 2, 0x1a, 0, 0x1d, 1, 0xff, 0]);
    expect(Air5.decodeFeatures(payload), {
      Air5Feature.gameMode: true,
      Air5Feature.windNoiseControl: false,
      Air5Feature.dynamicBass: true,
    });
    expect(Air5.decodeFeatures(payload.sublist(0, 9)), isNull);
    expect(Air5.decodeFeatures(Uint8List.fromList([1, 1, 6, 1])), isNull);
  });

  test(
    'notification capabilities include only advertised supported events',
    () {
      final payload = Uint8List.fromList([0, 4, 3, 1, 3, 0xff]);
      expect(Air5.decodeNotificationCapabilities(payload), {
        Air5Event.battery,
        Air5Event.listeningMode,
      });
      expect(
        Air5.decodeNotificationCapabilities(Uint8List.fromList([0, 0])),
        isEmpty,
      );
      expect(
        Air5.decodeNotificationCapabilities(payload.sublist(0, 5)),
        isNull,
      );
      expect(
        Air5.decodeNotificationCapabilities(Uint8List.fromList([1, 1, 1])),
        isNull,
      );
    },
  );

  test('battery notification has an event ID and omits the reply status', () {
    expect(
      Air5.decodeBatteryNotification(Uint8List.fromList([1, 1, 1, 0x52])),
      {1: (percent: 82, charging: false)},
    );
    expect(
      Air5.decodeBatteryNotification(Uint8List.fromList([3, 1, 1, 0x52])),
      isNull,
    );
    expect(
      Air5.decodeBatteryNotification(Uint8List.fromList([1, 1, 1])),
      isNull,
    );
  });

  test('listening mode notification supports both action layouts', () {
    for (final payload in [
      [3, 1, 1, 8],
      [3, 1, 8],
    ]) {
      expect(
        Air5.decodeListeningModeNotification(Uint8List.fromList(payload)),
        ListeningMode.anc,
      );
    }
    for (final invalid in [
      [0xff, 1, 8],
      [3, 2, 8],
      [3, 1, 1, 0xff],
      [3, 1],
    ]) {
      expect(
        Air5.decodeListeningModeNotification(Uint8List.fromList(invalid)),
        isNull,
      );
    }
  });
}
