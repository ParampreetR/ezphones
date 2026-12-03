const command = Object.freeze({
  battery: 0x0106, batteryReply: 0x8106,
  noiseStatus: 0x010c, noiseStatusReply: 0x810c,
  featureStatus: 0x010d, featureStatusReply: 0x810d,
  notificationCapabilities: 0x0200, notificationCapabilitiesReply: 0x8200,
  registerNotification: 0x0201, notification: 0x0204,
  find: 0x0400, feature: 0x0403, noise: 0x0404,
});
const featureIds = Object.freeze({ game: 6, wind: 26, bass: 29 });
const noiseValues = Object.freeze({ anc: 8, off: 1, transparency: 2 });

export const realmeBudsAir5 = Object.freeze({
  id: 'realme-buds-air-5',
  brand: 'realme',
  model: 'Buds Air 5',
  name: 'realme Buds Air 5',
  modelId: '062012',
  description: 'True wireless earbuds',
  transport: Object.freeze({
    kind: 'bluetooth-spp',
    serviceUuid: '00001101-0000-1000-8000-00805f9b34fb',
    baudRate: 9600,
    frame: 'oppo-v1',
  }),
  controls: Object.freeze({
    noise: true,
    find: true,
    battery: true,
    features: Object.freeze([
      { id: featureIds.game, key: 'game', name: 'Game mode', description: 'Low latency listening' },
      { id: featureIds.wind, key: 'wind', name: 'Wind noise control', description: 'Soften the breeze' },
      { id: featureIds.bass, key: 'bass', name: 'Dynamic bass', description: 'Give the low end more life' },
    ]),
  }),
  commands: command,
  encode: Object.freeze({
    noiseStatus() { return new Uint8Array([1, 1]); },
    noise(mode) {
      const value = noiseValues[mode];
      if (value === undefined) throw new Error('Unsupported noise mode');
      return new Uint8Array([1, 1, value]);
    },
    feature(id, enabled) {
      if (!Object.values(featureIds).includes(id)) throw new Error('Unsupported feature');
      return new Uint8Array([id, enabled ? 1 : 0]);
    },
    find(enabled) { return new Uint8Array([enabled ? 1 : 0]); },
    featureStatus(ids) { return new Uint8Array([ids.length, ...ids]); },
  }),
  decode: Object.freeze({
    battery(payload, offset = 1) {
      if (payload.length <= offset) return null;
      const count = payload[offset];
      if (!count || payload.length < offset + 1 + count * 2) return null;
      const items = [];
      for (let i = 0; i < count; i++) {
        const role = payload[offset + 1 + i * 2];
        const status = payload[offset + 2 + i * 2];
        const level = status & 0x7f;
        if (level > 100 || role < 1 || role > 3) return null;
        items.push({ role, level, charging: Boolean(status & 0x80) });
      }
      return items;
    },
    noise(payload, offset = 1) {
      if (payload.length < offset + 3) return null;
      const action = payload[offset];
      const type = payload[offset + 1];
      const value = payload[offset + 2];
      if (action !== 1 || type !== 1) return null;
      return ({ 8: 'anc', 1: 'off', 2: 'transparency' })[value] ?? null;
    },
    features(payload) {
      if (payload.length < 2 || payload[0] !== 0) return null;
      const count = payload[1];
      if (payload.length < 2 + count * 2) return null;
      const items = [];
      for (let i = 0; i < count; i++) items.push({ id: payload[2 + i * 2], enabled: payload[3 + i * 2] !== 0 });
      return items;
    },
  }),
});
