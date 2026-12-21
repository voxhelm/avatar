import 'package:flutter/material.dart';

import '../avatar_images.dart';
import 'avatar_creator_controller.dart';
import 'avatar_draft.dart';

/// Create a talking avatar from a text description.
///
/// The flow: the user describes a look, the [backend] draws a base portrait,
/// the user approves it (or tries again), then the backend makes the
/// remaining lip-sync frames and [onSaved] receives the finished
/// [AvatarDraft]. The widget has no Scaffold or app bar, so it fits in a page,
/// a sheet or a dialog; colours and text styles come from the ambient
/// [Theme].
///
/// ```dart
/// AvatarCreator(
///   backend: myBackend,                 // implements AvatarCreatorBackend
///   currentAvatarUrl: agent.avatarUrl,  // optional: shown until a new one exists
///   onSaved: (draft) => Navigator.pop(context, draft),
///   onCancel: () => Navigator.pop(context),
/// )
/// ```
class AvatarCreator extends StatefulWidget {
  const AvatarCreator({
    super.key,
    required this.backend,
    required this.onSaved,
    this.onCancel,
    this.initialDescription = '',
    this.currentAvatarUrl,
    this.suggestions = defaultSuggestions,
    this.imageProviderBuilder,
    this.pollInterval = const Duration(seconds: 2),
    this.allowFinishInBackground = true,
  });

  /// Generates and stores avatars; implemented by the host app.
  final AvatarCreatorBackend backend;

  /// Called once with the result: a [AvatarDraftStatus.ready] draft, a
  /// [AvatarDraftStatus.baseReady] draft the backend chose to finish later,
  /// or a [AvatarDraftStatus.generatingFrames] draft if the user chose
  /// "Finish in background".
  final ValueChanged<AvatarDraft> onSaved;

  /// Shows a Cancel button on the first step when set.
  final VoidCallback? onCancel;

  /// Pre-fills the description (e.g. the one an existing avatar was made from).
  final String initialDescription;

  /// The avatar to show before a new portrait exists. Null shows a placeholder.
  final String? currentAvatarUrl;

  /// Example descriptions offered as chips on the first step. Empty hides them.
  final List<String> suggestions;

  /// Loads preview images by URL. Defaults to [AvatarImages.provider], so an
  /// app that installed a caching builder there gets it here too.
  final AvatarImageProviderBuilder? imageProviderBuilder;

  final Duration pollInterval;

  /// Offer "Finish in background" while the frames are being made.
  final bool allowFinishInBackground;

  static const defaultSuggestions = <String>[
    'a friendly woman in her 30s with short curly red hair and freckles',
    'a calm older man with a grey beard and round glasses',
    'a young man with a shaved head and a warm smile',
    'a cheerful robot with a shiny blue face',
  ];

  /// Keys for driving the creator in widget tests.
  static const descriptionFieldKey = ValueKey('avatarCreator.description');
  static const generateButtonKey = ValueKey('avatarCreator.generate');
  static const approveButtonKey = ValueKey('avatarCreator.approve');
  static const tryAgainButtonKey = ValueKey('avatarCreator.tryAgain');
  static const backgroundButtonKey = ValueKey('avatarCreator.background');
  static const cancelButtonKey = ValueKey('avatarCreator.cancel');

  @override
  State<AvatarCreator> createState() => _AvatarCreatorState();
}

class _AvatarCreatorState extends State<AvatarCreator> {
  late final AvatarCreatorController _controller;
  late final TextEditingController _text;
  bool _reported = false;

  @override
  void initState() {
    super.initState();
    _controller = AvatarCreatorController(
      backend: widget.backend,
      pollInterval: widget.pollInterval,
      initialDescription: widget.initialDescription,
    )..addListener(_onChange);
    _text = TextEditingController(text: widget.initialDescription)
      ..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.removeListener(_onChange);
    _controller.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    final draft = _controller.draft;
    if (_controller.phase == AvatarCreatorPhase.done &&
        draft != null &&
        !_reported) {
      _reported = true;
      widget.onSaved(draft);
    }
  }

  void _finishInBackground() {
    final draft = _controller.draft;
    if (draft == null || _reported) return;
    _controller.stopPolling();
    _reported = true;
    widget.onSaved(draft);
  }

  ImageProvider _image(String url) =>
      (widget.imageProviderBuilder ?? AvatarImages.provider)(url);

