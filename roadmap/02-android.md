# Task 02 · Prove Android Bluetooth

**You will see** three battery values (or “Unavailable” for an omitted part) on a physical Android phone. **You need** the battery codec from Task 01, the phone setup from Task 00, and realme Buds Air 5. The app will open one temporary connection, send a read-only request, and close the socket.

## 1. Prepare the phone

1. In **Settings → Bluetooth**, pair the Air 5. Leave the case open and the buds awake. If another controller app is actively connected to the buds, close it before testing.
2. Run `flutter devices` and confirm the physical phone is listed. The Bluetooth socket milestone requires the physical phone.

## 2. Declare the permissions

In `android/app/src/main/AndroidManifest.xml`, insert these two lines immediately inside `<manifest>`, above `<application>`.

```xml
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
```

This exercise uses devices already paired in Android. Android 12+ shows a **Nearby devices** permission prompt on the first attempt. The spike avoids discovery and location permissions. Android's recommended discovery-cancellation call also needs `BLUETOOTH_SCAN` on Android 12+, so leave that call out of this paired-only exercise.

## 3. Add a temporary Android bridge

Replace `android/app/src/main/kotlin/com/example/ezphones/MainActivity.kt` with the example below. Keep the package name if your scaffold uses a different one. A **MethodChannel** lets Dart call Kotlin by name. Bluetooth Classic RFCOMM is a byte stream, so a single read may return only part of a frame.

```kotlin
package com.example.ezphones

import android.Manifest
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private var socket: BluetoothSocket? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ezphones/probe")

        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "open" -> {
                        if (Build.VERSION.SDK_INT >= 31 &&
                            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), 1)
                            result.error("permission", "Allow Nearby devices and tap Read battery again.", null)
                            return@setMethodCallHandler
                        }

                        check(socket == null) { "A probe is already open." }
                        val adapter = getSystemService(BluetoothManager::class.java)?.adapter
                            ?: error("This phone has no Bluetooth adapter.")
                        check(adapter.isEnabled) { "Turn Bluetooth on in Android Settings." }
                        val matches = adapter.bondedDevices.filter {
                            it.name.equals("realme Buds Air 5", ignoreCase = true)
                        }
                        check(matches.size == 1) {
                            "Pair one device named realme Buds Air 5 in Android Settings."
                        }
                        val uuid = UUID.fromString("00001101-0000-1000-8000-00805f9b34fb")
                        val next = matches.single().createRfcommSocketToServiceRecord(uuid)
                        socket = next
                        runIo(result) { next.connect(); null }
                    }
                    "write" -> {
                        val current = checkNotNull(socket) { "Open the probe first." }
                        val bytes = call.arguments as ByteArray
                        runIo(result) { current.outputStream.write(bytes); null }
                    }
                    "read" -> {
                        val current = checkNotNull(socket) { "Open the probe first." }
                        runIo(result) {
                            val buffer = ByteArray(1024)
                            val count = current.inputStream.read(buffer)
                            check(count > 0) { "The earbuds closed the connection." }
                            buffer.copyOf(count)
                        }
                    }
                    "close" -> {
                        closeSocket()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("probe", error.message ?: "Bluetooth probe failed.", null)
            }
        }
    }

    private fun runIo(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("io", error.message ?: "Bluetooth I/O failed.", null)
                }
            }
        }
    }

    private fun closeSocket() {
        val old = socket
        socket = null
        runCatching { old?.close() }
    }

    override fun onDestroy() {
        closeSocket()
        io.shutdownNow()
        super.onDestroy()
    }
}
```

The exact name match keeps this experiment small. If Android shows a custom name for your earbuds, use that exact name in the filter for the spike. The app will use a picker later. `connect()`, reads and writes run on a background thread. `close` can run while a read is blocked, so Dart can cancel after a timeout.

## 4. Add a Dart button for the probe

Replace `lib/main.dart` with this temporary screen. `async` allows a function to pause at `await` while the UI remains responsive. `timeout` limits the wait and `finally` still closes the socket.

