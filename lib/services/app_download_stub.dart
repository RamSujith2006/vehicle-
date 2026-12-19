import 'package:flutter/foundation.dart';
import 'app_download_types.dart';

class AppDownloadService {
  AppDownloadService._();

  static bool get isWeb => kIsWeb;

  static bool get canPromptInstall => false;

  static bool get isInstalledApp => true;

  static String get platformHint => defaultTargetPlatform.name.toLowerCase();

  static String get shareableAppUrl => '';

  static Future<PwaInstallOutcome> installWebApp() async {
    return PwaInstallOutcome.alreadyInstalled;
  }

  static Future<bool> downloadArtifact(
    String relativePath,
    String filename,
  ) async {
    return false;
  }
}
