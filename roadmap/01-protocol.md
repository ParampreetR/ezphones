# Dart protocol workshop

## Task 01 · Battery request and reply

**You will build** a small Dart codec and run tests without headphones. Dart code uses `int` for numbers. `0xAA` is a number written in hexadecimal. A `Uint8List` stores bytes. `ByteData` can read and write two-byte fields with the low byte first.

### 1. Create the codec

```sh
mkdir -p lib/headset/protocol test/headset
```

Create `lib/headset/protocol/codec.dart`. The inner packet has five header bytes, followed by the payload. The outer frame starts with `AA`, then a variable-length count of the control byte, sequence byte and inner packet. Start with this single-frame implementation.

```dart
import 'dart:typed_data';

class Packet {
  const Packet(this.command, this.transfer, this.payload);
  final int command;
  final int transfer;
  final Uint8List payload;
}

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

class FrameDecoder {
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
      if ((_buffer[headerEnd] & 3) != 0 || length < 7) continue;
      final inner = headerEnd + 2;
      final bodyLength = _buffer[inner + 3] | (_buffer[inner + 4] << 8);
      if (bodyLength != length - 7) continue;
      packets.add(Packet(
        _buffer[inner] | (_buffer[inner + 1] << 8),
        _buffer[inner + 2],
        Uint8List.fromList(_buffer.sublist(inner + 5, end)),
      ));
    }
    _buffer.removeRange(0, cursor);
    return packets;
  }
}

typedef BatteryReading = ({int percent, bool charging});

Map<int, BatteryReading>? decodeBattery(
  Uint8List payload, {
  bool notification = false,
}) {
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
```

### 2. Add tests

Create `test/headset/codec_test.dart`. A test fails when the actual result differs from `expect`. The fake reply below is the complete packet as it would arrive from the socket. A Dart record groups fields such as `percent` and `charging` into one value.

```dart
import 'dart:typed_data';
import 'package:ezphones/headset/protocol/codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('battery request matches the known wire bytes', () {
    expect(encodeFrame(0x0106, 0, []),
        [0xaa, 7, 0, 0, 6, 1, 0, 0, 0]);
  });

  test('battery reply can arrive in two chunks', () {
    final reply = Uint8List.fromList([
      0xaa, 0x0f, 0, 0, 6, 0x81, 0, 8, 0, 0, 3, 1, 82, 2, 0xcc, 3, 91,
    ]);
    final decoder = FrameDecoder();
    expect(decoder.push(reply.sublist(0, 3)), isEmpty);
    final packet = decoder.push(reply.sublist(3)).single;
    expect(packet.command, 0x8106);
    expect(decodeBattery(packet.payload), {
      1: (percent: 82, charging: false),
      2: (percent: 76, charging: true),
      3: (percent: 91, charging: false),
    });
  });

  test('truncated data and bad status are rejected', () {
    expect(decodeBattery(Uint8List.fromList([0, 2, 1, 80])), isNull);
    expect(decodeBattery(Uint8List.fromList([1, 1, 1, 80])), isNull);
    expect(decodeBattery(Uint8List.fromList([0, 1, 1, 101])), isNull);
    final reading = decodeBattery(Uint8List.fromList([0, 1, 1, 80]))!;
    expect(reading.containsKey(3), isFalse);
  });
}
```

```sh
dart format lib/headset test/headset
flutter test test/headset/codec_test.dart
flutter analyze
```

**Expected** “All tests passed!” and clean analysis. If the request differs at bytes 4–5, check the little-endian command order. If a split test stops working, check that each chunk goes through the same decoder instance.

### How a senior Flutter developer approaches Task 01

Write a byte-for-byte test before touching Android. A fake reply generated by the encoder can hide a mistake shared by the encoder and decoder. The test above hardcodes independent bytes for that reason. Keep byte parsing outside Flutter widgets so you can run fast tests, and represent missing readings explicitly. A missing case is different from one at 0%.

**Done when** the request byte test passes and the same decoder returns a plausible battery report even when the reply arrives in two parts.

## Task 03 · Complete the codec

**You will build** the remaining Air 5 command and report helpers. Start after Task 01. If you have the hardware, do Task 02 first so you know where transport issues end and codec issues begin.

