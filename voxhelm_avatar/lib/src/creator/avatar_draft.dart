import 'package:flutter/foundation.dart';

/// Where a generated avatar is in the creator's two-step pipeline:
/// describe -> base portrait -> (approve) -> the remaining lip-sync frames.
enum AvatarDraftStatus {
  /// The base portrait is being generated from the description.
  generatingBase,

  /// The base portrait is ready to review ([AvatarDraft.previewUrl]).
  baseReady,

  /// The base was approved; the other frames are being generated.
  generatingFrames,

  /// Every frame exists; [AvatarDraft.avatarUrl] is the finished avatar.
  ready,

  /// Generation failed; [AvatarDraft.errorMessage] says why.
  failed,
}

/// One avatar being made by an [AvatarCreatorBackend].
///
/// Immutable; the backend returns a fresh value on every call.
@immutable
class AvatarDraft {
  const AvatarDraft({
    required this.id,
    required this.status,
    this.description = '',
    this.progress = 0,
    this.total = 0,
    this.previewUrl,
    this.avatarUrl,
    this.errorMessage,
  });

  /// The backend's id for this draft.
  final String id;

  final AvatarDraftStatus status;

  /// The description the avatar was generated from.
  final String description;

  /// Frames finished in the current step, out of [total] (0 when unknown).
  final int progress;
  final int total;

  /// URL of the base portrait, once [status] is [AvatarDraftStatus.baseReady]
  /// or later.
  final String? previewUrl;

  /// URL of the finished avatar's resting frame (`sil.png`; the other frames
  /// sit beside it), once [status] is [AvatarDraftStatus.ready].
  final String? avatarUrl;

  /// A message to show the user when [status] is [AvatarDraftStatus.failed].
  final String? errorMessage;

  /// Whether the backend is still working on this draft.
  bool get isGenerating =>
      status == AvatarDraftStatus.generatingBase ||
      status == AvatarDraftStatus.generatingFrames;

  /// Parses the status names used on the wire (`generating_base`,
  /// `base_ready`, `generating_frames`, `ready`, `failed`). Unknown names
  /// read as [AvatarDraftStatus.failed].
  static AvatarDraftStatus parseStatus(String? name) {
    switch (name) {
      case 'generating_base':
        return AvatarDraftStatus.generatingBase;
      case 'base_ready':
        return AvatarDraftStatus.baseReady;
      case 'generating_frames':
        return AvatarDraftStatus.generatingFrames;
      case 'ready':
        return AvatarDraftStatus.ready;
      default:
        return AvatarDraftStatus.failed;
    }
  }

  /// Builds a draft from a JSON map with the fields `draft_id`, `status`,
  /// `description`, `progress`, `total`, `preview_url`, `avatar_url` and
  /// `error`. Convenience for HTTP backends that use those names.
  factory AvatarDraft.fromJson(Map<String, dynamic> json) => AvatarDraft(
        id: json['draft_id'] as String,
        status: parseStatus(json['status'] as String?),
        description: (json['description'] as String?) ?? '',
        progress: (json['progress'] as num?)?.toInt() ?? 0,
        total: (json['total'] as num?)?.toInt() ?? 0,
        previewUrl: json['preview_url'] as String?,
        avatarUrl: json['avatar_url'] as String?,
        errorMessage: json['error'] as String?,
      );

  @override
  String toString() =>
      'AvatarDraft($id, $status, $progress/$total, preview=$previewUrl, avatar=$avatarUrl)';
}

/// What the host app implements to generate and store avatars.
///
/// The creator never talks to a server itself. A backend typically wraps an
/// HTTP API (start a job, poll it, approve it) but can be anything, including
/// a local fake for tests and demos.
abstract class AvatarCreatorBackend {
  /// Starts generating a base portrait for [description]. Returns quickly with
  /// a draft that is usually [AvatarDraftStatus.generatingBase].
  Future<AvatarDraft> createDraft(String description);

  /// The latest state of a draft. Called every poll interval while the draft
  /// is generating.
  Future<AvatarDraft> fetchDraft(String draftId);

  /// Called when the user approves the base portrait: make the full avatar
  /// and save it wherever the host keeps avatars.
  ///
  /// Return a draft that is [AvatarDraftStatus.generatingFrames] (the creator
  /// keeps polling until it is ready), [AvatarDraftStatus.ready] (done), or
  /// still [AvatarDraftStatus.baseReady] if the host will finish it later
  /// (for example once the thing that owns the avatar has been created).
  Future<AvatarDraft> finalizeDraft(String draftId);
}

/// Throw from an [AvatarCreatorBackend] method to show [message] to the user
/// as is. Any other error shows a generic message.
class AvatarCreatorException implements Exception {
  const AvatarCreatorException(this.message);
  final String message;

  @override
  String toString() => 'AvatarCreatorException: $message';
}
