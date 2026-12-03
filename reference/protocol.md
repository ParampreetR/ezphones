# realme Buds Air 5 wire contract

Model ID `062012`. Transport is Bluetooth Classic RFCOMM/SPP using UUID `00001101-0000-1000-8000-00805f9b34fb`. The web project pairs through the OS and uses Web Serial. Use Android's secure RFCOMM socket in the mobile port. Web Serial options such as its 9600 baud setting are browser-specific.

## Framing

| Layer | Layout |
| --- | --- |
| Inner packet | Command ID `u16le`, transfer ID `u8`, payload length `u16le`, payload bytes |
| Single outer frame | `AA`, length varint, control `00`, sequence `00`, inner packet |
| Outer length | Counts control, sequence and inner packet. Each varint byte carries seven low-order bits and uses the high bit for continuation. |

The browser starts transfer IDs at 0 and increments modulo 256. It serializes writes with a minimum 50 ms gap. RFCOMM is a byte stream. Buffer partial frames, handle consecutive frames in one read, and validate lengths and payloads before decoding. Reset the decoder when a session ends. The reference bounds its stream parser and ignores frames where the low two control bits indicate fragmentation. Keep fragmented messages observable in diagnostics. Implement reassembly only after acquiring evidence and fixtures.

## Air 5 commands

Hex bytes are shown for payloads. `01` is on and `00` is off for Boolean writes.

| Action | Command | Request payload | Device result |
| --- | --- | --- | --- |
| Read battery | `0x0106` | Empty | `0x8106` with zero status, count, then role/value pairs |
| Read listening mode | `0x010C` | `01 01` | `0x810C` with status, action, type and mode |
| Set listening mode | `0x0404` | `01 01 <mode>` | Confirm through a fresh status reply or current-session notification |
| Read features | `0x010D` | Count followed by IDs, e.g. `03 06 1A 1D` | `0x810D` with status, count, then ID/value pairs |
| Set one feature | `0x0403` | `<id> <on/off>` | Follow with a read for that ID |
| Find | `0x0400` | `<on/off>` | Reference sends start/stop and has no reply decoder for Find |
| Read notification capabilities | `0x0200` | Empty | `0x8200` with status, count, then event IDs |
| Register one advertised event | `0x0201` | `<event ID>` | Later notifications use `0x0204` |

- **Battery** uses roles `01` left, `02` right and `03` case. The low seven bits of each value are the percentage and the high bit is the charging flag. The reference rejects invalid roles, values above 100, missing records and zero-count reports. A valid report can omit a role.
- **Listening mode** uses action/type `01 01`. Values are `08` ANC, `02` Transparency and `01` Off.
- **Features** are game mode `06`, wind noise control `1A` and dynamic bass `1D`. A zero feature value is off. The reference reads a nonzero feature value as on. Ignore feature IDs outside this profile.
- **Notifications** begin with the event ID. Event `01` is battery with count and pairs, without the reply status byte. Event `03` is noise. Headset Studio accepts either action/type/value or a two-byte type/value body with implied action `01`.

## Session rules

After connect, request battery, noise mode, feature states and notification capabilities in that order. The browser adds 60 ms between these initial requests. Register events `01` and `03` only when advertised. A solicited data response requires successful status and a valid payload. The browser schedules noise/feature reads around 180 ms after writes and uses five seconds for its battery and noise read timeouts. Keep these timings as initial defaults until testing shows a need to change them. The app should track follow-up reads independently rather than sharing one timer for all settings.

On a write, keep confirmed values separate from pending intent. Start/stop Find remains a request state. Never infer that Find stopped when the socket closed. End the session on disconnect, clear transient values and discard late events. Refresh from the device after reconnect. Confirm response/transfer-ID matching against hardware before requiring it for every reply, and accept advertised device notifications independently of request IDs.

## Fixture bytes

These are deterministic reference examples, generated from the copied JS implementation. They are synthetic and carry no hardware-verification claim.

```text
Battery request, transfer 0:  AA 07 00 00 06 01 00 00 00
Battery reply, transfer 0:    AA 0F 00 00 06 81 00 08 00 00 03 01 52 02 CC 03 5B
ANC write, transfer 0:        AA 0A 00 00 04 04 00 03 00 01 01 08
Wind on, transfer 9:          AA 09 00 00 03 04 09 02 00 1A 01
```

The battery example means left 82%, right 76% and charging, and case 91%.

[Profile source](headset-studio/src/devices/realme-buds-air-5.js) · [Framing source](headset-studio/src/protocol.js) · [Session wiring](headset-studio/src/main.js) · [APK notes](analysis/realme-buds-air-5.md)
