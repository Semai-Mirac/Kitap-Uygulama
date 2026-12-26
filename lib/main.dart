import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/error_reporter.dart';
import 'core/theme.dart';
import 'firebase_options.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppErrorReporter.install();

  var firebaseReady = false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseReady = true;
  } on UnsupportedError {
    try {
      await Firebase.initializeApp();
      firebaseReady = true;
    } catch (_) {
      firebaseReady = false;
    }
  } catch (e, st) {
    AppErrorReporter.recordError(e, st);
    firebaseReady = false;
  }

  runApp(App(firebaseReady: firebaseReady));
}

class App extends StatefulWidget {
  final bool firebaseReady;

  const App({
    super.key,
    this.firebaseReady = true,
  });

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  Stream<User?>? _authStream;
  bool _previewMode = false;

  @override
  void initState() {
    super.initState();
    if (widget.firebaseReady && Firebase.apps.isNotEmpty) {
      _authStream = FirebaseAuth.instance.authStateChanges();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bir Kitap Bir Ben',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [
        Locale('tr', 'TR'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.dark,
      home: _buildHome(),
    );
  }

  Widget _buildHome() {
    if (_authStream == null) {
      if (_previewMode) {
        return const HomeScreen();
      }
      return LoginScreen(
        onEnterPreview: () => setState(() => _previewMode = true),
      );
    }

    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: ink,
            body: Center(
              child: CircularProgressIndicator(color: gold),
            ),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: ink,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: gold, size: 42),
                    const SizedBox(height: 12),
                    Text(
                      'Oturum durumu okunamadı.',
                      style: serif(24),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Lütfen uygulamayı yeniden başlatın veya bağlantınızı kontrol edin.',
                      style: TextStyle(color: muted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return snapshot.data == null
            ? const LoginScreen()
            : const HomeScreen();
      },
    );
  }
}
