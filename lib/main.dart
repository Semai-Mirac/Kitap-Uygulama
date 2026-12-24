import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'firebase_options.dart'; // `flutterfire configure` üretir
import 'screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) {
    final base = ThemeData(brightness: Brightness.dark);
    return MaterialApp(
      title: 'Bir Kitap Bir Ben',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: base.copyWith(
        scaffoldBackgroundColor: const Color(0xFF121A14),
        colorScheme: const ColorScheme.dark(primary: gold, surface: panel),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF121A14), elevation: 0),
        textTheme: GoogleFonts.manropeTextTheme(base.textTheme)
            .apply(bodyColor: const Color(0xFFEDE4CF), displayColor: const Color(0xFFEDE4CF)),
      ),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (_, s) => s.data == null ? const LoginScreen() : const LibraryScreen(),
      ),
    );
  }
}
