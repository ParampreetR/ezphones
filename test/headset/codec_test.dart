import 'dart:typed_data';

import 'package:ezphones/headset/protocol/air5.dart';
import 'package:ezphones/headset/protocol/codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('battery request matches the known wire bytes', () {
    expect(encodeFrame(0x0106, 0, []), [0xaa, 7, 0, 0, 6, 1, 0, 0, 0]);
  });

  test('battery reply can arrive in two chunks', () {
    final reply = Uint8List.fromList([
      0xaa,
      0x0f,
      0,
      0,
      6,
      0x81,
      0,
      8,
      0,
      0,
      3,
      1,
      82,
      2,
      0xcc,
      3,
      91,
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

  test('decodes two complete frames in order', () {
    final bytes = Uint8List.fromList([
      ...encodeFrame(0x0106, 3, []),
      ...encodeFrame(0x010c, 4, [1, 1]),
    ]);
    final packets = FrameDecoder().push(bytes);
    expect(packets.map((packet) => packet.command), [0x0106, 0x010c]);
    expect(packets.map((packet) => packet.transfer), [3, 4]);
    expect(packets.last.payload, [1, 1]);
  });

  test('skips noise before the start of a frame', () {
    final bytes = Uint8List.fromList([0, 0xff, ...encodeFrame(0x0106, 0, [])]);
    expect(FrameDecoder().push(bytes).single.command, 0x0106);
  });

  test('accepts a frame split between two length bytes', () {
    final payload = Uint8List(121);
    final frame = encodeFrame(0x1234, 5, payload);
    expect(frame.sublist(0, 3), [0xaa, 0x80, 1]);
    final decoder = FrameDecoder();
    expect(decoder.push(frame.sublist(0, 2)), isEmpty);
    final packet = decoder.push(frame.sublist(2)).single;
    expect(packet.command, 0x1234);
    expect(packet.payload, payload);
  });

  test('recovers after a malformed length header', () {
    final bytes = Uint8List.fromList([
      0xaa,
      0xff,
      0xff,
      0xff,
      ...encodeFrame(0x0106, 0, []),
    ]);
    expect(FrameDecoder().push(bytes).single.command, 0x0106);
  });

  test('reset drops unfinished bytes before the next connection', () {
    final decoder = FrameDecoder();
    final unfinished = encodeFrame(0x1234, 0, Uint8List(50));
    expect(decoder.push(unfinished.sublist(0, 8)), isEmpty);
    decoder.reset();
    expect(decoder.push(encodeFrame(0x0106, 0, [])).single.command, 0x0106);
  });

  test('ignores fragmented wrappers and continues with the next frame', () {
    final fragmented = encodeFrame(0x0106, 1, [])..[2] = 1;
    final decoder = FrameDecoder();
    expect(decoder.push(fragmented), isEmpty);
    expect(decoder.push(encodeFrame(0x0106, 2, [])).single.transfer, 2);
  });
}
