import 'dart:async';
import 'dart:typed_data';

import 'package:ezphones/headset/data/headset_transport.dart';

class FakeHeadsetTransport implements HeadsetTransport {
  @override
  Future<void> dispose() => disconnect();

  static const device = (id: 'fake', name: 'realme Buds Air 5');
  final writes = <Uint8List>[];
  StreamController<Uint8List>? _incoming;

  @override
  Future<List<PairedDevice>> listPaired() async => [device];

  @override
  Future<Stream<Uint8List>> connect(String deviceId) async {
    if (deviceId != device.id || _incoming != null) {
      throw const HeadsetTransportException(DeviceIssue.connectionFailed);
    }
    final incoming = StreamController<Uint8List>();
    _incoming = incoming;
    return incoming.stream;
  }

  @override
  Future<void> write(Uint8List bytes) async {
    if (_incoming == null) throw StateError('Fake is disconnected.');
    writes.add(Uint8List.fromList(bytes));
  }

  void receive(List<int> bytes) => _incoming?.add(Uint8List.fromList(bytes));

  @override
  Future<void> disconnect() async {
    final incoming = _incoming;
    _incoming = null;
    if (incoming != null) unawaited(incoming.close());
  }
}
