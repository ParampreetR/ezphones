import { realmeBudsAir5 } from './realme-buds-air-5.js';

// Register each supported model here. Every profile owns its protocol values and controls.
export const devices = Object.freeze([realmeBudsAir5]);

export function getDevice(id) {
  return devices.find((device) => device.id === id) ?? null;
}
