import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/diagnostics_preferences.dart';
import '../data/headset_session.dart';
import '../data/headset_snapshot.dart';
import '../data/headset_transport.dart';
import '../protocol/air5.dart';
import 'headset_state.dart';

class HeadsetCubit extends Cubit<HeadsetState> {
  HeadsetCubit(this._session, {this._preferences})
    : super(HeadsetState.fromSnapshot(_session.currentSnapshot)) {
    _subscription = _session.snapshots.listen((snapshot) {
      emit(
        HeadsetState.fromSnapshot(snapshot, showRawFrames: state.showRawFrames),
      );
      
    });
  }

  final HeadsetSession _session;
  final DiagnosticsPreferences? _preferences;
  late final StreamSubscription<HeadsetSnapshot> _subscription;
  bool _preferenceEditing = false;
  bool _preferenceEdited = false;

  Future<List<PairedDevice>> listPaired() => _session.listPaired();
  Future<void> connect(PairedDevice device) => _session.connect(device);
  Future<void> disconnect() => _session.disconnect();
  Future<void> refresh() => _session.refresh();
  Future<void> refreshBattery() => _session.refreshBattery();
  Future<void> setMode(ListeningMode mode) => _session.setMode(mode);
  Future<void> setFeature(Air5Feature feature, bool enabled) =>
      _session.setFeature(feature, enabled);
  Future<void> find(bool start) => _session.find(start);
  void clearDiagnostics() => _session.clearDiagnostics();

  Future<void> loadPreferences() async {
    try {
      final enabled = await _preferences?.readShowRawFrames() ?? false;
      if (!isClosed && !_preferenceEdited) _showRawFrames(enabled);
    } catch (_) {
      // Diagnostics is still available if the stored preference cannot load.
    }
  }

  Future<bool> setShowRawFrames(bool enabled) async {
    if (_preferenceEditing || isClosed) return true;
    _preferenceEditing = _preferenceEdited = true;
    final previous = state.showRawFrames;
    _showRawFrames(enabled);
    try {
      await _preferences?.writeShowRawFrames(enabled);
      return true;
    } catch (_) {
      if (!isClosed) _showRawFrames(previous);
      return false;
    } finally {
      _preferenceEditing = false;
    }
  }

  void _showRawFrames(bool enabled) {
    emit(HeadsetState.fromSnapshot(state.snapshot, showRawFrames: enabled));
  }

  @override
  Future<void> close() async {
    try {
      await _subscription.cancel();
      await _session.dispose();
    } finally {
      await super.close();
    }
  }
}
