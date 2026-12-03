import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(); // run `flutterfire configure` first
  runApp(const LoopApp());
}

class LoopApp extends StatelessWidget {
  const LoopApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'HK Vibes',
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFFFF8A3D), brightness: Brightness.dark),
        ),
        home: StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (_, s) => s.data == null ? const AuthPage() : const FeedPage(),
        ),
      );
}

// ---------- Sign in / create account ----------
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final email = TextEditingController(), pass = TextEditingController();
  String? error;
  bool busy = false;

  Future<void> go(bool create) async {
    setState(() { busy = true; error = null; });
    try {
      final a = FirebaseAuth.instance;
      if (create) {
        await a.createUserWithEmailAndPassword(email: email.text.trim(), password: pass.text);
      } else {
        await a.signInWithEmailAndPassword(email: email.text.trim(), password: pass.text);
      }
    } on FirebaseAuthException catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const Text('HK Vibes', style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800)),
              const SizedBox(height: 24),
              TextField(controller: email, keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email')),
              TextField(controller: pass, obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password (6+ characters)')),
              if (error != null)
                Padding(padding: const EdgeInsets.only(top: 12),
                    child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
              const SizedBox(height: 20),
              FilledButton(onPressed: busy ? null : () => go(true), child: const Text('Create account')),
              TextButton(onPressed: busy ? null : () => go(false), child: const Text('Sign in')),
              const SizedBox(height: 8),
              const Text('By continuing you accept the Terms and Privacy Policy.',
                  style: TextStyle(fontSize: 12, color: Colors.white54)),
            ]),
          ),
        ),
      );
}

// ---------- Feed ----------
class FeedPage extends StatefulWidget {
  const FeedPage({super.key});
  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> {
  int page = 0;
  bool uploading = false;

  void snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> upload() async {
    final file = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 3));
    if (file == null || !mounted) return;
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Add a caption'),
        content: TextField(controller: c, maxLength: 140),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Post')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => uploading = true);
    try {
      final u = FirebaseAuth.instance.currentUser!;
      final ref = FirebaseStorage.instance.ref('videos/${u.uid}/${DateTime.now().millisecondsSinceEpoch}.mp4');
      await ref.putFile(File(file.path), SettableMetadata(contentType: 'video/mp4'));
      await FirebaseFirestore.instance.collection('videos').add({
        'url': await ref.getDownloadURL(),
        'caption': c.text.trim(),
        'uid': u.uid,
        'author': (u.email ?? 'user').split('@').first,
        'likes': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });
      snack('Posted');
    } catch (e) {
      snack('Upload failed. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> deleteAccount() async {
    try {
      await FirebaseAuth.instance.currentUser!.delete();
    } on FirebaseAuthException {
      snack('For security, sign out, sign in again, then delete your account.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text('Loop', style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            PopupMenuButton<String>(
              onSelected: (v) => v == 'out' ? FirebaseAuth.instance.signOut() : deleteAccount(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'out', child: Text('Sign out')),
                PopupMenuItem(value: 'del', child: Text('Delete my account')),
              ],
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: uploading ? null : upload,
          icon: uploading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add),
          label: Text(uploading ? 'Uploading…' : 'Upload'),
        ),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('videos').orderBy('createdAt', descending: true).limit(50).snapshots(),
          builder: (_, s) {
            final docs = s.data?.docs ?? [];
            if (s.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (docs.isEmpty) {
              return const Center(child: Text('No videos yet. Tap Upload to post the first one.'));
            }
            return PageView.builder(
              scrollDirection: Axis.vertical,
              itemCount: docs.length,
              onPageChanged: (i) => setState(() => page = i),
              itemBuilder: (_, i) => VideoItem(key: ValueKey(docs[i].id), doc: docs[i], active: i == page),
            );
          },
        ),
      );
}

class VideoItem extends StatefulWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final bool active;
  const VideoItem({super.key, required this.doc, required this.active});
  @override
  State<VideoItem> createState() => _VideoItemState();
}

class _VideoItemState extends State<VideoItem> {
  late final VideoPlayerController vc;
  bool ready = false, liked = false;
  String get uid => FirebaseAuth.instance.currentUser!.uid;
  DocumentReference<Map<String, dynamic>> get likeRef => widget.doc.reference.collection('likes').doc(uid);

  @override
  void initState() {
    super.initState();
    vc = VideoPlayerController.networkUrl(Uri.parse(widget.doc['url']))
      ..setLooping(true)
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => ready = true);
        if (widget.active) vc.play();
      });
    likeRef.get().then((d) { if (mounted) setState(() => liked = d.exists); });
  }

  @override
  void didUpdateWidget(VideoItem old) {
    super.didUpdateWidget(old);
    if (!ready) return;
    widget.active ? vc.play() : vc.pause();
  }

  @override
  void dispose() { vc.dispose(); super.dispose(); }

  Future<void> toggleLike() async {
    final on = !liked;
    setState(() => liked = on);
    on ? await likeRef.set({'at': FieldValue.serverTimestamp()}) : await likeRef.delete();
    await widget.doc.reference.update({'likes': FieldValue.increment(on ? 1 : -1)});
  }

  Future<void> report() async {
    await FirebaseFirestore.instance.collection('reports').add({
      'videoId': widget.doc.id, 'by': uid, 'at': FieldValue.serverTimestamp(),
    });
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thanks. We will review this video.')));
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.doc.data();
    return GestureDetector(
      onTap: () => vc.value.isPlaying ? vc.pause() : vc.play(),
      child: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Colors.black),
        if (ready)
          FittedBox(fit: BoxFit.cover,
              child: SizedBox(width: vc.value.size.width, height: vc.value.size.height, child: VideoPlayer(vc))),
        const DecoratedBox(decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black87]))),
        Positioned(left: 16, right: 90, bottom: 40,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('@${d['author']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(height: 6),
              Text(d['caption'] ?? ''),
            ])),
        Positioned(right: 8, bottom: 90,
            child: Column(children: [
              IconButton(iconSize: 34, onPressed: toggleLike,
                  icon: Icon(Icons.favorite, color: liked ? const Color(0xFFFF8A3D) : Colors.white)),
              Text('${d['likes'] ?? 0}'),
              const SizedBox(height: 12),
              IconButton(onPressed: report, icon: const Icon(Icons.flag_outlined), tooltip: 'Report'),
            ])),
      ]),
    );
  }
}
