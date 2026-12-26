# Bir Kitap Bir Ben

**Bir Kitap Bir Ben**, okuduğu kitapların kendisinde bıraktığı izleri, duyguları ve altı çizili satırları saklamak isteyen okurlar için geliştirilmiş; gizlilik öncelikli bir **Flutter + Firebase** mobil okuma günlüğü ve inceleme paylaşım uygulamasıdır.

> *"Okuduğun her kitap, sende bir iz bırakır."*

---

## Öne Çıkan Özellikler

- **Üç Raflı Kişisel Kütüphane:** Kitapları *Okuyacağım*, *Okuyorum* ve *Okudum* raflarında takip etme, sayfa ilerlemesi (`%`), başlangıç/bitiş tarihleri ve yıllık okuma özeti (*okunan kitap, toplam sayfa, baskın duygu*).
- **Duygu Etiketleri ve Puanlama:** 1–5 yıldız puanlama ve *Huzur, Hüzün, Merak, Nostalji, Hayranlık, Öfke* duygu filtreleri; Türkçe karakter duyarlı (`Ç, Ğ, I, İ, Ö, Ş, Ü`) arama ve alfabetik sıralama.
- **Altı Çizili Satırlar (Alıntı Arşivi):** Her kitap için sayfa numarasıyla kişisel alıntı kaydetme ve kaynak bilgisiyle edebi biçimde panoya kopyalama/paylaşma.
- **Kesintisiz Kitap Arama:** Google Books API üzerinden arama; anahtarsız kullanımda kota (`HTTP 429/403`) veya geçici servis hatası oluşursa otomatik olarak **Open Library** servisine kesintisiz geçiş ve bellek içi önbellekleme.
- **Gizlilik Öncelikli Sosyal Katman:**
  - Kitap notları, sayfa ilerlemesi ve alıntılar varsayılan olarak **yalnızca kullanıcıya özeldir** (`private`).
  - İsteğe bağlı olarak kitap bazında yalnızca **Arkadaşlar** (`friends`) veya **Herkes** (`public`) görünürlüğüyle inceleme paylaşımı.
  - E-posta adresi paylaşmadan, kriptografik olarak rastgele üretilen **8 karakterli davet kodu** ile karşılıklı arkadaş ekleme.
  - Topluluk kuralları için içerik şikâyet etme (`reports`) ve kullanıcı engelleme (`blocked`) desteği.
- **Tam Hesap ve Veri Silme:** Google Play ve App Store politikalarına uygun şekilde yeniden kimlik doğrulama (`reauthenticate`) sonrası tüm kullanıcı verilerinin (`books`, `quotes`, `reviews`, `friends`, `blocked`, `friendRequests`, `inviteCodes`, `users`) kalıcı olarak temizlenmesi.
- **Önizleme Modu:** Firebase yapılandırması olmadan da arayüzü ve kitap arama deneyimini doğrudan keşfedebilme.

---

## Proje Klasör Yapısı

```text
Kitap-Uygulama/
├── assets/
│   └── branding/                  # Uygulama simgesi ve uyarlanabilir (adaptive) ikon kaynakları
├── lib/
│   ├── main.dart                  # Uygulama giriş noktası, yerelleştirme ve oturum yönlendiricisi
│   ├── firebase_options.example.dart # Klonlayanlar için Firebase yapılandırma şablonu
│   ├── core/
│   │   ├── theme.dart             # Koyu editoryal tema (Cormorant Garamond & Manrope)
│   │   └── error_reporter.dart    # Merkezi Flutter/platform hata yakalayıcı
│   ├── models/
│   │   ├── book.dart              # Kitap modeli, Türkçe sıralama, HTML temizleme ve HTTPS doğrulama
│   │   ├── quote.dart             # Alıntı modeli ve kaynakça biçimlendirici
│   │   ├── review.dart            # Paylaşılan inceleme modeli (özel okuma verilerinden izole)
│   │   └── social.dart            # Güvenli rastgele davet kodu, arkadaş ve engelleme modelleri
│   ├── services/
│   │   ├── auth_service.dart      # Google ile giriş, yeniden doğrulama ve tam hesap silme
│   │   ├── book_repo.dart         # Kişisel kütüphane, alıntılar ve atomik inceleme senkronizasyonu
│   │   ├── books_api.dart         # Google Books + Open Library yedekli arama servisi
│   │   ├── exceptions.dart        # Servis ve kimlik doğrulama istisna sınıfları
│   │   └── social_repo.dart       # Davet kodu, arkadaşlık istekleri, keşfet akışı ve engelleme
│   ├── screens/
│   │   ├── login_screen.dart      # Giriş ve Önizleme Modu karşılama ekranı
│   │   ├── home_screen.dart       # Alt gezinme çubuğu ve bekleyen istek rozeti
│   │   ├── library_screen.dart    # Kütüphanem, yıllık okuma özeti, filtreleme ve sıralama
│   │   ├── search_screen.dart     # Sayfalamalı kitap arama ekranı
│   │   ├── detail_screen.dart     # Kitap detayı, okuma ilerlemesi, notlar ve alıntılar
│   │   ├── discover_screen.dart   # Topluluk ve Arkadaşlar inceleme akışı
│   │   ├── friends_screen.dart    # Davet kodu paylaşımı, gelen/giden istekler ve arkadaş listesi
│   │   └── profile_screen.dart    # Profil özeti, gizlilik bilgisi ve hesap silme yönetimi
│   └── widgets/
│       ├── book_cover.dart        # Güvenli ağ kapak görseli ve yer tutucu bileşeni
│       └── book_tile.dart         # Kitap kartı, duygu rozetleri ve okuma ilerleme çubuğu
├── test/
│   ├── models/book_test.dart      # Model, Türkçe sıralama, davet kodu ve API ayrıştırma testleri
│   └── widgets/screens_test.dart  # Ekran ve bileşen (widget) testleri
├── android/                       # Android platform yapılandırması (`key.properties.example` dahil)
├── ios/                           # iOS platform yapılandırması (`Secrets.xcconfig.example` dahil)
├── firebase.json                  # Firestore kural ve indeks tanım yolu
├── firestore.rules                # Firestore güvenlik ve şema doğrulama kuralları
└── firestore.indexes.json         # Firestore bileşik sorgu indeksleri
```

