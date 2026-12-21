// Avatar creator demo: `flutter run -t lib/creator_main.dart`.
//
// Uses an in-memory backend that "generates" bundled example faces, so it runs
// without any server. A real app implements AvatarCreatorBackend against its
// own generation API (see the package README).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:voxhelm_avatar/avatar_creator.dart';

void main() => runApp(const CreatorDemoApp());

class CreatorDemoApp extends StatelessWidget {
  const CreatorDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Avatar creator demo',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      darkTheme: ThemeData(
          colorSchemeSeed: Colors.indigo, brightness: Brightness.dark, useMaterial3: true),
      home: const ProfilePage(),
    );
  }
}

/// A host page that owns an avatar and opens the creator to change it.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _backend = DemoBackend();
  String? _avatarUrl;
  String _description = '';

  Future<void> _edit() async {
    final draft = await Navigator.of(context).push<AvatarDraft>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Create avatar')),
          body: AvatarCreator(
            backend: _backend,
            currentAvatarUrl: _avatarUrl,
            initialDescription: _description,
            imageProviderBuilder: demoImage,
            onSaved: (d) => Navigator.of(context).pop(d),
            onCancel: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
    if (draft == null) return;
    setState(() {
      _avatarUrl = draft.avatarUrl ?? draft.previewUrl;
      _description = draft.description;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My assistant')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 64,
              backgroundImage: _avatarUrl == null ? null : demoImage(_avatarUrl!),
              child: _avatarUrl == null ? const Icon(Icons.person, size: 64) : null,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _edit,
              icon: const Icon(Icons.brush),
              label: Text(_avatarUrl == null ? 'Create avatar' : 'Change avatar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Demo URLs are `asset:<path>`; everything else loads from the network.
ImageProvider demoImage(String url) =>
    url.startsWith('asset:') ? AssetImage(url.substring(6)) : NetworkImage(url);

/// An in-memory backend: base after ~2 s, frames after ~4 s more.
class DemoBackend implements AvatarCreatorBackend {
  final _drafts = <String, AvatarDraft>{};
  int _next = 0;

  static const _faces = [
    'asset:assets/heads/flash_woman/sil.png',
  ];

  void _later(Duration d, String id, AvatarDraft Function(AvatarDraft) next) {
    Timer(d, () => _drafts[id] = next(_drafts[id]!));
  }

  @override
  Future<AvatarDraft> createDraft(String description) async {
    final id = 'demo-${_next++}';
    final face = _faces[_next % _faces.length];
    _drafts[id] = AvatarDraft(
        id: id, status: AvatarDraftStatus.generatingBase, description: description, total: 1);
    _later(const Duration(seconds: 2), id, (d) => AvatarDraft(
          id: id, status: AvatarDraftStatus.baseReady, description: description,
          progress: 1, total: 1, previewUrl: face));
    return _drafts[id]!;
  }

  @override
  Future<AvatarDraft> fetchDraft(String draftId) async => _drafts[draftId]!;

  @override
  Future<AvatarDraft> finalizeDraft(String draftId) async {
    final base = _drafts[draftId]!;
    AvatarDraft step(int n) => AvatarDraft(
          id: draftId,
          status: n < 16 ? AvatarDraftStatus.generatingFrames : AvatarDraftStatus.ready,
          description: base.description,
          progress: n,
          total: 16,
          previewUrl: base.previewUrl,
          avatarUrl: n < 16 ? null : base.previewUrl,
        );
    _drafts[draftId] = step(0);
    for (var n = 1; n <= 16; n++) {
      _later(Duration(milliseconds: 250 * n), draftId, (_) => step(n));
    }
    return _drafts[draftId]!;
  }
}
