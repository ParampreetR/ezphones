import 'dart:typed_data';

typedef PairedDevice = ({String id, String name});

abstract interface class HeadsetTransport {
  Future<List<PairedDevice>> listPaired();
  Future<Stream<Uint8List>> connect(String deviceId);
  Future<void> write(Uint8List bytes);

  /// Closes the active link and releases any pending connection or I/O.
  Future<void> disconnect();
  Future<void> dispose();
}

enum DeviceIssue { permissionDenied, bluetoothOff, connectionFailed }

class HeadsetTransportException implements Exception {
  const HeadsetTransportException(this.issue, [this.message]);
  final DeviceIssue issue;
  final String? message;
}
