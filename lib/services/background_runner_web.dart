import 'dart:js_interop';

@JS('vanetStartBackgroundWorker')
external void _startWorker(JSNumber intervalMs, JSFunction onTick);

@JS('vanetStopBackgroundWorker')
external void _stopWorker();

@JS('vanetRequestWakeLock')
external JSPromise<JSBoolean>? _requestWakeLock();

@JS('vanetReleaseWakeLock')
external void _releaseWakeLock();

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
}