---

## Kurulum ve Çalıştırma

### Gereksinimler

- **Flutter SDK:** `>= 3.35.0` (Dart `^3.9.0`)
- **Firebase Projesi** *(isteğe bağlı — yalnızca Önizleme Modu için gerekli değildir)*

### 1. Depoyu Klonlayın ve Paketleri Yükleyin

```bash
git clone https://github.com/Semai-Mirac/Kitap-Uygulama.git
cd Kitap-Uygulama
flutter pub get
```

### 2. Firebase Yapılandırması (İki Seçenek)

Güvenlik amacıyla projeye özel Firebase istemci yapılandırmaları (`lib/firebase_options.dart`, `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, `.firebaserc` ve `ios/Flutter/Secrets.xcconfig`) Git deposuna dahil **edilmemiştir**.

#### Seçenek A — Yalnızca Önizleme Modu (Firebase Olmadan Hızlı Çalıştırma)

Şablon dosyayı kopyalayarak uygulamayı hemen derleyip **Önizleme Modu** ile deneyimleyebilirsiniz:

```bash
# macOS / Linux
cp lib/firebase_options.example.dart lib/firebase_options.dart

# Windows (PowerShell)
Copy-Item lib/firebase_options.example.dart lib/firebase_options.dart
```

#### Seçenek B — Tam Firebase Kurulumu (Giriş, Bulut Senkronizasyon ve Sosyal Özellikler)

1. [Firebase Console](https://console.firebase.google.com/) üzerinde yeni bir proje oluşturun.
2. **Authentication** bölümünden **Google** sağlayıcısını etkinleştirin (Android için debug/release SHA-1 parmak izinizi ekleyin).
3. **Cloud Firestore** veritabanını oluşturun.
4. FlutterFire CLI ile istemci dosyalarını üretin:
   ```bash
   flutterfire configure
   ```
5. iOS üzerinde Google ile giriş kullanacaksanız `ios/Flutter/Secrets.xcconfig.example` dosyasını `ios/Flutter/Secrets.xcconfig` adıyla kopyalayıp `GoogleService-Info.plist` içindeki `REVERSED_CLIENT_ID` değerini yazın.
6. Firestore güvenlik kurallarını ve indeksleri yayınlayın:
   ```bash
   firebase deploy --only firestore
   ```

### 3. Uygulamayı Çalıştırın

```bash
# Varsayılan çalıştırma (Google Books kotası dolarsa otomatik Open Library yedeği çalışır)
flutter run

# İsteğe bağlı Google Books API anahtarı ile çalıştırma (kaynak kodda anahtar tutulmaz)
flutter run --dart-define=GOOGLE_BOOKS_KEY=ANAHTARINIZ
```

---

## Güvenlik ve Gizlilik Mimarisi

- **Sıfır Gömülü Anahtar:** API anahtarları (`GOOGLE_BOOKS_KEY`), imzalama dosyaları (`key.properties`, `*.jks`), yerel ortam dosyaları (`.env*`) ve Firebase proje yapılandırmaları kaynak kodda tutulmaz ve `.gitignore` ile korunur.
- **Sıkı Firestore Kuralları (`firestore.rules`):**
  - Tüm koleksiyonlarda izin verilen alan listesi (`keys().hasOnly(...)`), metin uzunluğu sınırları, sayısal aralıklar ve görsel bağlantılarında yalnızca `https://` şeması zorunludur.
  - `/users/{uid}`, `/users/{uid}/books/{bookId}` ve `/quotes/{quoteId}` belgeleri yalnızca sahibine açıktır; kullanıcı profilleri topluca listelenemez ve hiçbir belgede `email` alanı saklanmaz.
  - `/inviteCodes/{code}` koleksiyonunda `list` sorgusu kapalıdır (`allow list: if false`); davet kodları UID'den türetilmez, kriptografik rastgele üretici (`Random.secure()`) ile oluşturulur.
  - Arkadaş ekleme yalnızca bekleyen bir isteğin atomik olarak `pending -> accepted` geçişi yaptığı işlemde ve taraflar arasında engelleme (`blocked`) yoksa gerçekleşebilir; arkadaşlıktan çıkarma veya engelleme durumunda eski istek kayıtları temizlenir.
- **Platform Güvenliği:** Android tarafında şifresiz HTTP trafiği (`usesCleartextTraffic="false"`) ve otomatik cihaz yedeği (`allowBackup="false"`) kapalıdır. Üretim ortamında ayrıca **Firebase App Check** (Play Integrity / DeviceCheck) etkinleştirilmesi önerilir.

---

## Test ve Statik Analiz

```bash
# Statik kod analizi
flutter analyze

# Birim ve widget testleri
flutter test
```
