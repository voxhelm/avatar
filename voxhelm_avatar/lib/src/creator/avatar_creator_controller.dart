import 'dart:async';

import 'package:flutter/foundation.dart';

import 'avatar_draft.dart';

/// The steps of the creator, as the user sees them.
enum AvatarCreatorPhase {
  /// Writing a description (also where the user lands after an error).
  describing,

  /// Waiting for the base portrait.
  generatingBase,

  /// Looking at the base portrait: approve it or try again.
  reviewing,

  /// Approved; waiting for the remaining frames.
  generatingFrames,

  /// Finished: [AvatarCreatorController.draft] is the result.
  done,
}

/// The creator's state machine, without any UI.
///
/// [AvatarCreator] drives one of these; use it directly to build a different
/// UI on the same flow. All backend calls go through [backend]; while a draft
/// is generating the controller polls [AvatarCreatorBackend.fetchDraft] every
/// [pollInterval] until it settles, fails, or [timeout] passes.
class AvatarCreatorController extends ChangeNotifier {
  AvatarCreatorController({
    required this.backend,
    this.pollInterval = const Duration(seconds: 2),
    this.timeout = const Duration(minutes: 5),
    String initialDescription = '',
  }) : description = initialDescription;

  final AvatarCreatorBackend backend;
  final Duration pollInterval;
  final Duration timeout;

  /// Message shown when a backend call fails with something other than an
  /// [AvatarCreatorException].
  static const genericError =
      'Something went wrong. Check your connection and try again.';
  static const timeoutError =
      'This is taking longer than expected. Please try again.';

  /// Consecutive failed polls tolerated before giving up.
  static const maxPollFailures = 3;

  AvatarCreatorPhase _phase = AvatarCreatorPhase.describing;
  AvatarDraft? _draft;
  String? _error;
  bool _busy = false;
  bool _disposed = false;
  int _run = 0; // bumps to cancel an in-flight poll loop

  /// The last description generated from (kept across retries).
  String description;

  AvatarCreatorPhase get phase => _phase;

  /// The current draft, once one has been started.
  AvatarDraft? get draft => _draft;

  /// A message for the user after a failure; cleared by the next action.
  String? get error => _error;

  /// True while a backend call started by the user is in flight.
  bool get busy => _busy;

  /// Starts a new base portrait from [text].
  Future<void> generate(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _busy) return;
    description = trimmed;
    final run = ++_run;
    _set(phase: AvatarCreatorPhase.generatingBase, error: null, busy: true);
    try {
      final d = await backend.createDraft(trimmed);
      if (run != _run || _disposed) return;
      _busy = false;
      await _settle(d, run);
    } catch (e) {
      if (run != _run || _disposed) return;
      _fail(_message(e), AvatarCreatorPhase.describing);
    }
  }

  /// Approves the base portrait and asks the backend to finish the avatar.
  Future<void> approve() async {
    final current = _draft;
    if (current == null || _phase != AvatarCreatorPhase.reviewing || _busy) {
      return;
    }
    final run = ++_run;
    _set(phase: AvatarCreatorPhase.generatingFrames, error: null, busy: true);
    try {
      final d = await backend.finalizeDraft(current.id);
      if (run != _run || _disposed) return;
      _busy = false;
      if (d.status == AvatarDraftStatus.baseReady) {
        // The host finishes it later; nothing more to wait for here.
        _set(phase: AvatarCreatorPhase.done, draft: d);
        return;
      }
      await _settle(d, run);
    } catch (e) {
      if (run != _run || _disposed) return;
      _fail(_message(e), AvatarCreatorPhase.reviewing);
    }
  }

  /// Back to the description, keeping it, to try a different look.
  void startOver() {
    _run++;
    _set(phase: AvatarCreatorPhase.describing, error: null, busy: false);
  }

  /// Stops polling (e.g. when the user leaves while frames are still being
  /// made and the host carries on in the background).
  void stopPolling() => _run++;

  Future<void> _settle(AvatarDraft d, int run) async {
    // Counted in poll intervals rather than wall-clock time, so it behaves
    // the same under fake clocks in tests.
    var waited = Duration.zero;
    var draft = d;
    var failures = 0;
    while (true) {
      if (run != _run || _disposed) return;
      switch (draft.status) {
        case AvatarDraftStatus.generatingBase:
          _set(phase: AvatarCreatorPhase.generatingBase, draft: draft);
          break;
        case AvatarDraftStatus.generatingFrames:
          _set(phase: AvatarCreatorPhase.generatingFrames, draft: draft);
          break;
        case AvatarDraftStatus.baseReady:
          _set(phase: AvatarCreatorPhase.reviewing, draft: draft);
          return;
        case AvatarDraftStatus.ready:
          _set(phase: AvatarCreatorPhase.done, draft: draft);
          return;
        case AvatarDraftStatus.failed:
          _draft = draft;
          _fail(draft.errorMessage ?? genericError,
              AvatarCreatorPhase.describing);
          return;
      }
      if (waited >= timeout) {
        _fail(timeoutError, AvatarCreatorPhase.describing);
        return;
      }
      await Future<void>.delayed(pollInterval);
      waited += pollInterval;
      if (run != _run || _disposed) return;
      try {
        draft = await backend.fetchDraft(draft.id);
        failures = 0;
      } catch (e) {
        if (++failures >= maxPollFailures) {
          if (run != _run || _disposed) return;
          _fail(_message(e), AvatarCreatorPhase.describing);
          return;
        }
      }
    }
  }

  String _message(Object e) =>
      e is AvatarCreatorException ? e.message : genericError;

  void _fail(String message, AvatarCreatorPhase back) {
    _set(phase: back, error: message, busy: false);
  }

  static const _keep = Object();

  void _set({
    AvatarCreatorPhase? phase,
    Object? draft = _keep,
    Object? error = _keep,
    bool? busy,
  }) {
    if (_disposed) return;
    if (phase != null) _phase = phase;
    if (!identical(draft, _keep)) _draft = draft as AvatarDraft?;
    if (!identical(error, _keep)) _error = error as String?;
    if (busy != null) _busy = busy;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _run++;
    super.dispose();
  }
}
