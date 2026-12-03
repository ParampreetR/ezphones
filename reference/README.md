# Local Air 5 reference

This folder makes the project independent of `~/Documents/rea-apk`.

- [Wire contract](protocol.md) is the starting point for the Dart port. It distinguishes preserved behavior, known limitations and choices for the mobile app.
- [Headset Studio snapshot](headset-studio/) preserves the original profile, codec, serial transport, browser support, UI/session wiring and tests as reference material. Copied code is unchanged. The original HTML, CSS, and Vite installation are outside the snapshot. The copied README describes the original full web app.
- [APK analysis notes](analysis/realme-buds-air-5.md) and [extracted model config](analysis/realme-buds-air-5-config.json) are copied verbatim. APK paths and REA evidence IDs in the analysis are provenance. The APK and original evidence store are external. The config documents a wider feature set than the first release.

Run the self-contained reference tests from the project root with Node.js. They need no npm install.

```sh
node --test reference/headset-studio/tests/*.test.js
```

Evidence order for implementation is the observed behavior of real Air 5 hardware, then the preserved APK analysis and Headset Studio fixtures. Inspect the copied source when a summary lacks detail. Save new hardware observations with phone/firmware details and redact Bluetooth addresses.