### 1. Put the Air 5 values in one file

Create `lib/headset/protocol/air5.dart` and keep `codec.dart` responsible for generic framing. Start with this helper and add the other commands one row at a time. Dart enums let you name a fixed set of choices.

```dart
enum ListeningMode { anc, transparency, off }

List<int> noisePayload(ListeningMode mode) => [
  1,
  1,
  switch (mode) {
    ListeningMode.anc => 8,
    ListeningMode.transparency => 2,
    ListeningMode.off => 1,
  },
];
```

| Operation | Command | Payload in hex |
| --- | --- | --- |
| Read battery | `0106` | Empty |
| Read listening mode | `010C` | `01 01` |
| Set listening mode | `0404` | `01 01 08` ANC, `01 01 02` Transparency, `01 01 01` Off |
| Read features | `010D` | Number of IDs, then IDs. All three use `03 06 1A 1D` |
| Set feature | `0403` | ID then `00` or `01`. Game `06`, wind `1A`, bass `1D` |
| Find | `0400` | `01` start request or `00` stop request |
| Get notification capabilities | `0200` | Empty |
| Register an advertised notification | `0201` | One event ID, e.g. `01` or `03` |

Add a test for each operation. For example, ANC with transfer ID 0 must be `AA 0A 00 00 04 04 00 03 00 01 01 08`. Wind on with transfer ID 9 must be `AA 09 00 00 03 04 09 02 00 1A 01`. For the other rows, assert the command and exact payload before testing the full frame wrapper.

### 2. Decode replies in small functions

Use `null` for an invalid payload and handle it before updating anything. A solicited reply’s first byte is status and must be zero. Payloads below are displayed in hex.

| Command | Payload shape and example | Expected result |
| --- | --- | --- |
| `8106` | Status, count, then role/value pairs. Use `decodeBattery` from Task 01. | Independent readings for left 1, right 2, case 3 |
| `810C` | Status, action, type, value. `00 01 01 02` | Transparency. Require action/type `01 01` and a known value. |
| `810D` | Status, count, then ID/value pairs. `00 03 06 01 1A 00 1D 01` | Game on, wind off, bass on. Nonzero is on. Ignore IDs outside this profile. |
| `8200` | Status, count, then IDs. `00 02 01 03` | The device advertises battery and noise notifications. Only register those IDs. |
| `0204`, event `01` | Event ID followed by count and battery pairs. `01 01 01 52` | Left 82%. Strip event ID and call `decodeBattery(body, notification: true)`. |
| `0204`, event `03` | Event ID followed by action/type/value or type/value. `03 01 01 08` or `03 01 08` | ANC. For the two-byte body, prepend action `01`. |

Check lengths before indexing. For pair counts, require at least `2 + count * 2` bytes including the status. For capability counts, require `2 + count`. Unknown commands and events can be logged and ignored. A Find write has no decoded confirmation.

### 3. Exercise cases that break streaming code

In `test/headset/codec_test.dart` add one test for each case.

- Feed two complete frames in one chunk and expect two packets in order.
- Prefix a valid frame with `00 FF` and expect the valid frame.
- Try a payload of 121 zeroes. The outer length is 128 and its varint is `80 01`. Split the read between the length bytes and verify one complete frame after the second chunk.
- Add an invalid length header `AA FF FF FF` before a valid frame and expect recovery. Call `reset()` after feeding half a frame and then push a fresh complete frame.
- Set the outer control byte of a valid frame to `01` and expect zero packets. Log unsupported fragmentation when wiring diagnostics. Fragment reassembly needs its own evidence and tests.

```sh
dart format lib/headset test/headset
flutter test test/headset
flutter analyze
```

### How a senior Flutter developer approaches Task 03

Keep device values in one tested profile instead of adding hexadecimal literals to UI callbacks. Put length checks at the boundary so downstream code receives valid reports. Change one command at a time and use the simplest parser that supports the demonstrated frame format. Leave room for new features through the profile and tests when evidence arrives.

**Done when** write bytes are fixed by tests, all supported reply shapes decode, and malformed input cannot update a setting.
