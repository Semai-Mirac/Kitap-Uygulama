import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

class Book {
  final String id, title, authors, cover, status, visibility, comment;
  final int rating;
  final List<String> feelings;
  const Book({required this.id, required this.title, this.authors = '', this.cover = '',
      this.status = 'read', this.visibility = 'private', this.comment = '',
      this.rating = 0, this.feelings = const []});

  factory Book.fromVolume(Map<String, dynamic> v) {
    final i = (v['volumeInfo'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final img = (i['imageLinks']?['thumbnail'] ?? '') as String;
    return Book(
      id: v['id'], title: i['title'] ?? 'Adsız',
      authors: ((i['authors'] ?? []) as List).join(', '),
      cover: img.replaceFirst('http://', 'https://'));
  }

  factory Book.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Book(id: d.id, title: m['title'] ?? '', authors: m['authors'] ?? '',
        cover: m['cover'] ?? '', status: m['status'] ?? 'read',
        visibility: m['visibility'] ?? 'private', comment: m['comment'] ?? '',
        rating: m['rating'] ?? 0, feelings: List<String>.from(m['feelings'] ?? []));
  }
}

class Auth {
  static Future<void> signIn() async {
    final g = await GoogleSignIn().signIn();
    if (g == null) return;
    final t = await g.authentication;
    final cred = GoogleAuthProvider.credential(accessToken: t.accessToken, idToken: t.idToken);
    final u = (await FirebaseAuth.instance.signInWithCredential(cred)).user!;
    await FirebaseFirestore.instance.collection('users').doc(u.uid)
        .set({'name': u.displayName, 'photo': u.photoURL}, SetOptions(merge: true));
  }

  static Future<void> signOut() async {
    await GoogleSignIn().signOut();
    await FirebaseAuth.instance.signOut();
  }
}

class BooksApi {
  static Future<List<Book>> search(String q) async {
    final uri = Uri.https('www.googleapis.com', '/books/v1/volumes',
        {'q': q, 'maxResults': '20', 'printType': 'books'});
    final r = await http.get(uri);
    if (r.statusCode != 200) return [];
    final items = (jsonDecode(r.body)['items'] ?? []) as List;
    return items.map((e) => Book.fromVolume(e)).toList();
  }
}

class Repo {
  static CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance
      .collection('users/${FirebaseAuth.instance.currentUser!.uid}/books');

  static Stream<List<Book>> watch(String status) => _col
      .where('status', isEqualTo: status)
      .snapshots()
      .map((s) => s.docs.map(Book.fromDoc).toList());

  static Future<void> save(Book b, Map<String, dynamic> data) => _col.doc(b.id).set({
        'title': b.title, 'authors': b.authors, 'cover': b.cover,
        ...data, 'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
}
