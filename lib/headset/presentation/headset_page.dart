import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../data/headset_snapshot.dart';
import '../protocol/air5.dart';
import 'device_picker_page.dart';
import 'diagnostics_page.dart';
import 'headset_cubit.dart';
import 'headset_state.dart';

class HeadsetPage extends StatelessWidget {
  const HeadsetPage({super.key, this.isDemo = true});

  final bool isDemo;

  @override
  Widget build(BuildContext context) {
    final compactToolbar =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 20;
    void openDiagnostics() => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const DiagnosticsPage()));
    return Scaffold(
      appBar: AppBar(
        title: const Text('ezphones'),
        actions: [
          if (compactToolbar)
            IconButton(
              tooltip: 'Diagnostics',
              onPressed: openDiagnostics,
              icon: const Icon(Icons.monitor_heart_outlined),
            )
          else
            TextButton.icon(
              onPressed: openDiagnostics,
              icon: const Icon(Icons.monitor_heart_outlined),
              label: const Text('Diagnostics'),
            ),
        ],
      ),
      body: BlocListener<HeadsetCubit, HeadsetState>(
        listenWhen: (previous, current) =>
            previous.snapshot.error != current.snapshot.error &&
            current.snapshot.error != null,
        listener: (context, state) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.snapshot.error!)));
        },
        child: BlocBuilder<HeadsetCubit, HeadsetState>(
          builder: (context, state) {
            final headset = state.snapshot;
            final cubit = context.read<HeadsetCubit>();
            final ready = headset.connection == HeadsetConnection.ready;
            return SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _DevicePanel(headset: headset, isDemo: isDemo),
                          if (headset.error != null) ...[
                            const SizedBox(height: 8),
                            Semantics(
                              liveRegion: true,
                              child: Text(headset.error!),
                            ),
                            if (ready)
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: TextButton(
                                  onPressed: cubit.refresh,
                                  child: const Text('Refresh settings'),
                                ),
                              ),
                          ],
                          const SizedBox(height: 24),
                          _SectionTitle('Listening mode'),
                          const SizedBox(height: 12),
                          _ModeSelector(headset: headset),
                          const SizedBox(height: 24),
                          _SectionTitle('Sound controls'),
                          const SizedBox(height: 12),
                          Card(
                            margin: EdgeInsets.zero,
                            child: Column(
                              children: [
                                for (final feature in Air5Feature.values)
                                  _FeatureRow(
                                    feature: feature,
                                    headset: headset,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          _FindRow(headset: headset),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
}

class _DevicePanel extends StatelessWidget {
  const _DevicePanel({required this.headset, required this.isDemo});
  final HeadsetSnapshot headset;
  final bool isDemo;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<HeadsetCubit>();
    final connection = headset.connection;
    final disconnected = connection == HeadsetConnection.disconnected;
    final ready = connection == HeadsetConnection.ready;
    final textTheme = Theme.of(context).textTheme;
    const foreground = Color(0xfff2fff7);
    const mint = Color(0xffa9e9c0);
    final status = switch (connection) {
      HeadsetConnection.disconnected => 'Disconnected',
      HeadsetConnection.connecting => 'Connecting…',
      HeadsetConnection.syncing => 'Reading settings…',
      HeadsetConnection.ready => 'Connected',
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xff20392e)
            : const Color(0xff142d24),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: foreground),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(status, style: const TextStyle(color: mint)),
              ),
              const SizedBox(height: 8),
              Text(
                headset.deviceName ?? 'realme Buds Air 5',
                style: textTheme.headlineSmall?.copyWith(color: foreground),
              ),
              if (isDemo) ...[
                const SizedBox(height: 4),
                const Text(
                  'Simulated headset',
                  style: TextStyle(color: Color(0xffb5cfc0)),
                ),
              ],
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      constraints.maxWidth < 210 ||
                      MediaQuery.textScalerOf(context).scale(14) > 20;
                  final readings = [
                    _BatteryMetric(
                      label: 'Left bud',
                      reading: headset.battery[1],
                    ),
                    _BatteryMetric(
                      label: 'Right bud',
                      reading: headset.battery[2],
                    ),
                    _BatteryMetric(label: 'Case', reading: headset.battery[3]),
                  ];
                  return stacked
                      ? Wrap(spacing: 20, runSpacing: 16, children: readings)
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final reading in readings)
                              Expanded(child: reading),
                          ],
                        );
                },
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: mint,
                      foregroundColor: const Color(0xff102d21),
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: disconnected
                        ? () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => DevicePickerPage(isDemo: isDemo),
                            ),
                          )
                        : cubit.disconnect,
                    child: Text(
                      disconnected
                          ? headset.error == 'Bluetooth link lost.'
                                ? 'Reconnect'
                                : 'Connect'
                          : ready
                          ? 'Disconnect'
                          : 'Cancel',
                    ),
                  ),
                  if (ready)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: foreground,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: cubit.refreshBattery,
                      child: const Text('Refresh battery'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BatteryMetric extends StatelessWidget {
  const _BatteryMetric({required this.label, required this.reading});
  final String label;
  final BatteryReading? reading;

  @override
  Widget build(BuildContext context) {
    final value = reading;
    final level = value == null ? '—' : '${value.percent}%';
    final charging = value?.charging ?? false;
    final spoken = value == null ? 'Unavailable' : '${value.percent} percent';
    return Semantics(
      label: '$label, $spoken${charging ? ', charging' : ''}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Color(0xffb5cfc0))),
          Text(
            level,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (charging) const Text('Charging'),
        ],
      ),
    );
  }
}

