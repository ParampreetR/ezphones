import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../data/headset_transport.dart';
import 'headset_cubit.dart';

class DevicePickerPage extends StatefulWidget {
  const DevicePickerPage({super.key});

  @override
  State<DevicePickerPage> createState() => _DevicePickerPageState();
}

class _DevicePickerPageState extends State<DevicePickerPage> {
  late Future<List<PairedDevice>> _devices;

  @override
  void initState() {
    super.initState();
    _devices = context.read<HeadsetCubit>().listPaired();
  }

  void _refresh() {
    setState(() => _devices = context.read<HeadsetCubit>().listPaired());
  }

  Future<void> _openBluetoothSettings() async {
    try {
      await const MethodChannel('ezphones/probe')
          .invokeMethod<void>('openBluetoothSettings');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Open Bluetooth in Android Settings.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Choose a device')),
    body: SafeArea(
      child: FutureBuilder<List<PairedDevice>>(
        future: _devices,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final error = snapshot.error;
          final issue = error is HeadsetTransportException ? error.issue : null;
          final devices = snapshot.data ?? const <PairedDevice>[];
          final message = switch (issue) {
            DeviceIssue.permissionDenied => 'Bluetooth permission denied.',
            DeviceIssue.bluetoothOff => 'Bluetooth is off.',
            DeviceIssue.connectionFailed => 'Could not load Bluetooth devices.',
            null =>
              error == null
                  ? 'No paired devices found.'
                  : 'Could not load Bluetooth devices.',
          };
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (devices.isEmpty) ...[
                Text(message),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: _refresh,
                    child: const Text('Retry'),
                  ),
                ),
              ],
              for (final device in devices)
                ListTile(
                  leading: const Icon(Icons.headphones),
                  title: Text(device.name),
                  onTap: () {
                    unawaited(context.read<HeadsetCubit>().connect(device));
                    Navigator.pop(context);
                  },
                ),
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: _openBluetoothSettings,
                    child: const Text('Bluetooth settings'),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
