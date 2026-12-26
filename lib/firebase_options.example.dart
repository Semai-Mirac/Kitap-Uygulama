// Public repo klonlandığında yerel derleme için şablon dosya.
// Gerçek yapılandırma için `flutterfire configure` komutunu çalıştırın veya
// yalnızca Önizleme Modu ile derlemek için bu dosyayı `lib/firebase_options.dart`
// adıyla kopyalayın.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase yapılandırılmadı. Kendi Firebase projenizle `flutterfire configure` çalıştırın.',
    );
  }
}
