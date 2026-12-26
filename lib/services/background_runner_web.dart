import 'dart:js_interop';

@JS('vanetStartBackgroundWorker')
external void _startWorker(JSNumber intervalMs, JSFunction onTick);

@JS('vanetStopBackgroundWorker')
external void _stopWorker();

@JS('vanetRequestWakeLock')
external JSPromise<JSBoolean>? _requestWakeLock();

@JS('vanetReleaseWakeLock')
external void _releaseWakeLock();

@JS('vanetIsDocumentHidden')
external JSBoolean? _isDocumentHidden();

@JS('vanetNotificationPermission')
external JSString? _notificationPermission();

@JS('vanetRequestNotificationPermission')
external JSPromise<JSString>? _requestNotificationPermission();

@JS('vanetShowBackgroundNotification')
external JSPromise<JSBoolean>? _showBackgroundNotification(
  JSString title,
  JSString body,
  JSString tag,
);

class BackgroundRunnerService {
  BackgroundRunnerService._();

  static void start({int intervalMs = 10000, void Function()? onTick}) {
    try {
      final cb = (JSAny? _) {
        onTick?.call();
      }.toJS;
      _startWorker(intervalMs.toJS, cb);
    } catch (_) {}
  }

  static void stop() {
    try {
      _stopWorker();
    } catch (_) {}
  }

  static Future<bool> requestWakeLock() async {
    try {
      final p = _requestWakeLock();
      if (p == null) return false;
      return (await p.toDart).toDart;
    } catch (_) {
      return false;
    }
  }

  static Future<void> releaseWakeLock() async {
    try {
      _releaseWakeLock();
    } catch (_) {}
  }

  static bool get isDocumentHidden {
    try {
      return _isDocumentHidden()?.toDart ?? false;
    } catch (_) {
      return false;
    }
  }

  static String get notificationPermission {
    try {
      return _notificationPermission()?.toDart ?? 'default';
    } catch (_) {
      return 'default';
    }
  }

  static Future<String> requestNotificationPermission() async {
    try {
      final p = _requestNotificationPermission();
      if (p == null) return 'unsupported';
      return (await p.toDart).toDart;
    } catch (_) {
      return 'denied';
    }
  }

  static Future<bool> showNotification({
    required String title,
    required String body,
    String? tag,
  }) async {
    try {
      final p = _showBackgroundNotification(
        title.toJS,
        body.toJS,
        (tag ?? 'vanet-alert').toJS,
      );
      if (p == null) return false;
      return (await p.toDart).toDart;
    } catch (_) {
      return false;
    }
  }
}
