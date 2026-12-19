import 'dart:js_interop';
import 'app_download_types.dart';

@JS('vanetCanInstallPwa')
external JSBoolean? _vanetCanInstallPwa();

@JS('vanetIsStandalonePwa')
external JSBoolean? _vanetIsStandalonePwa();

@JS('vanetPlatformHint')
external JSString? _vanetPlatformHint();

@JS('vanetCurrentUrl')
external JSString? _vanetCurrentUrl();

@JS('vanetInstallPwa')
external JSPromise<JSString>? _vanetInstallPwa();

@JS('vanetDownloadArtifact')
external JSPromise<JSBoolean>? _vanetDownloadArtifact(
  JSString path,
  JSString filename,
);

class AppDownloadService {
  AppDownloadService._();

  static bool get isWeb => true;

  static bool get canPromptInstall {
    try {
      return _vanetCanInstallPwa()?.toDart ?? false;
    } catch (_) {
      return false;
    }
  }

  static bool get isInstalledApp {
    try {
      return _vanetIsStandalonePwa()?.toDart ?? false;
    } catch (_) {
      return false;
    }
  }

  static String get platformHint {
    try {
      return _vanetPlatformHint()?.toDart ?? 'web';
    } catch (_) {
      return 'web';
    }
  }

  static String get shareableAppUrl {
    try {
      return _vanetCurrentUrl()?.toDart ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<PwaInstallOutcome> installWebApp() async {
    try {
      final promise = _vanetInstallPwa();
      if (promise == null) return PwaInstallOutcome.unavailable;
      final result = (await promise.toDart).toDart;
      switch (result) {
        case 'accepted':
          return PwaInstallOutcome.accepted;
        case 'dismissed':
          return PwaInstallOutcome.dismissed;
        case 'installed':
          return PwaInstallOutcome.alreadyInstalled;
        default:
          return PwaInstallOutcome.unavailable;
      }
    } catch (_) {
      return PwaInstallOutcome.unavailable;
    }
  }

  static Future<bool> downloadArtifact(
    String relativePath,
    String filename,
  ) async {
    try {
      final promise = _vanetDownloadArtifact(
        relativePath.toJS,
        filename.toJS,
      );
      if (promise == null) return false;
      return (await promise.toDart).toDart;
    } catch (_) {
      return false;
    }
  }
}
