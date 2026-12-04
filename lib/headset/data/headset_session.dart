import 'dart:async';
import 'dart:typed_data';

import '../protocol/air5.dart';
import '../protocol/codec.dart';
import 'headset_snapshot.dart';
import 'headset_transport.dart';

class HeadsetSession {
  HeadsetSession(
    this._transport, {
    this.readTimeout = const Duration(seconds: 5),
    this.confirmationDelay = const Duration(milliseconds: 180),
    this.writeSpacing = const Duration(milliseconds: 50),
    this.syncSpacing = const Duration(milliseconds: 60),
  });

  final HeadsetTransport _transport;
  final Duration readTimeout;
  final Duration confirmationDelay;
  final Duration writeSpacing;
  final Duration syncSpacing;
  final _snapshots = StreamController<HeadsetSnapshot>.broadcast();
  final _diagnostics = <DiagnosticEvent>[];
  _Connection? _connection;
  Future<void>? _closing;
  String? _error;
  bool _disposed = false;

  HeadsetSnapshot get currentSnapshot {
    final connection = _connection;
    return HeadsetSnapshot(
      connection: connection?.phase ?? HeadsetConnection.disconnected,
      deviceName: connection?.device.name,
      battery: connection?.battery ?? const {},
      mode: connection?.mode,
      features: connection?.features ?? const {},
      pendingMode: connection?.pending[_modeControl]?.value as ListeningMode?,
      pendingFeatures: {
        for (final entry in (connection?.pending ?? const {}).entries)
          if (entry.key is Air5Feature)
            entry.key as Air5Feature: entry.value.value as bool,
      },
      findRequest: connection?.findRequest,
      findSending: connection?.findSending ?? false,
      error: _error,
      diagnostics: _diagnostics,
    );
  }

  Stream<HeadsetSnapshot> get snapshots => _snapshots.stream;
  Future<List<PairedDevice>> listPaired() => _transport.listPaired();

  Future<void> connect(PairedDevice device) async {
    if (_closing case final closing?) await closing;
    if (_disposed || _connection != null) return;

    final connection = _Connection(
      device,
      onUnsupportedFragment: () =>
          _log('Skipped an unsupported fragmented frame'),
    );
    _connection = connection;
    _error = null;
    _log('Connecting');
    _publish();
    try {
      // Register the opening operation before any callback can tear it down.
      final opening = Future.sync(() => _transport.connect(device.id));
      connection.opening = opening;
      final incoming = await opening;
      if (!_isCurrent(connection)) return;
      connection.subscription = incoming.listen(
        (bytes) => _receive(connection, bytes),
        onDone: () => _linkLost(connection),
        onError: (Object error) => _linkLost(connection),
      );
      _log('Connected');
      await _sync(connection);
    } catch (error) {
      if (!_isCurrent(connection)) return;
      final failure = error is HeadsetTransportException ? error : null;
      await _disconnectWithError(
        failure?.message ??
            switch (failure?.issue) {
              DeviceIssue.permissionDenied => 'Bluetooth permission denied.',
              DeviceIssue.bluetoothOff => 'Bluetooth is off.',
              _ => 'Could not connect to the earbuds.',
            },
      );
    }
  }

  Future<void> refresh() async {
    final connection = _readyConnection;
    if (connection != null && connection.requestedReads.isEmpty) {
      await _sync(connection);
    }
  }

  Future<void> refreshBattery() async {
    final connection = _readyConnection;
    if (connection == null ||
        connection.requestedReads.contains(Air5.batteryReply)) {
      return;
    }
    _error = null;
    _publish();
    await _read(connection, Air5.readBattery(), Air5.batteryReply);
  }

  Future<void> _sync(_Connection connection) async {
    _error = null;
    connection.phase = HeadsetConnection.syncing;
    connection.initialReplies.addAll([
      Air5.batteryReply,
      Air5.listeningModeReply,
      Air5.featuresReply,
      Air5.notificationCapabilitiesReply,
    ]);
    _publish();

    // Queue all four before a capability reply can enqueue registrations.
    await Future.wait([
      _read(connection, Air5.readBattery(), Air5.batteryReply, initial: true),
      _read(
        connection,
        Air5.readListeningMode(),
        Air5.listeningModeReply,
        initial: true,
      ),
      _read(connection, Air5.readFeatures(), Air5.featuresReply, initial: true),
      _read(
        connection,
        Air5.readNotificationCapabilities(),
        Air5.notificationCapabilitiesReply,
        initial: true,
      ),
    ]);
  }

  Future<void> _read(
    _Connection connection,
    Air5Request request,
    int reply, {
    bool initial = false,
  }) async {
    connection.requestedReads.add(reply);
    try {
      await _send(
        connection,
        request,
        spacing: initial ? syncSpacing : writeSpacing,
        beforeWrite: () {
          connection.reads.remove(reply)?.cancel();
          connection.reads[reply] = Timer(readTimeout, () {
            if (!_isCurrent(connection)) return;
            _error = 'Some readings could not be refreshed.';
            _log('Read timed out');
            _finishRead(connection, reply);
            _publish();
          });
        },
      );
    } catch (_) {
      if (!_isCurrent(connection)) return;
      _error = 'Could not request headset readings.';
      _finishRead(connection, reply);
      _publish();
    }
  }

