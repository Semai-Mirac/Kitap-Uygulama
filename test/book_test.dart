// Firebase başlatmadan çalışan saf birim testleri.
// (flutter create'in ürettiği varsayılan widget_test.dart, var olmayan
// `MyApp` sınıfını kullandığı için bu dosya ile değiştirildi.)
import 'package:bir_kitap_bir_ben/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Book.fromVolume', () {
    test('Google Books yanıtını doğru ayrıştırır', () {
      final b = Book.fromVolume({
        'id': 'abc123',
        'volumeInfo': {
          'title': 'Kürk Mantolu Madonna',
          'authors': ['Sabahattin Ali'],
          'imageLinks': {'thumbnail': 'http://books.google.com/x.jpg'},
        },
      });
      expect(b.id, 'abc123');
      expect(b.title, 'Kürk Mantolu Madonna');
      expect(b.authors, 'Sabahattin Ali');
      expect(b.cover, 'https://books.google.com/x.jpg');
      expect(b.status, 'read');
      expect(b.visibility, 'private');
    });

    test('eksik alanlarda varsayılanları kullanır', () {
      final b = Book.fromVolume({'id': 'x'});
      expect(b.title, 'Adsız');
      expect(b.authors, '');
      expect(b.cover, '');
    });
  });
}
