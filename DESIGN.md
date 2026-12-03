# ezphones mobile design

The dashboard is a quiet Android utility. The device name, connection and battery readings form one prominent block. Listening modes and feature controls stay visible immediately below it. Setup and diagnostics have their own screens, reached from visible actions and dismissed by Android Back. The editable reference is [the local screen board](design/ezphones-android.svg).

## Theme

Use Material 3 with a system sans-serif (Roboto on Android). The dark pine connection panel anchors the page. Muted mint marks a reported selection or active connection. Apply the palette through the Flutter color scheme and shared component styles.

| Role | Light | Dark |
| --- | --- | --- |
| Surface | `#F4F6F2` | `#111B18` |
| Surface container | `#FFFFFF` | `#1A2924` |
| On surface | `#172820` | `#E7F1EB` |
| Secondary text | `#495F53` | `#ADC4B7` |
| Outline | `#AFBFB5` | `#60796B` |
| Primary | `#174C37` | `#A9E9C0` |
| On primary | `#FFFFFF` | `#102D21` |
| Selected container | `#D6EFDE` | `#254434` |
| Device panel | `#142D24` | `#20392E` |
| Device text | `#F2FFF7` | `#F2FFF7` |
| Device secondary | `#B5CFC0` | `#B5CFC0` |
| Error text | `#962D2A` | `#FFB4AB` |

Board frames use 390 × 844 logical units. Start with 20 dp side padding, 24 dp between major sections, 12 dp inside groups, and 24 dp corner radius for the device panel. Type roles use approximately 28 sp for the device name, 20 sp for section headings, 16 sp for primary labels, and 14 sp for supporting text. Battery numerals use tabular figures. Use Material touch targets of at least 48 dp. Reserve the system bar insets and support system text scaling. At narrow widths or enlarged text, let mode controls wrap or become stacked radio rows if the labels cannot fit. Use one centered content column on larger displays.

## States and behavior

| Screen or state | UI behavior |
| --- | --- |
| Disconnected | Show Connect immediately. Show an em dash and an accessible “unavailable” label for each missing battery. Disable settings until connected and supported. |
| Choose a device | List bonded devices by name. Provide Bluetooth settings to pair. Treat an empty list, disabled Bluetooth and denied permission as distinct states with appropriate recovery actions. |
| Connecting and reading | Show “Connecting…” during socket setup and “Reading settings…” after it opens. Keep unavailable values distinct from off. Offer Cancel while connecting. |
| Ready | Present left, right and case as separate metrics. Show charging in text and with the indicator only when reported. Use checkmark and selected semantics for the confirmed listening mode. |
| Applying a change | Keep the confirmed value and add nearby pending text such as “Applying Transparency…”. Disable repeat taps on the affected control while pending. On timeout show “Couldn’t confirm the change” with Retry or Refresh. Use a neutral indicator for unknown switch states. |
| Link lost | Explain that the link was lost, clear readings and expose Reconnect. Ignore old-session results. |
| Find | Open a confirmation from the dashboard. Explain that the earbuds may play a sound and should be out of the ears. Keep Stop sound accessible after sending Start. Use “Start request sent” or “Stop request sent” until independent evidence confirms the result. When disconnected, make the state unknown and let the user reconnect to send Stop. |
| Diagnostics | Show recent connection and command events, timestamps, and a raw-frame preference. Allow clearing entries. Render raw bytes separately in monospace and keep hardware addresses out of visible diagnostics. |

Use visible text alongside status indicators. Announce meaningful changes with screen-reader semantics, honor reduced motion and keep app and system Back behavior consistent. The board shows sample data and representative screens. The table governs additional error states and behavior.

[Material Design 3](https://m3.material.io/) · [Flutter accessibility](https://docs.flutter.dev/ui/accessibility)
