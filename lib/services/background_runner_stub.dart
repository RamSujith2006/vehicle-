class BackgroundRunnerService {
  BackgroundRunnerService._();

  static void start({int intervalMs = 10000, void Function()? onTick}) {}
  static void stop() {}
  static Future<bool> requestWakeLock() async => false;
  static Future<void> releaseWakeLock() async {}
  static bool get isDocumentHidden => false;
  static String get notificationPermission => 'granted';
  static Future<String> requestNotificationPermission() async => 'granted';
  static Future<bool> showNotification({
    required String title,
    required String body,
    String? tag,
  }) async =>
      false;
}
