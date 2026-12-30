import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// Отчёты о сбоях в Firebase Crashlytics. Аккаунт и телефон не передаём.
///
/// Ошибки Dart пишем как «non-fatal»: приложение после них продолжает
/// работать. Настоящие падения (нативные) Crashlytics ловит сам.
abstract final class CrashReporting {
  static Future<void> initialize() async {
    if (kIsWeb || Firebase.apps.isEmpty) return;
    final crashlytics = FirebaseCrashlytics.instance;
    await crashlytics.setCrashlyticsCollectionEnabled(kReleaseMode);
    if (!kReleaseMode) return;

    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      if (details.silent || isNoise(details.exception, details.library)) {
        return;
      }
      unawaited(crashlytics.recordFlutterError(details));
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      debugPrint('Uncaught error: $error\n$stack');
      if (!isNoise(error)) unawaited(crashlytics.recordError(error, stack));
      return true;
    };
  }

  /// Плохая сеть и незагрузившиеся картинки — не ошибки приложения.
  @visibleForTesting
  static bool isNoise(Object error, [String? library]) {
    if (library == 'image resource service') return true;
    if (error is TimeoutException) return true;
    final type = '${error.runtimeType}';
    return type.contains('SocketException') ||
        type.contains('ClientException') ||
        type.contains('HandshakeException') ||
        type.contains('HttpException');
  }
}
