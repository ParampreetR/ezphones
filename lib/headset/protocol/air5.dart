import 'dart:typed_data';

import 'codec.dart';

enum ListeningMode {
  anc(0x08),
  transparency(0x02),
  off(0x01);

  const ListeningMode(this._wireValue);
  final int _wireValue;
}

enum Air5Feature {
  gameMode(0x06),
  windNoiseControl(0x1a),
  dynamicBass(0x1d);

  const Air5Feature(this._wireId);
  final int _wireId;
}

enum Air5Event {
  battery(0x01),
  listeningMode(0x03);

  const Air5Event(this._wireId);
  final int _wireId;
}

/// A command and its payload. The caller assigns the transfer ID when sending.
class Air5Request {
  Air5Request._(this.command, List<int> payload)
    : payload = List.unmodifiable(payload);

  final int command;
  final List<int> payload;

  Uint8List encode(int transferId) => encodeFrame(command, transferId, payload);
}

abstract final class Air5 {
  static const batteryReply = 0x8106;
  static const listeningModeReply = 0x810c;
  static const featuresReply = 0x810d;
  static const notificationCapabilitiesReply = 0x8200;
  static const notification = 0x0204;

  static const _listeningModeAction = 0x01;
  static const _listeningModeType = 0x01;

  static Air5Request readBattery() => Air5Request._(0x0106, []);

  static Air5Request readListeningMode() =>
      Air5Request._(0x010c, [_listeningModeAction, _listeningModeType]);

  static Air5Request setListeningMode(ListeningMode mode) => Air5Request._(
    0x0404,
    [_listeningModeAction, _listeningModeType, mode._wireValue],
  );

  static Air5Request readFeatures([Set<Air5Feature>? features]) {
    final ids = [
      for (final feature in features ?? Air5Feature.values) feature._wireId,
    ];
    return Air5Request._(0x010d, [ids.length, ...ids]);
  }

  static Air5Request setFeature(Air5Feature feature, bool enabled) =>
      Air5Request._(0x0403, [feature._wireId, enabled ? 1 : 0]);

  /// Requests a start or stop. The protocol has no known Find confirmation.
  static Air5Request find(bool enabled) =>
      Air5Request._(0x0400, [enabled ? 1 : 0]);

  static Air5Request readNotificationCapabilities() =>
      Air5Request._(0x0200, []);

  static Air5Request registerNotification(Air5Event event) =>
      Air5Request._(0x0201, [event._wireId]);

  static ListeningMode? decodeListeningMode(Uint8List payload) {
    if (payload.length < 4 || payload[0] != 0) return null;
    return _decodeMode(payload[1], payload[2], payload[3]);
  }

  static Map<Air5Feature, bool>? decodeFeatures(Uint8List payload) {
    if (payload.length < 2 || payload[0] != 0) return null;
    final end = 2 + payload[1] * 2;
    if (payload.length < end) return null;

    final features = <Air5Feature, bool>{};
    for (var offset = 2; offset < end; offset += 2) {
      for (final feature in Air5Feature.values) {
        if (payload[offset] == feature._wireId) {
          features[feature] = payload[offset + 1] != 0;
          break;
        }
      }
    }
    return Map.unmodifiable(features);
  }

  static Set<Air5Event>? decodeNotificationCapabilities(Uint8List payload) {
    if (payload.length < 2 || payload[0] != 0) return null;
    final end = 2 + payload[1];
    if (payload.length < end) return null;

    final ids = payload.sublist(2, end);
    return Set.unmodifiable(
      Air5Event.values.where((event) => ids.contains(event._wireId)),
    );
  }

  static Map<int, BatteryReading>? decodeBatteryNotification(
    Uint8List payload,
  ) {
    if (payload.isEmpty || payload[0] != Air5Event.battery._wireId) return null;
    return decodeBattery(Uint8List.sublistView(payload, 1), notification: true);
  }

  static ListeningMode? decodeListeningModeNotification(Uint8List payload) {
    if (payload.isEmpty || payload[0] != Air5Event.listeningMode._wireId) {
      return null;
    }
    // Some notifications omit the action byte and imply action 01.
    if (payload.length == 3) {
      return _decodeMode(_listeningModeAction, payload[1], payload[2]);
    }
    if (payload.length < 4) return null;
    return _decodeMode(payload[1], payload[2], payload[3]);
  }

  static ListeningMode? _decodeMode(int action, int type, int value) {
    if (action != _listeningModeAction || type != _listeningModeType) {
      return null;
    }
    for (final mode in ListeningMode.values) {
      if (mode._wireValue == value) return mode;
    }
    return null;
  }
}

/// The charge level and charging state of one earbud or the case.
typedef BatteryReading = ({int percent, bool charging});

/// Returns readings by role (1 left, 2 right, 3 case), or null for invalid data.
/// A role omitted by the device is absent from the result.
Map<int, BatteryReading>? decodeBattery(
  Uint8List payload, {
  bool notification = false,
}) {
  // A reply starts with a status byte. A notification starts with the count.
  final offset = notification ? 0 : 1;
  if (payload.length <= offset || (!notification && payload[0] != 0)) {
    return null;
  }
  final count = payload[offset];
  if (count == 0 || payload.length < offset + 1 + count * 2) return null;
  final readings = <int, BatteryReading>{};
  for (var i = 0; i < count; i++) {
    final role = payload[offset + 1 + i * 2];
    final value = payload[offset + 2 + i * 2];
    final percent = value & 0x7f;
    if (role < 1 || role > 3 || percent > 100) return null;
    readings[role] = (percent: percent, charging: (value & 0x80) != 0);
  }
  return Map.unmodifiable(readings);
}
