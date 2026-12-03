import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'headset_cubit.dart';
import 'headset_state.dart';

class DiagnosticsPage extends StatelessWidget {
  const DiagnosticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<HeadsetCubit>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnostics'),
        actions: [
          TextButton(
            onPressed: cubit.clearDiagnostics,
            child: const Text('Clear'),
          ),
        ],
      ),
      body: SafeArea(
        child: BlocBuilder<HeadsetCubit, HeadsetState>(
          builder: (context, state) {
            final events = state.snapshot.diagnostics.reversed.toList();
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                SwitchListTile(
                  title: const Text('Show raw frames'),
                  value: state.showRawFrames,
                  onChanged: (enabled) async {
                    final saved = await cubit.setShowRawFrames(enabled);
                    if (!saved && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not save the diagnostics preference.',
                          ),
                        ),
                      );
                    }
                  },
                ),
                if (events.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No events yet'),
                  ),
                for (final event in events)
                  ListTile(
                    title: Text(event.message),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          TimeOfDay.fromDateTime(event.time).format(context),
                        ),
                        if (state.showRawFrames && event.rawFrame != null)
                          SelectableText(
                            event.rawFrame!,
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
