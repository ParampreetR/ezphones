import 'package:shared_preferences/shared_preferences.dart';

abstract interface class DiagnosticsPreferences {
  Future<bool> readShowRawFrames();
  Future<void> writeShowRawFrames(bool enabled);
}

class SharedDiagnosticsPreferences implements DiagnosticsPreferences {
  late final _preferences = SharedPreferencesAsync();

  @override
  Future<bool> readShowRawFrames() async =>
      await _preferences.getBool('showRawFrames') ?? false;

  @override
  Future<void> writeShowRawFrames(bool enabled) =>
      _preferences.setBool('showRawFrames', enabled);
}
