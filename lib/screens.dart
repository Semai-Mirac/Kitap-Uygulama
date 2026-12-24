import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'services.dart';

const gold = Color(0xFFC9A45C), panel = Color(0xFF1B261D), muted = Color(0xFFA3AE98);
const ink = Color(0xFF121A14);
TextStyle serif(double s) => GoogleFonts.cormorantGaramond(fontSize: s, fontWeight: FontWeight.w600);

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const Spacer(),
              Text('Bir Kitap\nBir Ben', textAlign: TextAlign.center, style: serif(46).copyWith(height: 1.05)),
              const SizedBox(height: 16),
              const Text('Okuduğun her kitap, sende bir iz bırakır.', style: TextStyle(color: muted)),
              const Spacer(),
              SizedBox(
                width: double.infinity, height: 56,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink),
                  onPressed: Auth.signIn, child: const Text('Google ile devam et')),
              ),
            ]),
          ),
        ),
      );
}

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text('Kütüphanem', style: serif(30)),
            actions: [IconButton(icon: const Icon(Icons.logout), tooltip: 'Çıkış', onPressed: Auth.signOut)],
            bottom: const TabBar(indicatorColor: gold, tabs: [Tab(text: 'Okudum'), Tab(text: 'Okuyorum')]),
          ),
          body: const TabBarView(children: [_Shelf('read'), _Shelf('reading')]),
          floatingActionButton: Builder(
            builder: (c) => FloatingActionButton(
              backgroundColor: gold, foregroundColor: ink,
              onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const SearchScreen())),
              child: const Icon(Icons.add)),
          ),
        ),
      );
}

class _Shelf extends StatelessWidget {
  final String status;
  const _Shelf(this.status);
  @override
  Widget build(BuildContext context) => StreamBuilder<List<Book>>(
        stream: Repo.watch(status),
        builder: (c, s) {
          final l = s.data ?? [];
          if (l.isEmpty) return const Center(child: Text('Henüz kitap yok', style: TextStyle(color: muted)));
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [for (final b in l) BookTile(b, () => Navigator.push(c, MaterialPageRoute(builder: (_) => DetailScreen(b))))],
          );
        },
      );
}

class BookTile extends StatelessWidget {
  final Book b;
  final VoidCallback onTap;
  const BookTile(this.b, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Card(
        color: panel,
        child: ListTile(
          onTap: onTap,
          leading: b.cover.isEmpty ? const Icon(Icons.menu_book, color: gold) : Image.network(b.cover, width: 40, fit: BoxFit.cover),
          title: Text(b.title, style: serif(20)),
          subtitle: Text(b.authors, style: const TextStyle(color: muted)),
          trailing: b.rating > 0 ? Text('★' * b.rating, style: const TextStyle(color: gold)) : null,
        ),
      );
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchState();
}

class _SearchState extends State<SearchScreen> {
  List<Book> results = [];
  bool loading = false;

  Future<void> _go(String q) async {
    setState(() => loading = true);
    final r = await BooksApi.search(q);
    setState(() { results = r; loading = false; });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: TextField(
            autofocus: true, onSubmitted: _go,
            decoration: const InputDecoration(hintText: 'Kitap veya yazar ara', border: InputBorder.none)),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                for (final b in results)
                  BookTile(b, () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(b)))),
              ]),
      );
}

class DetailScreen extends StatefulWidget {
  final Book book;
  const DetailScreen(this.book, {super.key});
  @override
  State<DetailScreen> createState() => _DetailState();
}

class _DetailState extends State<DetailScreen> {
  static const moods = ['Huzur', 'Hüzün', 'Merak', 'Nostalji', 'Hayranlık', 'Öfke'];
  late String status = widget.book.status, vis = widget.book.visibility;
  late int rating = widget.book.rating;
  late Set<String> feelings = {...widget.book.feelings};
  late final note = TextEditingController(text: widget.book.comment);

  Future<void> _save() async {
    await Repo.save(widget.book, {
      'status': status, 'visibility': vis, 'rating': rating,
      'feelings': feelings.toList(), 'comment': note.text.trim(),
    });
    if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(b.title, style: serif(30)),
        Text(b.authors, style: const TextStyle(color: muted)),
        const SizedBox(height: 20),
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'read', label: Text('Okudum')), ButtonSegment(value: 'reading', label: Text('Okuyorum'))],
          selected: {status}, onSelectionChanged: (s) => setState(() => status = s.first)),
        const SizedBox(height: 16),
        Row(children: [
          for (var i = 1; i <= 5; i++)
            IconButton(
              tooltip: '$i yıldız', onPressed: () => setState(() => rating = i),
              icon: Icon(i <= rating ? Icons.star : Icons.star_border, color: gold, size: 32)),
        ]),
        const Text('Neler hissettirdi?', style: TextStyle(color: muted)),
        Wrap(spacing: 8, children: [
          for (final m in moods)
            FilterChip(
              label: Text(m), selected: feelings.contains(m),
              onSelected: (v) => setState(() => v ? feelings.add(m) : feelings.remove(m))),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: note, maxLines: 5,
          decoration: const InputDecoration(hintText: 'Bu kitap sana neler hissettirdi?', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        const Text('Bu yorumu kim görebilsin?', style: TextStyle(color: muted)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'private', label: Text('Özel')),
            ButtonSegment(value: 'friends', label: Text('Arkadaşlar')),
            ButtonSegment(value: 'public', label: Text('Herkes')),
          ],
          selected: {vis}, onSelectionChanged: (s) => setState(() => vis = s.first)),
        const SizedBox(height: 24),
        SizedBox(
          height: 56,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink),
            onPressed: _save, child: const Text('Kütüphaneme kaydet')),
        ),
      ]),
    );
  }
}
