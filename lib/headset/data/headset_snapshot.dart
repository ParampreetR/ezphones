import '../protocol/air5.dart';

enum HeadsetConnection { disconnected, connecting, syncing, ready }

enum FindRequest { startSent, stopSent }

typedef DiagnosticEvent = ({DateTime time, String message, String? rawFrame});

/// Everything the UI can read about the current connection.
class HeadsetSnapshot {
  HeadsetSnapshot({
    this.connection = HeadsetConnection.disconnected,
    this.deviceName,
    Map<int, BatteryReading> battery = const {},
    this.mode,
    Map<Air5Feature, bool> features = const {},
    this.pendingMode,
    Map<Air5Feature, bool> pendingFeatures = const {},
    this.findRequest,
    this.findSending = false,
    this.error,
    List<DiagnosticEvent> diagnostics = const [],
  }) : battery = Map.unmodifiable(battery),
       features = Map.unmodifiable(features),
       pendingFeatures = Map.unmodifiable(pendingFeatures),
       diagnostics = List.unmodifiable(diagnostics);

  final HeadsetConnection connection;
  final String? deviceName;
  final Map<int, BatteryReading> battery;
  final ListeningMode? mode;
  final Map<Air5Feature, bool> features;
  final ListeningMode? pendingMode;
  final Map<Air5Feature, bool> pendingFeatures;
  final FindRequest? findRequest;
  final bool findSending;
  final String? error;
  final List<DiagnosticEvent> diagnostics;
}
