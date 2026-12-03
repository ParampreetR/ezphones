import 'dart:js_interop';
import 'dart:typed_data';

import 'battery_probe.dart';

@JS('ezphonesWebSerial')
external _WebSerial? get _webSerial;

extension type _WebSerial(JSObject _) implements JSObject {
  external bool get available;
  external _SerialConnection createConnection();
}

extension type _SerialConnection(JSObject _) implements JSObject {
  external JSPromise<JSAny?> open();
  external JSPromise<JSAny?> write(JSUint8Array bytes);
  external JSPromise<JSUint8Array> read();
  external JSPromise<JSAny?> close();
}

BatteryProbeTransport? createWebBatteryProbeTransport() {
  final serial = _webSerial;
  if (serial == null || !serial.available) return null;
  return _WebBatteryProbeTransport(serial);
}

class _WebBatteryProbeTransport implements BatteryProbeTransport {
  _WebBatteryProbeTransport(this._serial);

  final _WebSerial _serial;
  _SerialConnection? _connection;

  @override
  Future<void> open() async {
    final connection = _serial.createConnection();
    _connection = connection;
    try {
      // Open the chooser directly from the button tap to retain user activation.
      await connection.open().toDart;
    } catch (_) {
      throw const BatteryProbeException(
        'Could not open the earbuds. Pair your Air 5 in Bluetooth settings '
        'and select its Bluetooth serial port in Chrome.',
      );
    }
  }

  @override
  Future<void> write(Uint8List bytes) async {
    try {
      await _connection!.write(bytes.toJS).toDart;
    } catch (_) {
      throw const BatteryProbeException('Could not send the battery request.');
    }
  }

  @override
  Future<Uint8List> read() async {
    try {
      final bytes = await _connection!.read().toDart;
      return bytes.toDart;
    } catch (_) {
      throw const BatteryProbeException('Could not read from the earbuds.');
    }
  }

  @override
  Future<void> close() async {
    final connection = _connection;
    _connection = null;
    if (connection == null) return;
    try {
      await connection.close().toDart;
    } catch (_) {
      throw const BatteryProbeException(
        'Could not close the browser serial port.',
      );
    }
  }
}
