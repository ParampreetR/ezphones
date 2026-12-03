import 'dart:async';
import 'dart:typed_data';

import '../protocol/air5.dart';
import '../protocol/codec.dart';

/// Moves raw bytes for one battery probe. Closing must release a pending read
/// or connect so the caller can time out and open a fresh connection.
abstract interface class BatteryProbeTransport {
  Future<void> open();
  Future<void> write(Uint8List bytes);
  Future<Uint8List> read();
  Future<void> close();
}

/// An error with a message that is safe to show in the probe screen.
class BatteryProbeException implements Exception {
  const BatteryProbeException(this.message);

  final String message;
}

const _probeTimeout = Duration(seconds: 12);

Future<Map<int, BatteryReading>> readBatteryOnce(
  BatteryProbeTransport transport,
) async {
  final decoder = FrameDecoder();
  var timedOut = false;

  // Future.timeout stops waiting, but a transport operation can still finish later.
  void stopIfTimedOut() {
    if (timedOut) throw TimeoutException('Battery probe expired.');
  }

  Future<Map<int, BatteryReading>> exchange() async {
    await transport.open();
    stopIfTimedOut();
    final request = Air5.readBattery().encode(0);
    await transport.write(request);

    // A socket read may contain only part of a reply. Reuse the decoder
    // across reads so it can assemble the pieces.
    while (true) {
      stopIfTimedOut();
      final chunk = await transport.read();
      stopIfTimedOut();
      if (chunk.isEmpty) {
        throw StateError('The earbuds returned no bytes.');
      }
      for (final packet in decoder.push(chunk)) {
        if (packet.command != Air5.batteryReply) continue;
        final readings = decodeBattery(packet.payload);
        if (readings != null) return readings;
      }
    }
  }

  try {
    return await exchange().timeout(
      _probeTimeout,
      onTimeout: () {
        timedOut = true;
        throw TimeoutException('Battery probe expired.');
      },
    );
  } finally {
    // Closing also releases a native read that is still blocked.
    await transport.close();
  }
}
