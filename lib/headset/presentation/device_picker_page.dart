import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../data/headset_transport.dart';
import 'headset_cubit.dart';

class DevicePickerPage extends StatefulWidget {
  const DevicePickerPage({super.key, this.isDemo = true});

  final bool isDemo;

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

  Future<void> _openSettings(String method) async {
    try {
      await const MethodChannel('ezphones/headset').invokeMethod<void>(method);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Android Settings.')),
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
          final failure = error is HeadsetTransportException ? error : null;
          final issue = failure?.issue;
          final devices = snapshot.data ?? const <PairedDevice>[];
          final message =
              failure?.message ??
              switch (issue) {
                DeviceIssue.permissionDenied => 'Bluetooth permission denied.',
                DeviceIssue.bluetoothOff => 'Bluetooth is off.',
                DeviceIssue.connectionFailed =>
                  'Could not load Bluetooth devices.',
                null =>
                  error == null
                      ? 'No paired devices found.'
                      : 'Could not load Bluetooth devices.',
              };
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (devices.isNotEmpty && !widget.isDemo)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    kIsWeb
                        ? 'Pair your earbuds in your device settings, then select them in Chrome’s serial chooser.'
                        : 'Choose your paired realme Buds Air 5.',
                  ),
                ),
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
                    onPressed: () => _openSettings(
                      issue == DeviceIssue.permissionDenied
                          ? 'openAppSettings'
                          : 'openBluetoothSettings',
                    ),
                    child: Text(
                      issue == DeviceIssue.permissionDenied
                          ? 'App settings'
                          : 'Bluetooth settings',
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