  @override
  Widget build(BuildContext context) {
    final phase = _controller.phase;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _portrait(context, phase)),
          const SizedBox(height: 24),
          ...switch (phase) {
            AvatarCreatorPhase.describing => _describing(context),
            AvatarCreatorPhase.generatingBase => _generatingBase(context),
            AvatarCreatorPhase.reviewing => _reviewing(context),
            AvatarCreatorPhase.generatingFrames => _generatingFrames(context),
            AvatarCreatorPhase.done => _done(context),
          },
        ],
      ),
    );
  }

  Widget _portrait(BuildContext context, AvatarCreatorPhase phase) {
    final scheme = Theme.of(context).colorScheme;
    final url = switch (phase) {
      AvatarCreatorPhase.describing ||
      AvatarCreatorPhase.generatingBase =>
        widget.currentAvatarUrl,
      _ => _controller.draft?.previewUrl ?? widget.currentAvatarUrl,
    };
    const size = 180.0;
    final placeholder = Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.face_retouching_natural,
          size: size * 0.4, color: scheme.onSurfaceVariant),
    );
    return Semantics(
      label: url == null ? 'No avatar yet' : 'Avatar preview',
      image: true,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ClipOval(
            child: SizedBox(
              width: size,
              height: size,
              child: url == null
                  ? placeholder
                  : Image(
                      image: _image(url),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => placeholder,
                    ),
            ),
          ),
          if (phase == AvatarCreatorPhase.generatingBase)
            const SizedBox(
              width: size,
              height: size,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
        ],
      ),
    );
  }

  Widget? _errorText(BuildContext context) {
    final error = _controller.error;
    if (error == null) return null;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: scheme.error, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(error, style: TextStyle(color: scheme.error)),
          ),
        ],
      ),
    );
  }

  List<Widget> _describing(BuildContext context) {
    final theme = Theme.of(context);
    final canGenerate = _text.text.trim().length >= 3 && !_controller.busy;
    return [
      Text('Describe the look', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      TextField(
        key: AvatarCreator.descriptionFieldKey,
        controller: _text,
        minLines: 2,
        maxLines: 4,
        maxLength: 400,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          hintText: 'e.g. a friendly woman in her 30s with short curly hair',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (v) => canGenerate ? _controller.generate(v) : null,
      ),
      if (widget.suggestions.isNotEmpty) ...[
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in widget.suggestions)
              ActionChip(
                label: Text(s, overflow: TextOverflow.ellipsis),
                onPressed: () => _text.text = s,
              ),
          ],
        ),
      ],
      if (_errorText(context) case final e?) e,
      const SizedBox(height: 24),
      Row(
        children: [
          if (widget.onCancel != null)
            TextButton(
              key: AvatarCreator.cancelButtonKey,
              onPressed: widget.onCancel,
              child: const Text('Cancel'),
            ),
          const Spacer(),
          FilledButton.icon(
            key: AvatarCreator.generateButtonKey,
            onPressed:
                canGenerate ? () => _controller.generate(_text.text) : null,
            icon: const Icon(Icons.auto_awesome),
            label: Text(_controller.draft == null ? 'Generate' : 'Generate again'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _generatingBase(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Text('Drawing a portrait…',
          style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
      const SizedBox(height: 8),
      Text('This usually takes about 15 seconds.',
          style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Center(
        child: TextButton(
          key: AvatarCreator.tryAgainButtonKey,
          onPressed: _controller.startOver,
          child: const Text('Change description'),
        ),
      ),
    ];
  }

  List<Widget> _reviewing(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Text('Happy with this face?',
          style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
      const SizedBox(height: 8),
      Text(
        'Next we make the mouth shapes and blinks it needs to talk. '
        'That takes about a minute.',
        style: theme.textTheme.bodyMedium,
        textAlign: TextAlign.center,
      ),
      if (_errorText(context) case final e?) e,
      const SizedBox(height: 24),
      Row(
        children: [
          OutlinedButton.icon(
            key: AvatarCreator.tryAgainButtonKey,
            onPressed: _controller.busy ? null : _controller.startOver,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
          const Spacer(),
          FilledButton.icon(
            key: AvatarCreator.approveButtonKey,
            onPressed: _controller.busy ? null : _controller.approve,
            icon: const Icon(Icons.check),
            label: const Text('Use this look'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _generatingFrames(BuildContext context) {
    final theme = Theme.of(context);
    final d = _controller.draft;
    final total = d?.total ?? 0;
    final progress = d?.progress ?? 0;
    return [
      Text('Bringing it to life…',
          style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      LinearProgressIndicator(
          value: total > 0 ? (progress / total).clamp(0.0, 1.0) : null),
      const SizedBox(height: 8),
      Text(
        total > 0 ? '$progress of $total frames' : 'Starting…',
        style: theme.textTheme.bodySmall,
        textAlign: TextAlign.center,
      ),
      if (widget.allowFinishInBackground) ...[
        const SizedBox(height: 24),
        Center(
          child: TextButton(
            key: AvatarCreator.backgroundButtonKey,
            onPressed: _controller.busy ? null : _finishInBackground,
            child: const Text('Finish in background'),
          ),
        ),
      ],
    ];
  }

  List<Widget> _done(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Icon(Icons.check_circle, color: theme.colorScheme.primary, size: 40),
      const SizedBox(height: 8),
      Text('Your avatar is ready',
          style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
    ];
  }
}
