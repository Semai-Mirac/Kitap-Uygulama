import 'package:flutter/foundation.dart';

typedef ErrorForwarder = void Function(
  Object error,
  StackTrace? stackTrace, {
  required bool fatal,
});

/// Uygulama genelinde yakalanmayan Flutter çerçeve ve asenkron platform hatalarını
/// tek noktadan toplar.
///
/// Opsiyonel `firebase_crashlytics` entegrasyonu için:
/// 1. `flutter pub add firebase_crashlytics`
/// 2. `main()` içinde `Firebase.initializeApp(...)` sonrasında:
///    ```dart
///    AppErrorReporter.install(
///      forwarder: (error, stack, {required bool fatal}) {
///        FirebaseCrashlytics.instance.recordError(error, stack, fatal: fatal);
///      },
///    );
///    ```
class AppErrorReporter {
  const AppErrorReporter._();

  static ErrorForwarder? _forwarder;

  static void install({ErrorForwarder? forwarder}) {
    _forwarder = forwarder;

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      recordFlutterError(details);
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      recordError(error, stack, fatal: true);
      return true;
    };
  }

  static void recordFlutterError(FlutterErrorDetails details) {
    if (kDebugMode) {
      debugPrint('[FlutterError] ${details.exceptionAsString()}');
    }
    _forwarder?.call(
      details.exception,
      details.stack,
      fatal: false,
    );
  }

  static void recordError(
    Object error,
    StackTrace? stackTrace, {
    bool fatal = false,
  }) {
    if (kDebugMode) {
      debugPrint('[AppError${fatal ? ":FATAL" : ""}] $error');
      if (stackTrace != null) {
        debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
      }
    }
    _forwarder?.call(error, stackTrace, fatal: fatal);
  }
}