```dart
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'headset/protocol/codec.dart';

void main() => runApp(const MaterialApp(home: BatteryProbePage()));

const _probe = MethodChannel('ezphones/probe');

Future<Map<int, BatteryReading>> readBatteryOnce() async {
  final decoder = FrameDecoder();
  var expired = false;

  void checkDeadline() {
    if (expired) throw TimeoutException('Battery probe expired.');
  }

  Future<Map<int, BatteryReading>> exchange() async {
    await _probe.invokeMethod<void>('open');
    checkDeadline();
    await _probe.invokeMethod<void>('write', encodeFrame(0x0106, 0, []));
    while (true) {
      checkDeadline();
      final chunk = await _probe.invokeMethod<Uint8List>('read');
      checkDeadline();
      if (chunk == null || chunk.isEmpty) {
        throw StateError('The earbuds returned no bytes.');
      }
      for (final packet in decoder.push(chunk)) {
        if (packet.command != 0x8106) continue;
        final readings = decodeBattery(packet.payload);
        if (readings != null) return readings;
      }
    }
  }

  try {
    return await exchange().timeout(const Duration(seconds: 12), onTimeout: () {
      expired = true;
      throw TimeoutException('Battery probe expired.');
    });
  } finally {
    await _probe.invokeMethod<void>('close');
  }
}

class BatteryProbePage extends StatefulWidget {
  const BatteryProbePage({super.key});

  @override
  State<BatteryProbePage> createState() => _BatteryProbePageState();
}

class _BatteryProbePageState extends State<BatteryProbePage> {
  bool _busy = false;
  String _status = 'Pair your earbuds in Android Settings first.';

  Future<void> _read() async {
    setState(() {
      _busy = true;
      _status = 'Reading battery…';
    });
    String status;
    try {
      final readings = await readBatteryOnce();
      const roles = {1: 'Left', 2: 'Right', 3: 'Case'};
      status = roles.entries.map((role) {
        final reading = readings[role.key];
        if (reading == null) return '${role.value}: Unavailable';
        return '${role.value}: ${reading.percent}%'
            '${reading.charging ? ' (charging)' : ''}';
      }).join('\n');
    } on PlatformException catch (error) {
      status = error.message ?? 'Android could not read the battery.';
    } on MissingPluginException {
    status = 'Run this probe on Android and restart after native edits.';
  } on TimeoutException {
      status = 'No valid battery response in 12 seconds.';
    } on StateError catch (error) {
      status = error.message;
    }
    if (!mounted) return;
    setState(() {
      _status = status;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Air 5 battery probe')),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FilledButton(
            onPressed: _busy ? null : _read,
            child: const Text('Read battery'),
          ),
          const SizedBox(height: 16),
          Text(_status),
        ],
      ),
    ),
  );
}
```

```sh
dart format lib
flutter analyze
flutter run -d PHONE_ID
```

Tap **Read battery**. Grant Nearby devices if prompted and tap again. Tap a second time after the first result to check that reopening works. Actual percentages may differ from the sample values in Task 01. Record Android version, earbuds firmware if shown, and whether both attempts decoded a response.

| What you see | Try this |
| --- | --- |
| “Allow Nearby devices” repeats | Open **Settings → Apps → ezphones → Permissions → Nearby devices** and allow access. |
| “Pair one device named…” | Check your actual paired name, wake the earbuds, and check for duplicate paired entries. |
| Missing native implementation | Use the Android phone. Stop the run and launch again after Kotlin edits. |
| Connection or read timeout | Keep the earbuds nearby and awake. Close other controller apps and try again. Record the error if it repeats. |

### How a senior Flutter developer approaches this

Prove the riskiest dependency with a read-only spike. A dashboard with switches can hide whether a failure came from permission, socket setup, framing, or parsing. The small probe makes each of those observable. Keep bytes and wire rules in Dart, let Kotlin own socket mechanics, and close the socket on every exit. Keep this temporary screen separate from the eventual session so the production UI starts with one well-defined connection owner.

### Running the probe after the dashboard lands

The dashboard uses a simulated headset. To test the real Android probe, run
`flutter run -d PHONE_ID -t lib/battery_probe_main.dart`. The same entry point
can run in desktop Chrome with `flutter run -d chrome -t lib/battery_probe_main.dart`.

### Probe channel

The temporary `ezphones/probe` MethodChannel exposes `open`, `write`, `read`, and `close`. It also handles `openBluetoothSettings` for the device picker. Only `write` takes an argument (a Dart `Uint8List`, received as a Kotlin `ByteArray`). Only `read` returns bytes. The other methods return null on success. Platform errors carry a code and user-facing message with null details. `permission` covers Nearby devices access, `probe` covers connection preconditions, `invalid_bytes` covers a malformed write argument, and `open`, `connect`, `write`, and `read` identify native failure stages.

**Done when** a physical Android phone receives a valid battery reply twice on separate connections. If hardware is unavailable, leave this task open and continue Task 03.
