import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'headset/data/android_battery_probe_transport.dart';
import 'headset/data/battery_probe.dart';
import 'headset/data/web_battery_probe_transport_stub.dart'
    if (dart.library.js_interop) 'headset/data/web_battery_probe_transport.dart';
import 'headset/protocol/air5.dart';

void main() {
  final transport = kIsWeb
      ? createWebBatteryProbeTransport()
      : defaultTargetPlatform == TargetPlatform.android
      ? const AndroidBatteryProbeTransport()
      : null;
  runApp(MaterialApp(home: BatteryProbePage(transport: transport)));
}

class BatteryProbePage extends StatefulWidget {
  const BatteryProbePage({super.key, required this.transport});

  final BatteryProbeTransport? transport;

  @override
  State<BatteryProbePage> createState() => _BatteryProbePageState();
}

class _BatteryProbePageState extends State<BatteryProbePage> {
  bool _busy = false;
  String? _status;

  Future<void> _read() async {
    final transport = widget.transport;
    if (_busy || transport == null) return;
    setState(() {
      _busy = true;
      _status = 'Reading battery…';
    });
    String status;
    try {
      final readings = await readBatteryOnce(transport);
      status = [
        _formatReading('Left', readings[1]),
        _formatReading('Right', readings[2]),
        _formatReading('Case', readings[3]),
      ].join('\n');
    } on BatteryProbeException catch (error) {
      status = error.message;
    } on TimeoutException {
      status = 'No valid battery response in 12 seconds.';
    } on StateError catch (error) {
      status = error.message;
    }
    // The page may have closed while the read was in flight.
    if (!mounted) return;
    setState(() {
      _status = status;
      _busy = false;
    });
  }

  String _formatReading(String label, BatteryReading? reading) {
    if (reading == null) return '$label: Unavailable';
    final charging = reading.charging ? ' (charging)' : '';
    return '$label: ${reading.percent}%$charging';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Air 5 battery probe')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            onPressed: widget.transport == null || _busy ? null : _read,
            child: const Text('Read battery'),
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            _status ??
                (widget.transport == null
                    ? kIsWeb
                          ? 'Use desktop Chrome on localhost or HTTPS for live battery reads.'
                          : 'Live battery reads aren’t available on this platform yet.'
                    : 'Pair your earbuds in your device settings first.'),
          ),
        ),
      ],
    ),
  );
}