const _modeNames = {
  ListeningMode.anc: 'Noise cancelling',
  ListeningMode.transparency: 'Transparency',
  ListeningMode.off: 'Off',
};

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.headset});
  final HeadsetSnapshot headset;

  @override
  Widget build(BuildContext context) {
    final change = headset.pendingMode;
    final selected = headset.mode;
    final canChange =
        headset.connection == HeadsetConnection.ready && change == null;
    final cubit = context.read<HeadsetCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 390 ||
                MediaQuery.textScalerOf(context).scale(14) > 16;
            if (stacked) {
              return RadioGroup<ListeningMode>(
                groupValue: selected,
                onChanged: (mode) {
                  if (canChange && mode != null) unawaited(cubit.setMode(mode));
                },
                child: Column(
                  children: [
                    for (final entry in _modeNames.entries)
                      RadioListTile<ListeningMode>(
                        value: entry.key,
                        enabled: canChange,
                        title: Text(entry.value),
                      ),
                  ],
                ),
              );
            }
            return SegmentedButton<ListeningMode>(
              emptySelectionAllowed: true,
              segments: [
                for (final entry in _modeNames.entries)
                  ButtonSegment(value: entry.key, label: Text(entry.value)),
              ],
              selected: {?selected},
              onSelectionChanged: canChange
                  ? (selection) {
                      if (selection.isNotEmpty) {
                        unawaited(cubit.setMode(selection.single));
                      }
                    }
                  : null,
            );
          },
        ),
        if (change != null)
          Semantics(
            liveRegion: true,
            child: Text('Applying ${_modeNames[change]}…'),
          )
        else if (selected == null)
          const Text('Unavailable'),
      ],
    );
  }
}

const _featureNames = {
  Air5Feature.gameMode: 'Game mode',
  Air5Feature.windNoiseControl: 'Wind noise control',
  Air5Feature.dynamicBass: 'Dynamic bass',
};

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.feature, required this.headset});
  final Air5Feature feature;
  final HeadsetSnapshot headset;

  @override
  Widget build(BuildContext context) {
    final title = Text(_featureNames[feature]!);
    final value = headset.features[feature];
    final pending = headset.pendingFeatures.containsKey(feature);
    if (value == null) {
      return ListTile(
        title: title,
        subtitle: const Text('Unavailable'),
        enabled: false,
      );
    }
    return SwitchListTile(
      title: title,
      subtitle: pending
          ? Semantics(liveRegion: true, child: const Text('Applying…'))
          : null,
      value: value,
      onChanged: headset.connection == HeadsetConnection.ready && !pending
          ? (enabled) =>
                context.read<HeadsetCubit>().setFeature(feature, enabled)
          : null,
    );
  }
}

class _FindRow extends StatelessWidget {
  const _FindRow({required this.headset});
  final HeadsetSnapshot headset;

  @override
  Widget build(BuildContext context) {
    final canSend =
        headset.connection == HeadsetConnection.ready && !headset.findSending;
    final stopping = headset.findRequest == FindRequest.startSent;
    final status = switch (headset.findRequest) {
      FindRequest.startSent => 'Start request sent',
      FindRequest.stopSent => 'Stop request sent',
      null => null,
    };
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.sensors),
        title: Text(stopping ? 'Stop sound' : 'Find earbuds'),
        subtitle: status == null
            ? null
            : Semantics(liveRegion: true, child: Text(status)),
        enabled: canSend,
        onTap: !canSend
            ? null
            : () async {
                if (stopping) {
                  await context.read<HeadsetCubit>().find(false);
                  return;
                }
                final start = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Find earbuds'),
                    content: const Text(
                      'The earbuds may play a sound. Remove them from your ears before starting.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Start sound'),
                      ),
                    ],
                  ),
                );
                if (start == true && context.mounted) {
                  await context.read<HeadsetCubit>().find(true);
                }
              },
      ),
    );
  }
}
