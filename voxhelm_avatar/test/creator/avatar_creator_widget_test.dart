import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxhelm_avatar/avatar_creator.dart';

import 'fake_backend.dart';

const poll = Duration(seconds: 2);

void main() {
  late FakeBackend backend;
  late List<AvatarDraft> saved;
  late int cancels;
  late List<String> loaded;

  setUp(() {
    backend = FakeBackend(basePolls: 1, framePolls: 2);
    saved = [];
    cancels = 0;
    loaded = [];
  });

  Future<void> pumpCreator(WidgetTester tester,
      {String? current, String initial = '', bool background = true}) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      home: Scaffold(
        body: AvatarCreator(
          backend: backend,
          onSaved: saved.add,
          onCancel: () => cancels++,
          currentAvatarUrl: current,
          initialDescription: initial,
          pollInterval: poll,
          allowFinishInBackground: background,
          imageProviderBuilder: (url) {
            loaded.add(url);
            return TaggedImage(url);
          },
        ),
      ),
    ));
  }

  Finder button(Key key) => find.byKey(key);

  Future<void> tapAndSettle(WidgetTester tester, Key key) async {
    await tester.ensureVisible(button(key));
    await tester.tap(button(key));
    await tester.pump();
  }

  testWidgets('full flow: describe, review, approve, saved when ready', (tester) async {
    await pumpCreator(tester, current: 'https://img.test/old/sil.png');
    expect(loaded, contains('https://img.test/old/sil.png'));

    // Generate is disabled until there is a description.
    expect(tester.widget<FilledButton>(button(AvatarCreator.generateButtonKey)).onPressed, isNull);
    await tester.enterText(button(AvatarCreator.descriptionFieldKey), 'a robot with a blue face');
    await tester.pump();
    await tapAndSettle(tester, AvatarCreator.generateButtonKey);
    expect(find.text('Drawing a portrait…'), findsOneWidget);
    expect(backend.calls.first, 'create:a robot with a blue face');

    await tester.pump(poll);
    await tester.pump();
    expect(find.text('Happy with this face?'), findsOneWidget);
    expect(loaded, contains('https://img.test/d0/sil.png'));

    await tapAndSettle(tester, AvatarCreator.approveButtonKey);
    expect(find.text('Bringing it to life…'), findsOneWidget);
    await tester.pump(poll);
    await tester.pump();
    expect(find.text('4 of 16 frames'), findsOneWidget);
    expect(saved, isEmpty);
    await tester.pump(poll);
    await tester.pump();
    expect(find.text('Your avatar is ready'), findsOneWidget);
    expect(saved.single.status, AvatarDraftStatus.ready);
    expect(saved.single.avatarUrl, 'https://img.test/d0/sil.png');

    // Saved exactly once even if more frames are pumped.
    await tester.pump(poll * 3);
    expect(saved, hasLength(1));
  });

  testWidgets('suggestion chips fill the description', (tester) async {
    await pumpCreator(tester);
    await tester.tap(find.text(AvatarCreator.defaultSuggestions.first));
    await tester.pump();
    final field = tester.widget<TextField>(button(AvatarCreator.descriptionFieldKey));
    expect(field.controller!.text, AvatarCreator.defaultSuggestions.first);
    expect(tester.widget<FilledButton>(button(AvatarCreator.generateButtonKey)).onPressed, isNotNull);
  });

  testWidgets('try again goes back to the description, kept', (tester) async {
    await pumpCreator(tester, initial: 'an old sailor');
    await tapAndSettle(tester, AvatarCreator.generateButtonKey);
    await tester.pump(poll);
    await tester.pump();
    await tapAndSettle(tester, AvatarCreator.tryAgainButtonKey);
    expect(find.text('Describe the look'), findsOneWidget);
    expect(find.text('an old sailor'), findsOneWidget);
    expect(find.text('Generate again'), findsOneWidget);
  });

  testWidgets('errors are shown and the user can retry (no dead end)', (tester) async {
    backend.createError = const AvatarCreatorException('Daily limit reached for new avatars.');
    await pumpCreator(tester, initial: 'a cat person');
    await tapAndSettle(tester, AvatarCreator.generateButtonKey);
    await tester.pump();
    expect(find.text('Daily limit reached for new avatars.'), findsOneWidget);
    expect(tester.widget<FilledButton>(button(AvatarCreator.generateButtonKey)).onPressed, isNotNull);

    backend.createError = null;
    await tapAndSettle(tester, AvatarCreator.generateButtonKey);
    expect(find.text('Daily limit reached for new avatars.'), findsNothing);
    await tester.pump(poll);
    await tester.pump();
    expect(find.text('Happy with this face?'), findsOneWidget);
  });

  testWidgets('a failed base shows the backend message', (tester) async {
    backend.baseFailure = 'The image service would not draw that. Try a different description.';
    await pumpCreator(tester, initial: 'something odd');
    await tapAndSettle(tester, AvatarCreator.generateButtonKey);
    await tester.pump(poll);
    await tester.pump();
    expect(find.textContaining('Try a different description'), findsOneWidget);
    expect(find.text('Describe the look'), findsOneWidget);
  });

  testWidgets('finish in background saves the in-progress draft', (tester) async {
    backend.framePolls = 100;
    await pumpCreator(tester, initial: 'a robot');
    await tapAndSettle(tester, AvatarCreator.generateButtonKey);
    await tester.pump(poll);
    await tester.pump();
    await tapAndSettle(tester, AvatarCreator.approveButtonKey);
    await tapAndSettle(tester, AvatarCreator.backgroundButtonKey);
    expect(saved.single.status, AvatarDraftStatus.generatingFrames);
    final before = backend.calls.length;
    await tester.pump(poll * 3);
    expect(backend.calls.length, before, reason: 'polling stopped');
  });

  testWidgets('no background button when disabled', (tester) async {
    await pumpCreator(tester, initial: 'a robot', background: false);
    await tapAndSettle(tester, AvatarCreator.generateButtonKey);
    await tester.pump(poll);
    await tester.pump();
    await tapAndSettle(tester, AvatarCreator.approveButtonKey);
    expect(button(AvatarCreator.backgroundButtonKey), findsNothing);
    await tester.pump(poll * 2);
  });

  testWidgets('cancel calls onCancel', (tester) async {
    await pumpCreator(tester);
    await tapAndSettle(tester, AvatarCreator.cancelButtonKey);
    expect(cancels, 1);
  });

  testWidgets('a deferred backend saves on approve', (tester) async {
    backend.deferFinalize = true;
    await pumpCreator(tester, initial: 'a robot');
    await tapAndSettle(tester, AvatarCreator.generateButtonKey);
    await tester.pump(poll);
    await tester.pump();
    await tapAndSettle(tester, AvatarCreator.approveButtonKey);
    await tester.pump();
    expect(saved.single.status, AvatarDraftStatus.baseReady);
    expect(saved.single.previewUrl, 'https://img.test/d0/sil.png');
  });

  testWidgets('uses AvatarImages.builder by default', (tester) async {
    final seen = <String>[];
    AvatarImages.builder = (url) {
      seen.add(url);
      return TaggedImage(url);
    };
    addTearDown(AvatarImages.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AvatarCreator(
          backend: backend,
          onSaved: (_) {},
          currentAvatarUrl: 'https://img.test/cur/sil.png',
        ),
      ),
    ));
    expect(seen, ['https://img.test/cur/sil.png']);
  });
}
