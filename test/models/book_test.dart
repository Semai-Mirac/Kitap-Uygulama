import 'dart:convert';

import 'package:bir_kitap_bir_ben/models/book.dart';
import 'package:bir_kitap_bir_ben/models/quote.dart';
import 'package:bir_kitap_bir_ben/models/review.dart';
import 'package:bir_kitap_bir_ben/models/social.dart';
import 'package:bir_kitap_bir_ben/services/books_api.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Book.fromVolume birim testleri', () {
    test('HTTP kapak adresini HTTPS yapar ve meta verileri ayrıştırır', () {
      final book = Book.fromVolume({
        'id': 'abc123',
        'volumeInfo': {
          'title': 'Kürk Mantolu Madonna',
          'authors': ['Sabahattin Ali'],
          'pageCount': 160,
          'publishedDate': '1943-05-12',
          'description':
              '<p>Raif Efendi &amp; <b>Maria Puder</b>.<br/>Unutulmaz bir öykü.</p>',
          'imageLinks': {'thumbnail': 'HTTP://books.google.com/x.jpg'},
        },
      });

      expect(book.id, 'abc123');
      expect(book.title, 'Kürk Mantolu Madonna');
      expect(book.authors, 'Sabahattin Ali');
      expect(book.cover, 'https://books.google.com/x.jpg');
      expect(book.pageCount, 160);
      expect(book.publishedYear, '1943');
      expect(
        book.description,
        'Raif Efendi & Maria Puder.\nUnutulmaz bir öykü.',
      );
      expect(book.status, 'read');
      expect(book.visibility, 'private');
    });

    test('thumbnail eksikse smallThumbnail fallback kullanır ve güvenli olmayan şemaları reddeder', () {
      final book = Book.fromVolume({
        'id': 'vol2',
        'volumeInfo': {
          'title': 'İnce Memed',
          'imageLinks': {
            'smallThumbnail': 'http://books.google.com/small.jpg',
          },
        },
      });

      expect(book.cover, 'https://books.google.com/small.jpg');
      expect(Book.normalizeCoverUrl('javascript:alert(1)'), '');
      expect(Book.normalizeCoverUrl('file:///etc/passwd'), '');
      expect(Book.normalizeCoverUrl('ftp://example.com/a.jpg'), '');
    });

    test('eksik alanlarda ve boş id durumunda güvenli varsayılanlar üretir', () {
      final book = Book.fromVolume({'id': '   '});

      expect(book.id.isNotEmpty, isTrue);
      expect(book.title, 'Adsız');
      expect(book.authors, '');
      expect(book.cover, '');
      expect(book.pageCount, isNull);
      expect(book.currentPage, isNull);
      expect(book.publishedDate, isNull);
      expect(book.description, isNull);
    });

    test('BooksApi.parseResponseBytes Türkçe UTF-8 karakterleri bozmadan çözer', () {
      final payload = jsonEncode({
        'items': [
          {
            'id': 'tr_utf8',
            'volumeInfo': {
              'title': 'Çalıkuşu — Ağrı Dağı Efsanesi & Şeker Portakalı',
              'authors': ['Reşat Nuri Güntekin', 'Yaşar Kemal'],
            },
          },
        ],
      });
      final utf8Bytes = utf8.encode(payload);

      final books = BooksApi.parseResponseBytes(utf8Bytes);
      expect(books, hasLength(1));
      expect(
        books.first.title,
        'Çalıkuşu — Ağrı Dağı Efsanesi & Şeker Portakalı',
      );
      expect(books.first.authors, 'Reşat Nuri Güntekin, Yaşar Kemal');
    });

    test('Open Library yedeği Firestore güvenli id, HTTPS kapak ve Türkçe UTF-8 üretir', () {
      final payload = jsonEncode({
        'docs': [
          {
            'key': '/works/OL154312W',
            'title': 'Kürk Mantolu Madonna',
            'author_name': ['Sabahattin Ali'],
            'cover_i': 8231456,
            'first_publish_year': 1943,
            'number_of_pages_median': 160,
          },
        ],
      });

      final books = BooksApi.parseOpenLibraryBytes(utf8.encode(payload));
      expect(books, hasLength(1));
      final b = books.first;
      expect(b.id, 'ol_OL154312W');
      expect(b.id.contains('/'), isFalse);
      expect(b.title, 'Kürk Mantolu Madonna');
      expect(b.authors, 'Sabahattin Ali');
      expect(b.cover, 'https://covers.openlibrary.org/b/id/8231456-M.jpg');
      expect(b.publishedYear, '1943');
      expect(b.pageCount, 160);
    });
  });

  group('Book.fromDoc / fromMap birim testleri', () {
    test('double rating değerini int yapar, 0..5 sınırlar ve Timestamp çözer', () {
      final startedTs = Timestamp.fromDate(DateTime(2026, 3, 10));
      final updatedTs = Timestamp.fromDate(DateTime(2026, 4, 2));

      final book = Book.fromMap('doc_1', {
        'title': 'Saatleri Ayarlama Enstitüsü',
        'authors': 'Ahmet Hamdi Tanpınar',
        'cover': 'http://example.com/cover.jpg',
        'status': 'reading',
        'visibility': 'friends',
        'rating': 4.7, // double rating
        'feelings': ['Hayranlık', null, '  ', 'Merak'],
        'currentPage': 128.0,
        'pageCount': 382,
        'startedAt': startedTs,
        'updatedAt': updatedTs,
      });

      expect(book.id, 'doc_1');
      expect(book.rating, 4);
      expect(book.cover, 'https://example.com/cover.jpg');
      expect(book.status, 'reading');
      expect(book.visibility, 'friends');
      expect(book.feelings, ['Hayranlık', 'Merak']);
      expect(book.currentPage, 128);
      expect(book.pageCount, 382);
      expect(book.startedAt, DateTime(2026, 3, 10));
      expect(book.updatedAt, DateTime(2026, 4, 2));
    });

    test('null veri, aşırı rating, pendingWrites ve geçersiz enumlarda çökmez', () {
      final fromNull = Book.fromMap('empty_doc', null);
      expect(fromNull.id, 'empty_doc');
      expect(fromNull.title, 'Adsız');
      expect(fromNull.rating, 0);
      expect(fromNull.status, 'read');
      expect(fromNull.visibility, 'private');
      expect(fromNull.feelings, isEmpty);
      expect(fromNull.updatedAt, isNull);

      final fromPending = Book.fromMap(
        'pending_doc',
        const {'title': 'Yeni Kitap'},
        hasPendingWrites: true,
      );
      expect(fromPending.updatedAt, isNotNull);

      final fromMalformed = Book.fromMap('bad_doc', const {
        'title': null,
        'rating': 19.5,
        'status': 'invalid_status',
        'visibility': 'everyone_on_earth',
        'feelings': 'liste_degil',
        'pageCount': -20,
        'currentPage': -3,
      });
      expect(fromMalformed.rating, 5);
      expect(fromMalformed.status, 'read');
      expect(fromMalformed.visibility, 'private');
      expect(fromMalformed.feelings, isEmpty);
      expect(fromMalformed.pageCount, isNull);
      expect(fromMalformed.currentPage, isNull);
    });
  });

  group('Tarih ve sıralama mantığı', () {
    test('formatTrDate Türkçe ay adıyla biçimlendirir', () {
      expect(Book.formatTrDate(DateTime(2026, 1, 5)), '5 Ocak 2026');
      expect(Book.formatTrDate(DateTime(2026, 12, 25)), '25 Aralık 2026');
    });

    test('compareByUpdatedDesc yeniden eskiye sıralar ve null tarihleri sona koyar', () {
      final oldBook = Book(
        id: '1',
        title: 'Eski',
        updatedAt: DateTime(2026, 1, 10),
      );
      final newBook = Book(
        id: '2',
        title: 'Yeni',
        updatedAt: DateTime(2026, 11, 20),
      );
      const undatedBook = Book(id: '3', title: 'Tarihsiz');

      final list = [undatedBook, oldBook, newBook]
        ..sort(Book.compareByUpdatedDesc);

      expect(list.map((b) => b.id).toList(), ['2', '1', '3']);
    });

    test('compareByRatingDesc yüksek puanı öne alır, eşitlikte tarihe bakar', () {
      final b1 = Book(
        id: 'a',
        title: 'A',
        rating: 4,
        updatedAt: DateTime(2026, 2, 1),
      );
      final b2 = Book(
        id: 'b',
        title: 'B',
        rating: 5,
        updatedAt: DateTime(2026, 1, 1),
      );
      final b3 = Book(
        id: 'c',
        title: 'C',
        rating: 4,
        updatedAt: DateTime(2026, 5, 1),
      );

      final list = [b1, b2, b3]..sort(Book.compareByRatingDesc);
      expect(list.map((b) => b.id).toList(), ['b', 'c', 'a']);
    });

    test('compareTrText Türkçe alfabe sırasına göre (C < Ç < D, I < İ, Ş, Ü) sıralar', () {
      final titles = [
        'Zeytindağı',
        'Çalıkuşu',
        'Cevdet Bey ve Oğulları',
        'İnce Memed',
        'Işıkla Karanlık',
        'Şeker Portakalı',
        'Saatleri Ayarlama Enstitüsü',
      ]..sort(Book.compareTrText);

      expect(titles, [
        'Cevdet Bey ve Oğulları',
        'Çalıkuşu',
        'Işıkla Karanlık',
        'İnce Memed',
        'Saatleri Ayarlama Enstitüsü',
        'Şeker Portakalı',
        'Zeytindağı',
      ]);
    });
  });

  group('Sosyal, Alıntı ve API yardımcıları', () {
    test('InviteCode rastgele güvenli 8 karakterli kod üretir ve normalize eder', () {
      final c1 = InviteCode.generateRandom();
      final c2 = InviteCode.generateRandom();

      expect(c1.length, 8);
      expect(c2.length, 8);
      expect(InviteCode.isValid(c1), isTrue);
      expect(InviteCode.isValid(c2), isTrue);
      expect(c1, isNot(equals(c2)));
      expect(InviteCode.isValid('0O1I'), isFalse);
      expect(InviteCode.normalize(' k7m4-p9x2 '), 'K7M4P9X2');
    });

    test('Quote.formatCitation ve Review.buildId beklenen çıktıyı üretir', () {
      const q = Quote(
        id: 'q1',
        text: 'İnsan ruhunun ayrı bir mevsimi vardır.',
        page: 84,
      );
      expect(
        q.formatCitation(bookTitle: 'Huzur', authors: 'Ahmet Hamdi Tanpınar'),
        '“İnsan ruhunun ayrı bir mevsimi vardır.”\n— Huzur, Ahmet Hamdi Tanpınar (s. 84)',
      );
      expect(Review.buildId('uid1', 'book9'), 'uid1_book9');
    });

    test('BooksApi.search boş sorguda ağ isteği yapmadan boş liste döndürür', () async {
      final res = await BooksApi.search('   ', startIndex: 20);
      expect(res, isEmpty);
    });
  });
}
