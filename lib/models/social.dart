import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

/// E-posta paylaşmadan arkadaş eklemek için 8 karakterli, karışıklık içermeyen davet kodu üretici.
class InviteCode {
  const InviteCode._();

  // Karıştırılan 0/O ve 1/I karakterleri hariç tutulmuştur (32 karakterli alfabe).
  static const String _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final RegExp _validPattern =
      RegExp(r'^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6,16}$');

  /// Kriptografik olarak güvenli, UID'den tahmin edilemeyen 8 karakterli rastgele davet kodu üretir.
  static String generateRandom({int length = 8, Random? random}) {
    final safeLen = length.clamp(6, 16);
    Random rng;
    try {
      rng = random ?? Random.secure();
    } on UnsupportedError {
      rng = Random();
    }
    final buffer = StringBuffer();
    for (var i = 0; i < safeLen; i++) {
      buffer.write(_alphabet[rng.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }

  /// Normalize edilmiş kodun geçerli biçimde olup olmadığını doğrular.
  static bool isValid(String code) => _validPattern.hasMatch(code);

  /// Eski kayıtlarla geriye dönük temizlik uyumluluğu için UID tabanlı eski kod hesabı.
  /// Yeni profillerde UID sızıntısını önlemek için `generateRandom()` kullanılır.
  static String legacyForUid(String uid) {
    final bytes = utf8.encode('bir_kitap_bir_ben:$uid');
    var h1 = 0x811c9dc5;
    var h2 = 0x01000193;
    for (var i = 0; i < bytes.length; i++) {
      h1 ^= bytes[i];
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 ^= (bytes[i] + i) & 0xFF;
      h2 = (h2 * 0x85ebca6b) & 0xFFFFFFFF;
    }

    final buffer = StringBuffer();
    var acc1 = h1;
    var acc2 = h2;
    for (var i = 0; i < 8; i++) {
      final index = ((i.isEven ? acc1 : acc2) & 0x1F);
      buffer.write(_alphabet[index]);
      if (i.isEven) {
        acc1 = (acc1 >> 5) ^ (acc2 & 0x1F);
      } else {
        acc2 = (acc2 >> 5) ^ (acc1 & 0x1F);
      }
    }
    return buffer.toString();
  }

  /// Kullanıcının girdiği kodu boşluk/tirelerden arındırıp büyük harfe çevirir.
  static String normalize(String raw) {
    return raw
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\-_]'), '');
  }
}

class FriendProfile {
  final String uid;
  final String name;
  final String photo;
  final DateTime? createdAt;

  const FriendProfile({
    required this.uid,
    required this.name,
    this.photo = '',
    this.createdAt,
  });

  factory FriendProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    final rawName = (m['name']?.toString() ?? '').trim();
    final rawDate = m['createdAt'];
    DateTime? createdAt;
    if (rawDate is Timestamp) {
      createdAt = rawDate.toDate();
    } else if (rawDate is DateTime) {
      createdAt = rawDate;
    }

    return FriendProfile(
      uid: (m['uid']?.toString() ?? doc.id).trim(),
      name: rawName.isEmpty ? 'Okur' : rawName,
      photo: (m['photo']?.toString() ?? '').trim(),
      createdAt: createdAt,
    );
  }
}

class FriendRequest {
  final String id;
  final String fromUid;
  final String toUid;
  final String fromName;
  final String fromPhoto;
  final String toName;
  final String toPhoto;
  final String status;
  final DateTime? updatedAt;

  const FriendRequest({
    required this.id,
    required this.fromUid,
    required this.toUid,
    required this.fromName,
    this.fromPhoto = '',
    required this.toName,
    this.toPhoto = '',
    this.status = 'pending',
    this.updatedAt,
  });

  factory FriendRequest.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    final rawFromName = (m['fromName']?.toString() ?? '').trim();
    final rawToName = (m['toName']?.toString() ?? '').trim();
    final rawDate = m['updatedAt'] ?? m['createdAt'];
    DateTime? updatedAt;
    if (rawDate is Timestamp) {
      updatedAt = rawDate.toDate();
    } else if (rawDate is DateTime) {
      updatedAt = rawDate;
    }

    return FriendRequest(
      id: doc.id,
      fromUid: (m['fromUid']?.toString() ?? '').trim(),
      toUid: (m['toUid']?.toString() ?? '').trim(),
      fromName: rawFromName.isEmpty ? 'Okur' : rawFromName,
      fromPhoto: (m['fromPhoto']?.toString() ?? '').trim(),
      toName: rawToName.isEmpty ? 'Okur' : rawToName,
      toPhoto: (m['toPhoto']?.toString() ?? '').trim(),
      status: (m['status']?.toString() ?? 'pending').trim(),
      updatedAt: updatedAt,
    );
  }
}

class BlockedUser {
  final String uid;
  final String name;

  const BlockedUser({
    required this.uid,
    required this.name,
  });

  factory BlockedUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    final rawName = (m['name']?.toString() ?? '').trim();
    return BlockedUser(
      uid: (m['blockedUid']?.toString() ?? doc.id).trim(),
      name: rawName.isEmpty ? 'Kullanıcı' : rawName,
    );
  }
}
