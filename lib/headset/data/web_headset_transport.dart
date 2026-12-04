import 'dart:async';
import 'dart:typed_data';

import 'battery_probe.dart';
import 'headset_transport.dart';

/// Adapts the existing Web Serial connection to the dashboard's byte stream.
class WebHeadsetTransport implements HeadsetTransport {
  WebHeadsetTransport(this._serial);

  static const _chooserDevice = (id: 'web-serial', name: 'realme Buds Air 5');
  final BatteryProbeTransport? _serial;
  _WebLink? _link;

  @override
  Future<void> dispose() => disconnect();

  @override
  Future<List<PairedDevice>> listPaired() async {
    if (_serial == null) {
      throw const HeadsetTransportException(
        DeviceIssue.connectionFailed,
        'Use desktop Chrome on localhost or HTTPS to connect.',
      );
    }
    // Chrome owns the paired-device chooser. This row opens that chooser.
    return [_chooserDevice];
  }

  @override
  Future<Stream<Uint8List>> connect(String deviceId) async {
    final serial = _serial;
    if (serial == null || deviceId != _chooserDevice.id || _link != null) {
      throw const HeadsetTransportException(DeviceIssue.connectionFailed);
    }
    final link = _WebLink();
    _link = link;
    try {
      await Future.any([serial.open(), link.cancelled.future]);
      if (!identical(_link, link)) {
        throw const HeadsetTransportException(DeviceIssue.connectionFailed);
      }
      unawaited(_readLoop(serial, link));
      return link.bytes.stream;
    } on BatteryProbeException catch (error) {
      throw HeadsetTransportException(
        DeviceIssue.connectionFailed,
        error.message,
      );
    }
  }

  Future<void> _readLoop(BatteryProbeTransport serial, _WebLink link) async {
    try {
      while (identical(_link, link)) {
        final bytes = await serial.read();
        if (!identical(_link, link) || bytes.isEmpty) break;
        link.bytes.add(bytes);
      }
    } catch (error) {
      if (identical(_link, link)) link.bytes.addError(error);
    } finally {
      unawaited(link.bytes.close());
    }
  }

  @override
  Future<void> write(Uint8List bytes) async {
    final serial = _serial;
    if (serial == null || _link == null) {
      throw const HeadsetTransportException(DeviceIssue.connectionFailed);
    }
    await serial.write(bytes);
  }

  @override
  Future<void> disconnect() async {
    final link = _link;
    if (link == null) return;
    _link = null;
    link.cancelled.complete();
    unawaited(link.bytes.close());
    await _serial?.close();
  }
}

class _WebLink {
  final bytes = StreamController<Uint8List>();
  final cancelled = Completer<void>();
}
