import 'dart:async';
import 'dart:typed_data';

import 'android_headset_transport.dart';
import 'battery_probe.dart';
import 'headset_transport.dart';

/// Keeps the standalone battery probe on the same Android socket as the dashboard.
class AndroidBatteryProbeTransport implements BatteryProbeTransport {
  AndroidBatteryProbeTransport({HeadsetTransport? transport})
    : _transport = transport ?? AndroidHeadsetTransport();

  final HeadsetTransport _transport;
  StreamIterator<Uint8List>? _incoming;
  int _attempt = 0;

  @override
  Future<void> open() async {
    final attempt = ++_attempt;
    try {
      final devices = await _transport.listPaired();
      if (attempt != _attempt) return;
      final matches = devices.where(
        (device) => device.name.toLowerCase() == 'realme buds air 5',
      );
      if (matches.length != 1) {
        throw const BatteryProbeException(
          'Pair one device named realme Buds Air 5 in Android Settings.',
        );
      }
      final stream = await _transport.connect(matches.single.id);
      if (attempt == _attempt) _incoming = StreamIterator(stream);
    } on HeadsetTransportException catch (error) {
      throw _probeError(error);
    }
  }

  @override
  Future<void> write(Uint8List bytes) async {
    try {
      await _transport.write(bytes);
    } on HeadsetTransportException catch (error) {
      throw _probeError(error);
    }
  }

  @override
  Future<Uint8List> read() async {
    final incoming = _incoming;
    try {
      if (incoming != null && await incoming.moveNext()) {
        return incoming.current;
      }
      return Uint8List(0);
    } on HeadsetTransportException catch (error) {
      throw _probeError(error);
    }
  }

  @override
  Future<void> close() async {
    _attempt++;
    final incoming = _incoming;
    _incoming = null;
    try {
      await _transport.dispose();
    } on HeadsetTransportException catch (error) {
      throw _probeError(error);
    } finally {
      await incoming?.cancel();
    }
  }

  BatteryProbeException _probeError(HeadsetTransportException error) =>
      BatteryProbeException(
        error.message ?? 'Android could not read the battery.',
      );
}
