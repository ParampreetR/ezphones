# Build ezphones one task at a time

Start at the first unchecked task. Each lesson includes the files to edit, the steps to try, and what success looks like. The exercises explain the Flutter concepts inline. [What to learn and what the project uses](project-stack.md) separates beginner fundamentals from the production packages and architecture. Check off a task after meeting its “Done when” criteria.

| Status | Task | Result |
| --- | --- | --- |
| ☑ | [00 · Run the starter app](00-setup.md) | See the scaffold run on one device and learn the edit/run loop |
| ☑ | [01 · Make a battery-request codec](01-protocol.md#task-01--battery-request-and-reply) | Dart reproduces the reference bytes and parses a battery reply |
| ☐ | [02 · Prove Android Bluetooth](02-android.md) | A physical phone receives a valid battery reply from the Air 5 |
| ☑ | [03 · Complete the protocol](01-protocol.md#task-03--complete-the-codec) | Dart implements known reads, writes and notifications |
| ☑ | [04 · Build the session controller](03-session-and-ui.md#task-04--session-controller) | A fake transport exercises connect, sync, pending state and recovery |
| ☑ | [05 · Build the Flutter screens](03-session-and-ui.md#task-05--flutter-screens) | The UI follows the design and works with a fake device |
| ☐ | [06 · Verify real controls and package a debug build](04-device-verification.md) | A recorded physical-device test covers the advertised controls |

A **codec** converts data to and from bytes. A **transport** moves the bytes between the app and the earbuds. A **session** manages one connection and turns messages into screen state. A **fake transport** gives the app scripted replies so you can work on the UI without Bluetooth.

If hardware is unavailable after Task 01, continue Tasks 03–05 with the fake transport and leave Tasks 02 and 06 open. Pick up Task 02 before connecting the real transport to the full UI.


## Milestones a senior developer would look for

1. **Reproducible baseline** (Task 00). The scaffold runs and the toolchain versions are recorded.
2. **Transport proof** (Tasks 01–02). Fixed fixtures prove the codec and a physical battery read proves RFCOMM.
3. **Device behavior under test** (Tasks 03–04). The fake exercises timeouts, disconnects and confirmed-versus-pending settings.
4. **Usable UI** (Task 05). Every screen works with the same Cubit, including when readings are missing.
5. **Verified build** (Task 06). The installed APK and the physical-device checklist each have recorded results.

You can complete the lessons without looking up API instructions elsewhere. First-time SDK or package downloads and physical Android hardware are needed where the task calls for them.
