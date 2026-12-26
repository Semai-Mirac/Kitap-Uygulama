import 'dart:async';

import 'package:bir_kitap_bir_ben/core/theme.dart';
import 'package:bir_kitap_bir_ben/models/book.dart';
import 'package:bir_kitap_bir_ben/models/quote.dart';
import 'package:bir_kitap_bir_ben/screens/detail_screen.dart';
import 'package:bir_kitap_bir_ben/screens/login_screen.dart';
import 'package:bir_kitap_bir_ben/screens/profile_screen.dart';
import 'package:bir_kitap_bir_ben/screens/search_screen.dart';
import 'package:bir_kitap_bir_ben/services/exceptions.dart';
import 'package:bir_kitap_bir_ben/widgets/book_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapWithApp(Widget home) {
  return MaterialApp(
    theme: AppTheme.dark,
    locale: const Locale('tr', 'TR'),
    supportedLocales: const [Locale('tr', 'TR'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
  );
}

void main() {
  group('LoginScreen widget testleri', () {
    testWidgets('giriş sürerken butonu kilitler ve çift tıklamayı engeller', (
      tester,
    ) async {
      final completer = Completer<void>();
      var signInCallCount = 0;

      await tester.pumpWidget(
        _wrapWithApp(
          LoginScreen(
            onSignIn: () {
              signInCallCount++;
              return completer.future;
            },
          ),
        ),
      );

      final buttonFinder = find.byType(FilledButton);
      expect(tester.widget<FilledButton>(buttonFinder).onPressed, isNotNull);

      await tester.tap(buttonFinder);
      await tester.pump();

      // Yüklenme sırasında buton devre dışı (`onPressed == null`) ve spinner görünür olmalı
      expect(tester.widget<FilledButton>(buttonFinder).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // İkinci tıklama ek çağrı üretmemeli
      await tester.tap(buttonFinder, warnIfMissed: false);
      await tester.pump();
      expect(signInCallCount, 1);

      completer.complete();
      await tester.pumpAndSettle();

      expect(tester.widget<FilledButton>(buttonFinder).onPressed, isNotNull);
    });
  });

  group('SearchScreen widget testleri', () {
    testWidgets('boş aramada ağ isteği yapmaz ve başlangıç ekranında kalır', (
      tester,
    ) async {
      var callCount = 0;

      await tester.pumpWidget(
        _wrapWithApp(
          SearchScreen(
            savedIdsStream: Stream<Set<String>>.value(const <String>{}),
            searchBooks: (query, {int startIndex = 0, int maxResults = 20}) async {
              callCount++;
              return const <Book>[];
            },
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      expect(callCount, 0);
      expect(
        find.text('Kitap adı veya yazar yazarak aramaya başla.'),
        findsOneWidget,
      );
    });

    testWidgets('API hatasında hata mesajını ve Tekrar dene butonunu gösterir', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithApp(
          SearchScreen(
            savedIdsStream: Stream<Set<String>>.value(const <String>{}),
            searchBooks: (query, {int startIndex = 0, int maxResults = 20}) async {
              throw const BooksApiException('Sunucu bağlantısı koptu.');
            },
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), 'Sabahattin Ali');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.text('Sunucu bağlantısı koptu.'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);
    });

    testWidgets('yavaş/eski arama yanıtı daha yeni arama sonucunu ezmez', (
      tester,
    ) async {
      final slowCompleter = Completer<List<Book>>();
      final fastCompleter = Completer<List<Book>>();

      await tester.pumpWidget(
        _wrapWithApp(
          SearchScreen(
            savedIdsStream: Stream<Set<String>>.value(const <String>{}),
            searchBooks: (query, {int startIndex = 0, int maxResults = 20}) {
              if (query == 'eski') return slowCompleter.future;
              return fastCompleter.future;
            },
          ),
        ),
      );

      // 1. Önce yavaş isteği başlat
      await tester.enterText(find.byType(TextField), 'eski');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      // 2. Ardından yeni isteği başlat
      await tester.enterText(find.byType(TextField), 'yeni');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      // 3. Yeni istek önce tamamlansın
      fastCompleter.complete(const [
        Book(id: 'new_1', title: 'Yeni Sonuç Kitabı', authors: 'Yazar B'),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Yeni Sonuç Kitabı'), findsOneWidget);

      // 4. Eski/yavaş istek sonradan tamamlansın -> ekranı ezmemeli!
      slowCompleter.complete(const [
        Book(id: 'old_1', title: 'Eski Sonuç Kitabı', authors: 'Yazar A'),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('Yeni Sonuç Kitabı'), findsOneWidget);
      expect(find.text('Eski Sonuç Kitabı'), findsNothing);
    });
  });

  group('DetailScreen widget testleri', () {
    testWidgets('geçersiz status ve visibility değerleriyle çökmeden açılır', (
      tester,
    ) async {
      const invalidBook = Book(
        id: 'b_invalid',
        title: 'Deneme Kitabı',
        status: 'bozuk_durum',
        visibility: 'bilinmeyen_gorunurluk',
      );

      await tester.pumpWidget(
        _wrapWithApp(
          DetailScreen(
            invalidBook,
            quotesStream: Stream<List<Quote>>.value(const <Quote>[]),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Deneme Kitabı'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('seçili yıldıza tekrar dokununca puanı sıfırlar', (
      tester,
    ) async {
      const book = Book(
        id: 'b_star',
        title: 'Yıldız Testi',
        rating: 0,
      );

      await tester.pumpWidget(
        _wrapWithApp(
          DetailScreen(
            book,
            quotesStream: Stream<List<Quote>>.value(const <Quote>[]),
          ),
        ),
      );
      await tester.pump();

      // Başlangıçta 5 boş yıldız olmalı
      expect(find.byIcon(Icons.star), findsNothing);
      expect(find.byIcon(Icons.star_border), findsNWidgets(5));

      // 4. yıldıza dokun -> puan 4 olmalı
      final fourthStar = find.byTooltip('4 yıldız');
      await tester.ensureVisible(fourthStar);
      await tester.tap(fourthStar);
      await tester.pump();

      expect(find.byIcon(Icons.star), findsNWidgets(4));
      expect(find.byIcon(Icons.star_border), findsNWidgets(1));

      // Seçili 4. yıldıza (artık tooltip 'Puanı kaldır') tekrar dokun -> puan 0 olmalı
      final clearStar = find.byTooltip('Puanı kaldır');
      await tester.tap(clearStar);
      await tester.pump();

      expect(find.byIcon(Icons.star), findsNothing);
      expect(find.byIcon(Icons.star_border), findsNWidgets(5));
    });

    testWidgets('kaydetme sürerken ekran dispose edilse bile hata fırlatmaz', (
      tester,
    ) async {
      final saveCompleter = Completer<void>();
      const book = Book(id: 'b_dispose', title: 'Dispose Testi');

      await tester.pumpWidget(
        _wrapWithApp(
          DetailScreen(
            book,
            quotesStream: Stream<List<Quote>>.value(const <Quote>[]),
            onSave: (_, _) => saveCompleter.future,
          ),
        ),
      );
      await tester.pump();

      // ListView'da alt kısımdaki not alanı ve kaydet butonunu görünür kıl
      final saveBtn = find.text('Kütüphaneme kaydet');
      await tester.scrollUntilVisible(
        saveBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'Test yorumu');
      await tester.pump();

      await tester.tap(saveBtn);
      await tester.pump();

      // İşlem tamamlanmadan ekranı ağaçtan kaldır (dispose)
      await tester.pumpWidget(_wrapWithApp(const SizedBox.shrink()));
      await tester.pump();

      // Asenkron kaydetmeyi şimdi tamamla -> mounted kontrolü sayesinde hata olmamalı
      saveCompleter.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('ProfileScreen (Hesap silme) ve küçük ekran testleri', () {
    testWidgets('Hesabımı sil diyalogu onay kutusu işaretlenince silme akışını çalıştırır', (
      tester,
    ) async {
      var deleteCalled = false;

      await tester.pumpWidget(
        _wrapWithApp(
          ProfileScreen(
            onDeleteAccount: () async {
              deleteCalled = true;
            },
          ),
        ),
      );

      final openDialogBtn = find.text('Hesabımı sil');
      await tester.scrollUntilVisible(
        openDialogBtn,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(openDialogBtn);
      await tester.pumpAndSettle();

      expect(find.text('Hesabımı kalıcı olarak sil'), findsOneWidget);

      // Onay kutusu işaretlenmeden diyalogdaki FilledButton devre dışı olmalı
      final confirmBtn = find.widgetWithText(FilledButton, 'Hesabımı sil');
      expect(tester.widget<FilledButton>(confirmBtn).onPressed, isNull);

      // Onay kutusunu işaretle
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      expect(tester.widget<FilledButton>(confirmBtn).onPressed, isNotNull);

      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(deleteCalled, isTrue);
    });

    testWidgets('BookTile 320px dar ekranda taşmadan duygu ve ilerleme gösterir', (
      tester,
    ) async {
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
        _wrapWithApp(
          Scaffold(
            body: Column(
              children: [
                BookTile(readingBook, () {}),
                BookTile(
                  readingBook,
                  () {},
                  inLibrary: true,
                  heroTag: 'search-k1',
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Nostalji'), findsOneWidget);
      expect(find.text('Huzur'), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
      expect(find.text('Kütüphanende'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
