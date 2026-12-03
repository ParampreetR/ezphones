import { test } from 'node:test';
import assert from 'node:assert/strict';
import { FrameDecoder, makePacket, parsePacket, wrapPacket } from '../src/protocol.js';
import { devices, getDevice } from '../src/devices/index.js';

const air5 = getDevice('realme-buds-air-5');

test('ANC command matches the APK packet and single-frame layout', () => {
  const packet = makePacket(air5.commands.noise, 0, air5.encode.noise('anc'));
  assert.deepEqual([...packet], [0x04, 0x04, 0, 3, 0, 1, 1, 8]);
  assert.deepEqual([...wrapPacket(packet)], [0xaa, 10, 0, 0, 0x04, 0x04, 0, 3, 0, 1, 1, 8]);
});

test('feature switch uses command 0x0403 and feature id 26', () => {
  assert.deepEqual([...makePacket(air5.commands.feature, 9, air5.encode.feature(26, true))], [3, 4, 9, 2, 0, 26, 1]);
});

test('device registry keeps model-specific commands in the selected profile', () => {
  assert.equal(devices.length, 1);
  assert.equal(air5.modelId, '062012');
  assert.equal(air5.transport.kind, 'bluetooth-spp');
  assert.equal(getDevice('unknown-model'), null);
});

test('decoder handles a frame split across serial reads', () => {
  const frames = [];
  const decoder = new FrameDecoder((frame, header) => frames.push(parsePacket(frame.slice(header + 2))));
  const frame = wrapPacket(makePacket(0x0106, 7));
  decoder.push(frame.slice(0, 3));
  assert.equal(frames.length, 0);
  decoder.push(frame.slice(3));
  assert.equal(frames.length, 1);
  assert.equal(frames[0].command, 0x0106);
  assert.equal(frames[0].transfer, 7);
});