  Future<void> setMode(ListeningMode mode) => _change(
    _modeControl,
    mode,
    Air5.setListeningMode(mode),
    Air5.readListeningMode(),
  );

  Future<void> setFeature(Air5Feature feature, bool enabled) => _change(
    feature,
    enabled,
    Air5.setFeature(feature, enabled),
    Air5.readFeatures({feature}),
  );

  Future<void> _change(
    Object control,
    Object value,
    Air5Request request,
    Air5Request query,
  ) async {
    final connection = _readyConnection;
    if (connection == null || connection.pending.containsKey(control)) return;
    final change = _PendingChange(value);
    connection.pending[control] = change;
    _error = null;
    _publish();

    bool isPending() =>
        _isCurrent(connection) &&
        identical(connection.pending[control], change);

    void fail(String message) {
      if (!isPending()) return;
      connection.pending.remove(control)?.cancel();
      _error = message;
      _log(message);
      _publish();
    }

    try {
      await _send(
        connection,
        request,
        beforeWrite: () {
          change.sent = true;
          change.deadline = Timer(
            readTimeout,
            () => fail('Couldn’t confirm the change.'),
          );
        },
      );
      if (!isPending()) return;
      change.followUp = Timer(confirmationDelay, () async {
        if (!isPending()) return;
        try {
          await _send(connection, query, shouldWrite: isPending);
        } catch (_) {
          fail('Couldn’t confirm the change.');
        }
      });
    } catch (_) {
      fail('Could not send the change.');
    }
  }

  Future<void> find(bool start) async {
    final connection = _readyConnection;
    if (connection == null || connection.findSending) return;
    connection.findSending = true;
    _error = null;
    _publish();
    try {
      await _send(connection, Air5.find(start));
      if (!_isCurrent(connection)) return;
      connection.findRequest = start
          ? FindRequest.startSent
          : FindRequest.stopSent;
    } catch (_) {
      if (_isCurrent(connection)) _error = 'Could not send the Find request.';
    } finally {
      if (_isCurrent(connection)) {
        connection.findSending = false;
        _publish();
      }
    }
  }

  _Connection? get _readyConnection {
    final connection = _connection;
    return connection?.phase == HeadsetConnection.ready ? connection : null;
  }

  bool _isCurrent(_Connection connection) => identical(_connection, connection);

  Future<void> _send(
    _Connection connection,
    Air5Request request, {
    Duration? spacing,
    void Function()? beforeWrite,
    bool Function()? shouldWrite,
  }) {
    final job = connection.writeQueue.then((_) async {
      if (!_isCurrent(connection)) return;
      final elapsed = connection.sinceWrite?.elapsed;
      final gap = spacing ?? writeSpacing;
      if (elapsed != null && elapsed < gap) {
        await Future<void>.delayed(gap - elapsed);
      }
      // Teardown or an earlier reply may have made this queued write obsolete.
      if (!_isCurrent(connection) || shouldWrite?.call() == false) return;

      final bytes = request.encode(connection.transferId);
      connection.transferId = (connection.transferId + 1) & 0xff;
      connection.sinceWrite = Stopwatch()..start();
      beforeWrite?.call();
      _log('Sent ${_commandLabel(request.command)}', frame: bytes);
      _publish();
      await _transport.write(bytes);
    });
    // A failing write belongs to its caller. Keep later writes runnable.
    connection.writeQueue = job.then<void>((_) {}, onError: (Object _) {});
    return job;
  }

  void _receive(_Connection connection, Uint8List bytes) {
    if (!_isCurrent(connection)) return;
    _log('Received bytes', frame: bytes);
    for (final packet in connection.decoder.push(bytes)) {
      _log('Received ${_commandLabel(packet.command)}');
      _applyPacket(connection, packet);
    }
    _publish();
  }

  void _applyPacket(_Connection connection, Packet packet) {
    final payload = packet.payload;
    switch (packet.command) {
      case Air5.batteryReply:
        final battery = decodeBattery(payload);
        if (battery == null) return;
        connection.battery = battery;
      case Air5.listeningModeReply:
        final mode = Air5.decodeListeningMode(payload);
        if (mode == null) return;
        _confirmMode(connection, mode);
      case Air5.featuresReply:
        final features = Air5.decodeFeatures(payload);
        if (features == null) return;
        connection.features.addAll(features);
        for (final entry in features.entries) {
          _confirm(connection, entry.key, entry.value);
        }
      case Air5.notificationCapabilitiesReply:
        final events = Air5.decodeNotificationCapabilities(payload);
        if (events == null) return;
        for (final event in events) {
          if (connection.registered.add(event)) {
            unawaited(_register(connection, event));
          }
        }
      case Air5.notification:
        final battery = Air5.decodeBatteryNotification(payload);
        if (battery != null) {
          connection.battery = {...connection.battery, ...battery};
        }
        final mode = Air5.decodeListeningModeNotification(payload);
        if (mode != null) _confirmMode(connection, mode);
        return;
      default:
        return;
    }
    if (connection.reads.containsKey(packet.command)) {
      _finishRead(connection, packet.command);
    }
  }

