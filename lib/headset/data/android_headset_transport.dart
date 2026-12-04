import 'dart:async';

import 'package:flutter/services.dart';

import 'headset_transport.dart';

/// Uses session IDs to keep late native callbacks out of a new connection.
class AndroidHeadsetTransport implements HeadsetTransport {
  static const _commands = MethodChannel('ezphones/headset');
  static const _events = EventChannel('ezphones/headset_events');
  static int _nextSessionId = 0;

  StreamSubscription<dynamic>? _eventsSubscription;
  Completer<void>? _ready;
  _AndroidLink? _link;

  @override
  Future<List<PairedDevice>> listPaired() async {
    final devices = await _call<List<Object?>>('listPaired') ?? [];
    return [
      for (final device in devices.whereType<Map<Object?, Object?>>())
        if (device case {'id': final String id, 'name': final String name})
          (id: id, name: name),
    ];
  }

  @override
  Future<Stream<Uint8List>> connect(String deviceId) async {
    if (_link != null) throw StateError('A connection is already open.');
    final link = _AndroidLink(++_nextSessionId);
    _link = link;
    try {
      await Future.any([_listen(), link.cancelled.future])
          .timeout(const Duration(seconds: 5));
      if (!identical(_link, link)) throw _cancelled;
      await Future.any([
        _call<void>('connect', {'deviceId': deviceId, 'sessionId': link.id}),
        link.cancelled.future,
      ]).timeout(const Duration(seconds: 15));
      if (!identical(_link, link)) throw _cancelled;
      return link.bytes.stream;
    } catch (error) {
      if (identical(_link, link)) await disconnect();
      if (error is TimeoutException) {
        if (_ready?.isCompleted == false) await _stopListening();
        throw const HeadsetTransportException(
          DeviceIssue.connectionFailed,
          'Bluetooth connection timed out.',
        );
      }
      rethrow;
    }
  }

  Future<void> _listen() {
    if (_ready case final ready?) return ready.future;
    final ready = Completer<void>();
    _ready = ready;
    _eventsSubscription = _events.receiveBroadcastStream().listen(
      _handleEvent,
      onError: (Object _) => _eventStreamEnded(),
      onDone: _eventStreamEnded,
    );
    return ready.future;
  }

  void _handleEvent(dynamic event) {
    if (event case {'type': 'ready'}) {
      final ready = _ready;
      if (ready != null && !ready.isCompleted) ready.complete();
      return;
    }

    final link = _link;
    if (link == null ||
        link.bytes.isClosed ||
        event is! Map ||
        event['sessionId'] != link.id) {
      return;
    }

    switch (event) {
      case {'type': 'bytes', 'bytes': final Uint8List bytes}:
        link.bytes.add(bytes);
      case {'type': 'closed'}:
        unawaited(link.bytes.close());
      case {'type': 'error'}:
        link.bytes.addError(
          const HeadsetTransportException(DeviceIssue.connectionFailed),
        );
        unawaited(link.bytes.close());
    }
  }

  void _eventStreamEnded() => unawaited(_stopListening());

  Future<void> _stopListening() async {
    final ready = _ready;
    _ready = null;
    final subscription = _eventsSubscription;
    _eventsSubscription = null;
    if (ready != null && !ready.isCompleted) ready.completeError(_cancelled);
    final link = _link;
    if (link != null && !link.bytes.isClosed) unawaited(link.bytes.close());
    await subscription?.cancel();
  }

  @override
  Future<void> write(Uint8List bytes) async {
    final link = _link;
    if (link == null) throw _cancelled;
    await _call<void>('write', {'sessionId': link.id, 'bytes': bytes});
  }

  @override
  Future<void> disconnect() async {
    final link = _link;
    if (link == null) return;
    _link = null;
    link.cancelled.complete();
    unawaited(link.bytes.close());
    await _call<void>('disconnect', {'sessionId': link.id});
  }

  @override
  Future<void> dispose() async {
    try {
      await disconnect();
    } finally {
      await _stopListening();
    }
  }

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _commands.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      final issue = switch (error.code) {
        'permission_denied' => DeviceIssue.permissionDenied,
        'bluetooth_off' => DeviceIssue.bluetoothOff,
        _ => DeviceIssue.connectionFailed,
      };
      throw HeadsetTransportException(issue, error.message);
    } on MissingPluginException {
      throw const HeadsetTransportException(
        DeviceIssue.connectionFailed,
        'Restart the Android app to load the Bluetooth bridge.',
      );
    }
  }
}

const _cancelled = HeadsetTransportException(
  DeviceIssue.connectionFailed,
  'Bluetooth connection closed.',
);

class _AndroidLink {
  _AndroidLink(this.id);

  final int id;
  final bytes = StreamController<Uint8List>();
  final cancelled = Completer<void>();
}
