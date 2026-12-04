import 'dart:async';
import 'dart:typed_data';

import '../protocol/air5.dart';
import '../protocol/codec.dart';
import 'headset_transport.dart';

/// An in-memory Air 5 that answers the same requests as a real device.
class DemoHeadsetTransport implements HeadsetTransport {
  @override
  Future<void> dispose() => disconnect();

  static const device = (id: 'demo', name: 'realme Buds Air 5');
  StreamController<Uint8List>? _incoming;
  final _decoder = FrameDecoder();
  final _features = <int, int>{6: 1, 0x1a: 0, 0x1d: 1};
  List<int> _mode = [1, 1, 8];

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
    final incoming = _incoming;
    if (incoming == null) throw StateError('The demo headset is disconnected.');
    for (final packet in _decoder.push(bytes)) {
      final reply = _reply(packet);
      if (reply != null) {
        // Keep the response asynchronous, like a real socket read.
        scheduleMicrotask(() {
          if (identical(_incoming, incoming)) incoming.add(reply);
        });
      }
    }
  }

  Uint8List? _reply(Packet packet) {
    final payload = packet.payload;
    final (command, body) = switch (packet.command) {
      0x0106 => (Air5.batteryReply, [0, 2, 1, 82, 2, 0xcc]),
      0x010c => (Air5.listeningModeReply, [0, ..._mode]),
      0x010d => (Air5.featuresReply, _featureReply(payload)),
      0x0200 => (Air5.notificationCapabilitiesReply, [0, 2, 1, 3]),
      _ => (null, null),
    };
    if (command != null && body != null) {
      return encodeFrame(command, packet.transfer, body);
    }
    if (packet.command == 0x0404 && payload.length == 3) {
      _mode = payload.toList();
    }
    if (packet.command == 0x0403 && payload.length == 2) {
      _features[payload[0]] = payload[1];
    }
    return null;
  }

  List<int> _featureReply(Uint8List request) {
    final ids = request.skip(1).where(_features.containsKey).toList();
    return [
      0,
      ids.length,
      for (final id in ids) ...[id, _features[id]!],
    ];
  }

  @override
  Future<void> disconnect() async {
    final incoming = _incoming;
    _incoming = null;
    _decoder.reset();
    if (incoming != null) unawaited(incoming.close());
  }
}
