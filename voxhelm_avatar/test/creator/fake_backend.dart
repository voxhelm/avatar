import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:voxhelm_avatar/avatar_creator.dart';

/// Scripted backend: each draft walks through the statuses it is given.
class FakeBackend implements AvatarCreatorBackend {
  FakeBackend({this.basePolls = 1, this.framePolls = 2, this.deferFinalize = false});

  /// Polls before the base / frames are ready.
  int basePolls;
  int framePolls;
  bool deferFinalize;

  Object? createError;
  Object? finalizeError;
  Object? fetchError;
  String? baseFailure; // fail the base with this message
  final calls = <String>[];
  final _polls = <String, int>{};
  final _approved = <String>{};
  int _next = 0;

  AvatarDraft _draft(String id, AvatarDraftStatus status,
          {int progress = 0, int total = 0}) =>
      AvatarDraft(
        id: id,
        status: status,
        progress: progress,
        total: total,
        previewUrl: status == AvatarDraftStatus.generatingBase ? null : 'https://img.test/$id/sil.png',
        avatarUrl: status == AvatarDraftStatus.ready ? 'https://img.test/$id/sil.png' : null,
        errorMessage: status == AvatarDraftStatus.failed ? baseFailure : null,
      );

  @override
  Future<AvatarDraft> createDraft(String description) async {
    calls.add('create:$description');
    if (createError != null) throw createError!;
    final id = 'd${_next++}';
    _polls[id] = 0;
    return _draft(id, AvatarDraftStatus.generatingBase, total: 1);
  }

  @override
  Future<AvatarDraft> fetchDraft(String draftId) async {
    calls.add('fetch:$draftId');
    if (fetchError != null) throw fetchError!;
    final n = _polls[draftId] = (_polls[draftId] ?? 0) + 1;
    if (!_approved.contains(draftId)) {
      if (n < basePolls) return _draft(draftId, AvatarDraftStatus.generatingBase, total: 1);
      if (baseFailure != null) return _draft(draftId, AvatarDraftStatus.failed);
      return _draft(draftId, AvatarDraftStatus.baseReady, progress: 1, total: 1);
    }
    if (n < framePolls) {
      return _draft(draftId, AvatarDraftStatus.generatingFrames, progress: n * 4, total: 16);
    }
    return _draft(draftId, AvatarDraftStatus.ready, progress: 16, total: 16);
  }

  @override
  Future<AvatarDraft> finalizeDraft(String draftId) async {
    calls.add('finalize:$draftId');
    if (finalizeError != null) throw finalizeError!;
    if (deferFinalize) return _draft(draftId, AvatarDraftStatus.baseReady, progress: 1, total: 1);
    _approved.add(draftId);
    _polls[draftId] = 0;
    return _draft(draftId, AvatarDraftStatus.generatingFrames, total: 16);
  }
}

// 1x1 transparent PNG so widget tests never touch the network.
final transparentPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class TaggedImage extends MemoryImage {
  TaggedImage(this.url) : super(transparentPng);
  final String url;
}
