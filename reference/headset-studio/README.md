# Headset Studio

A responsive frontend for managing supported headphones from one place. The first device profile is **realme Buds Air 5**, based on the APK analysis in [`../analysis/realme-buds-air-5.md`](../analysis/realme-buds-air-5.md).

## Run locally

```bash
npm install
npm run dev
```

The layout works on mobile and desktop. Live Buds Air 5 control currently requires **desktop Chrome 117+** over HTTPS or localhost, because this model uses Bluetooth Classic RFCOMM/SPP via Web Serial. Pair the earbuds in your computer's Bluetooth settings before clicking **Connect**. Mobile browsers can browse the interface and saved workspace settings, but cannot use this transport.

## Adding a model

1. Add a profile in `src/devices/` with its brand, model, transport, commands, payload encoders and supported controls.
2. Register it in `src/devices/index.js`.
3. Add a transport implementation if the model uses a protocol other than Bluetooth SPP with the OPPOv1 frame.

The device picker and settings read from the selected profile. Air 5 command values stay in its profile rather than in shared UI code.

## Current controls

- Noise cancelling, transparency, off, find mode, game mode, wind noise control, dynamic bass and live battery readings.
- On connect, the app requests battery, noise mode, and feature states. A sent command is not shown as selected until the earbuds report its state. Battery and noise notifications are registered when the device advertises them.
- The activity log shows sent and received commands; raw hexadecimal frames can be hidden in Settings.
- The decoders follow the APK's response parsers; real earbuds are still needed to verify firmware behavior. The raw response remains visible for troubleshooting.

## Verify

```bash
npm test
npm run build
```

Tests cover the Air 5 packet bytes, a split serial frame, and device profile registration. Physical earbuds were not available for a connection test.
