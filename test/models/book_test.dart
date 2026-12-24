import 'package:bir_kitap_bir_ben/models/book.dart';
import 'package:bir_kitap_bir_ben/models/quote.dart';
import 'package:bir_kitap_bir_ben/screens/login_screen.dart';
import 'package:bir_kitap_bir_ben/services.dart';
import 'package:bir_kitap_bir_ben/theme.dart';
import 'package:bir_kitap_bir_ben/widgets/book_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Book modeli ve yardımcıları', () {
    test('Google Books yanıtını, yılı ve HTML açıklamayı temizleyerek ayrıştırır', () {
      final b = Book.fromVolume({
        'id': 'abc123',
        'volumeInfo': {
          'title': 'Kürk Mantolu Madonna',
          'authors': ['Sabahattin Ali'],
          'pageCount': 160,
          'publishedDate': '1943-05-12',
          'description': '<p>Raif Efendi &amp; <b>Maria Puder</b>.<br/>Unutulmaz bir öykü.</p>',
          'imageLinks': {'thumbnail': 'http://books.google.com/x.jpg'},
        },
      });
      expect(b.id, 'abc123');
      expect(b.title, 'Kürk Mantolu Madonna');
      expect(b.authors, 'Sabahattin Ali');
      expect(b.cover, 'https://books.google.com/x.jpg');
      expect(b.pageCount, 160);
      expect(b.publishedYear, '1943');
      expect(b.description, 'Raif Efendi & Maria Puder.\nUnutulmaz bir öykü.');
      expect(b.status, 'read');
      expect(b.visibility, 'private');
    });

    test('thumbnail yoksa smallThumbnail kullanır', () {
      final b = Book.fromVolume({
        'id': 'vol2',
        'volumeInfo': {
          'title': 'İnce Memed',
          'imageLinks': {'smallThumbnail': 'http://books.google.com/small.jpg'},
        },
      });
      expect(b.cover, 'https://books.google.com/small.jpg');
    });

    test('eksik alanlarda ve boş id durumunda geriye uyumlu varsayılan üretir', () {
      final b = Book.fromVolume({'id': '   '});
      expect(b.id.isNotEmpty, isTrue);
      expect(b.title, 'Adsız');
      expect(b.authors, '');
      expect(b.cover, '');
      expect(b.pageCount, isNull);
      expect(b.currentPage, isNull);
      expect(b.publishedDate, isNull);
      expect(b.description, isNull);
    });

    test('mergeMissingMetadataFrom kayıtlı kullanıcı verilerini korur', () {
      const saved = Book(
        id: 'b1',
        title: 'Tutunamayanlar',
        authors: 'Oğuz Atay',
        status: 'reading',
        rating: 5,
        comment: 'Harika',
        feelings: ['Hayranlık'],
        currentPage: 210,
      );
      const fromGoogle = Book(
        id: 'b1',
        title: 'Tutunamayanlar',
        authors: 'Oğuz Atay',
        cover: 'https://books.google.com/t.jpg',
        pageCount: 724,
        publishedDate: '1972',
        description: 'Selim Işık ve Turgut Özben.',
      );

      final merged = saved.mergeMissingMetadataFrom(fromGoogle);
      expect(merged.status, 'reading');
      expect(merged.rating, 5);
      expect(merged.comment, 'Harika');
      expect(merged.feelings, ['Hayranlık']);
      expect(merged.currentPage, 210);
      expect(merged.pageCount, 724);
      expect(merged.publishedYear, '1972');
      expect(merged.cover, 'https://books.google.com/t.jpg');
    });

    test('trLower Türkçe İ/I dönüşümünü doğru yapar', () {
      expect(Book.trLower('İNCE MEMED - IŞIK'), 'ince memed - ışık');
    });
  });

  group('Quote modeli', () {
    test('formatCitation kitap, yazar ve sayfa bilgisini edebi biçimde üretir', () {
      const q = Quote(
        id: 'q1',
        text: 'İnsan ruhunun ayrı bir mevsimi vardır.',
        page: 84,
      );
      expect(
        q.formatCitation(
          bookTitle: 'Huzur',
          authors: 'Ahmet Hamdi Tanpınar',
        ),
        '“İnsan ruhunun ayrı bir mevsimi vardır.”\n— Huzur, Ahmet Hamdi Tanpınar (s. 84)',
      );
    });
  });

  group('BooksApi.search', () {
    test('boş sorguda ağ isteği yapmadan boş liste döndürür', () async {
      final res = await BooksApi.search('   ', startIndex: 20);
      expect(res, isEmpty);
    });
  });

  group('Widget ve küçük ekran taşma testleri', () {
    testWidgets('BookTile en fazla 2 duygu etiketi + sayaç ve Kütüphanende rozeti gösterir (320px taşmasız)', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const readingBook = Book(
        id: 'k1',
        title: 'Çok Uzun Başlıklı Bir Edebiyat Eseri Denemesi',
        authors: 'Reşat Nuri Güntekin',
        status: 'reading',
        rating: 5,
        feelings: ['Nostalji', 'Huzur', 'Merak'],
        currentPage: 90,
        pageCount: 180,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Column(
              children: [
                BookTile(readingBook, () {}),
                BookTile(readingBook, () {}, inLibrary: true, heroTag: 'search-k1'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Nostalji'), findsOneWidget);
      expect(find.text('Huzur'), findsOneWidget);
      expect(find.text('Merak'), findsNothing);
      expect(find.text('+1'), findsOneWidget);
      expect(find.text('Kütüphanende'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('LoginScreen 320x568 küçük ekranda slogan ve gizlilik notunu taşmadan gösterir', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: const LoginScreen(),
        ),
      );

      expect(find.text('Okuduğun her kitap, sende bir iz bırakır.'), findsOneWidget);
      expect(find.textContaining('varsayılan olarak yalnızca sana özeldir'), findsOneWidget);
    });
  });
}
