class BackgroundRunnerService {
  BackgroundRunnerService._();

  static void start({int intervalMs = 10000, void Function()? onTick}) {}
  static void stop() {}
  static Future<bool> requestWakeLock() async => false;
  static Future<void> releaseWakeLock() async {}
}
