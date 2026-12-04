# ezphones

A Flutter project for controlling the realme Buds Air 5. The dashboard uses Android Bluetooth Classic RFCOMM or desktop Chrome Web Serial. Physical-device verification is tracked in the roadmap.

To connect in Chrome, pair the earbuds in your computer’s Bluetooth settings, run `flutter run -d chrome`, then choose the Air 5 in the serial port picker. For a simulated headset, add `--dart-define=EZPHONES_DEMO=true`.

| I want to… | Open |
| --- | --- |
| Run Flutter for the first time | [Beginner setup](roadmap/00-setup.md) |
| Build the app one task at a time | [Roadmap and progress checklist](roadmap/README.md) |
| Learn Flutter basics alongside the production stack | [Project stack and architecture](roadmap/project-stack.md) |
| Understand Cubit, widgets, and device communication in this app | [App concepts guide](APP_CONCEPTS.md) |
| Preview or edit the mobile screens locally | [Design workspace](design/README.md) |
| Check commands and source evidence | [Protocol reference](reference/README.md) |
| Continue this work with an AI agent | [Agent handoff](agent-context/README.md) |

Start with **Task 00**. The first hardware milestone is a real battery reply from the earbuds.
