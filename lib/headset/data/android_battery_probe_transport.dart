import 'package:flutter/services.dart';

import 'battery_probe.dart';

/// Connects the shared battery probe to the Kotlin RFCOMM bridge.
class AndroidBatteryProbeTransport implements BatteryProbeTransport {
  const AndroidBatteryProbeTransport();

  static const _channel = MethodChannel('ezphones/probe');

  @override
  Future<void> open() => _invoke<void>('open');

  @override
  Future<void> write(Uint8List bytes) => _invoke<void>('write', bytes);

  @override
  Future<Uint8List> read() async {
    final bytes = await _invoke<Uint8List>('read');
    return bytes ?? Uint8List(0);
  }

  @override
  Future<void> close() => _invoke<void>('close');

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw BatteryProbeException(
        error.message ?? 'Android could not read the battery.',
      );
    } on MissingPluginException {
      throw const BatteryProbeException(
        'The Android Bluetooth bridge is unavailable. Restart after native edits.',
      );
    }
  }
}
