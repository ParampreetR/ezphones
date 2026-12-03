import 'dart:typed_data';

/// A decoded message with its command, transfer ID, and payload bytes.
class Packet {
  const Packet(this.command, this.transfer, this.payload);
  final int command;
  final int transfer;
  final Uint8List payload;
}

/// Packs a message into a frame ready to send over the socket.
Uint8List encodeFrame(int command, int transfer, List<int> payload) {
  RangeError.checkValueInInterval(command, 0, 0xffff);
  RangeError.checkValueInInterval(transfer, 0, 0xff);
  RangeError.checkValueInInterval(payload.length, 0, 0xffff);
  for (final byte in payload) {
    RangeError.checkValueInInterval(byte, 0, 0xff);
  }
  final packet = ByteData(5 + payload.length)
    ..setUint16(0, command, Endian.little)
    ..setUint8(2, transfer)
    ..setUint16(3, payload.length, Endian.little);
  final bytes = packet.buffer.asUint8List()
    ..setRange(5, 5 + payload.length, payload);

  // Seven bits of length per byte, high bit set when another byte follows.
  var remaining = bytes.length + 2;
  final lengthBytes = <int>[];
  do {
    final lowBits = remaining & 0x7f;
    remaining >>= 7;
    lengthBytes.add(lowBits | (remaining == 0 ? 0 : 0x80));
  } while (remaining != 0);

  return Uint8List.fromList([0xaa, ...lengthBytes, 0, 0, ...bytes]);
}

/// Turns incoming chunks into packets and keeps partial frames for the next read.
class FrameDecoder {
  FrameDecoder({this.onUnsupportedFragment});

  final void Function()? onUnsupportedFragment;
  final _buffer = <int>[];

  void reset() => _buffer.clear();

  List<Packet> push(Uint8List chunk) {
    _buffer.addAll(chunk);
    final packets = <Packet>[];
    var cursor = 0;

    while (cursor < _buffer.length) {
      final start = _buffer.indexOf(0xaa, cursor);
      if (start == -1) {
        cursor = _buffer.length;
        break;
      }
      cursor = start;
      var headerEnd = start + 1;
      var length = 0;
      var completeLength = false;
      for (var i = 0; i < 3 && headerEnd < _buffer.length; i++) {
        final byte = _buffer[headerEnd++];
        length |= (byte & 0x7f) << (i * 7);
        if ((byte & 0x80) == 0) {
          completeLength = true;
          break;
        }
      }
      if (!completeLength) {
        if (headerEnd - start < 4) break;
        cursor++;
        continue;
      }
      // Two wrapper bytes plus a five-byte packet header and payload.
      if (length < 2 || length > 65542) {
        cursor++;
        continue;
      }
      final end = headerEnd + length;
      if (end > _buffer.length) break;
      cursor = end;

      // Fragmented frames need a different parser. Consume the wrapper.
      if ((_buffer[headerEnd] & 3) != 0) {
        onUnsupportedFragment?.call();
        continue;
      }
      if (length < 7) continue;
      final inner = headerEnd + 2;
      final bodyLength = _buffer[inner + 3] | (_buffer[inner + 4] << 8);
      if (bodyLength != length - 7) continue;
      packets.add(
        Packet(
          _buffer[inner] | (_buffer[inner + 1] << 8),
          _buffer[inner + 2],
          Uint8List.fromList(_buffer.sublist(inner + 5, end)),
        ),
      );
    }
    // Discard processed bytes and leave any unfinished frame in the buffer.
    _buffer.removeRange(0, cursor);
    return packets;
  }
}
