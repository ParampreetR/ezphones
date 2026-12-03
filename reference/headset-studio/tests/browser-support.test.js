import test from 'node:test';
import assert from 'node:assert/strict';
import { supportsBluetoothSpp } from '../src/browser-support.js';

const serial = { requestPort() {} };
const chrome = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/117.0.0.0 Safari/537.36';

test('Bluetooth SPP browser gate permits desktop Chrome with Web Serial', () => {
  assert.equal(supportsBluetoothSpp({ userAgent: chrome, mobile: false, serial, secureContext: true }), true);
});

test('Bluetooth SPP browser gate rejects mobile, older Chrome, and Firefox', () => {
  assert.equal(supportsBluetoothSpp({ userAgent: chrome.replace('Linux x86_64', 'Android 14'), serial, secureContext: true }), false);
  assert.equal(supportsBluetoothSpp({ userAgent: chrome.replace('117.0.0.0', '116.0.0.0'), serial, secureContext: true }), false);
  assert.equal(supportsBluetoothSpp({ userAgent: 'Mozilla/5.0 Firefox/158.0', serial, secureContext: true }), false);
  assert.equal(supportsBluetoothSpp({ userAgent: chrome, mobile: false, serial, secureContext: false }), false);
});
