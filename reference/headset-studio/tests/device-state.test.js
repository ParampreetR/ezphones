import test from 'node:test';
import assert from 'node:assert/strict';
import { realmeBudsAir5 as device } from '../src/devices/realme-buds-air-5.js';

test('battery reply decodes left, right, case, and charging bit', () => {
  const payload = new Uint8Array([0, 3, 1, 82, 2, 0x80 | 76, 3, 91]);
  assert.deepEqual(device.decode.battery(payload), [
    { role: 1, level: 82, charging: false },
    { role: 2, level: 76, charging: true },
    { role: 3, level: 91, charging: false },
  ]);
  assert.deepEqual(device.decode.battery(payload.slice(1), 0), device.decode.battery(payload));
  assert.equal(device.decode.battery(new Uint8Array([0, 2, 1, 80])), null);
});

test('noise mode reply maps wire values to actual modes', () => {
  assert.deepEqual([...device.encode.noiseStatus()], [1, 1]);
  assert.equal(device.decode.noise(new Uint8Array([0, 1, 1, 1])), 'off');
  assert.equal(device.decode.noise(new Uint8Array([0, 1, 1, 2])), 'transparency');
  assert.equal(device.decode.noise(new Uint8Array([0, 1, 1, 8])), 'anc');
  assert.equal(device.decode.noise(new Uint8Array([0, 1, 1, 99])), null);
  assert.equal(device.decode.noise(new Uint8Array([0, 1, 1])), null);
});

test('feature status reply decodes reported settings', () => {
  assert.deepEqual(device.decode.features(new Uint8Array([0, 3, 6, 1, 26, 0, 29, 1])), [
    { id: 6, enabled: true }, { id: 26, enabled: false }, { id: 29, enabled: true },
  ]);
  assert.deepEqual([...device.encode.featureStatus([6, 26, 29])], [3, 6, 26, 29]);
  assert.equal(device.decode.features(new Uint8Array([0, 3, 6, 1])), null);
});