  void _confirmMode(_Connection connection, ListeningMode mode) {
    connection.mode = mode;
    _confirm(connection, _modeControl, mode);
  }

  void _confirm(_Connection connection, Object control, Object value) {
    final change = connection.pending[control];
    if (change != null && change.sent && change.value == value) {
      connection.pending.remove(control)?.cancel();
    }
  }

  void _finishRead(_Connection connection, int reply) {
    connection.requestedReads.remove(reply);
    connection.reads.remove(reply)?.cancel();
    if (connection.initialReplies.remove(reply) &&
        connection.initialReplies.isEmpty) {
      connection.phase = HeadsetConnection.ready;
      _log('Ready');
    }
  }

  Future<void> _register(_Connection connection, Air5Event event) async {
    try {
      await _send(connection, Air5.registerNotification(event));
    } catch (_) {
      if (!_isCurrent(connection)) return;
      connection.registered.remove(event);
      _log('Could not register a notification');
      _publish();
    }
  }

  void _linkLost(_Connection connection) {
    if (_isCurrent(connection)) {
      unawaited(_disconnectWithError('Bluetooth link lost.'));
    }
  }

  Future<void> disconnect() => _disconnectWithError(null);

  Future<void> _disconnectWithError(String? error) {
    final connection = _connection;
    if (connection == null) return _closing ?? Future.value();

    // Invalidate the connection before cancelling subscriptions or closing I/O.
    _connection = null;
    _error = error;
    for (final timer in connection.reads.values) {
      timer.cancel();
    }
    for (final change in connection.pending.values) {
      change.cancel();
    }
    connection.decoder.reset();
    _log(error ?? 'Disconnected');
    final closing = _closeTransport(connection);
    _closing = closing;
    _publish();
    return closing;
  }

  Future<void> _closeTransport(_Connection connection) async {
    try {
      await connection.subscription?.cancel();
      await _transport.disconnect();
      // Wait out cancelled native work before allowing a new connection.
      if (connection.subscription == null) {
        try {
          await connection.opening;
          await _transport.disconnect();
        } catch (_) {
          // A cancelled connect may report an error after disconnect returns.
        }
      }
      await connection.writeQueue;
    } catch (_) {
      _error ??= 'Could not close the headset connection.';
      _log('Connection cleanup failed');
      _publish();
    } finally {
      _closing = null;
    }
  }

  void clearDiagnostics() {
    _diagnostics.clear();
    _publish();
  }

  void _log(String message, {Uint8List? frame}) {
    final rawFrame = frame?.map(_hexByte).join(' ');
    _diagnostics.add((
      time: DateTime.now(),
      message: message,
      rawFrame: rawFrame,
    ));
    if (_diagnostics.length > 100) _diagnostics.removeAt(0);
  }

  String _commandLabel(int command) =>
      'command 0x${command.toRadixString(16).padLeft(4, '0')}';
  String _hexByte(int byte) => byte.toRadixString(16).padLeft(2, '0');

  void _publish() {
    if (!_disposed) _snapshots.add(currentSnapshot);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await disconnect();
      await _transport.dispose();
    } finally {
      await _snapshots.close();
    }
  }
}

const _modeControl = 'listening mode';

/// A new instance isolates decoder state, timers and writes on every reconnect.
class _Connection {
  _Connection(this.device, {required void Function() onUnsupportedFragment})
    : decoder = FrameDecoder(onUnsupportedFragment: onUnsupportedFragment);
  final PairedDevice device;
  final FrameDecoder decoder;
  HeadsetConnection phase = HeadsetConnection.connecting;
  Future<Stream<Uint8List>>? opening;
  StreamSubscription<Uint8List>? subscription;
  Future<void> writeQueue = Future.value();
  Stopwatch? sinceWrite;
  int transferId = 0;
  Map<int, BatteryReading> battery = const {};
  ListeningMode? mode;
  final features = <Air5Feature, bool>{};
  final pending = <Object, _PendingChange>{};
  final reads = <int, Timer>{};
  final requestedReads = <int>{};
  final initialReplies = <int>{};
  final registered = <Air5Event>{};
  FindRequest? findRequest;
  bool findSending = false;
}

class _PendingChange {
  _PendingChange(this.value);
  final Object value;
  bool sent = false;
  Timer? deadline;
  Timer? followUp;

  void cancel() {
    deadline?.cancel();
    followUp?.cancel();
  }
}
