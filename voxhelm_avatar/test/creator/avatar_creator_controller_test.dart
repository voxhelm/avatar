import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxhelm_avatar/avatar_creator.dart';

import 'fake_backend.dart';

const poll = Duration(seconds: 2);

void main() {
  late FakeBackend backend;
  late AvatarCreatorController c;

  void build({Duration timeout = const Duration(minutes: 5)}) {
    c = AvatarCreatorController(backend: backend, pollInterval: poll, timeout: timeout);
  }

  setUp(() => backend = FakeBackend(basePolls: 2, framePolls: 3));

  test('describe -> base -> approve -> frames -> done', () {
    fakeAsync((async) {
      build();
      final phases = <AvatarCreatorPhase>[];
      c.addListener(() {
        if (phases.isEmpty || phases.last != c.phase) phases.add(c.phase);
      });
      c.generate('  a robot  ');
      async.flushMicrotasks();
      expect(c.description, 'a robot');
      expect(c.phase, AvatarCreatorPhase.generatingBase);
      async.elapse(poll * 2);
      expect(c.phase, AvatarCreatorPhase.reviewing);
      expect(c.draft!.previewUrl, 'https://img.test/d0/sil.png');

      c.approve();
      async.flushMicrotasks();
      expect(c.phase, AvatarCreatorPhase.generatingFrames);
      async.elapse(poll);
      expect(c.draft!.progress, 4);
      async.elapse(poll * 2);
      expect(c.phase, AvatarCreatorPhase.done);
      expect(c.draft!.status, AvatarDraftStatus.ready);
      expect(c.draft!.avatarUrl, 'https://img.test/d0/sil.png');
      expect(phases, [
        AvatarCreatorPhase.generatingBase,
        AvatarCreatorPhase.reviewing,
        AvatarCreatorPhase.generatingFrames,
        AvatarCreatorPhase.done,
      ]);
      expect(backend.calls.first, 'create:a robot');
      c.dispose();
    });
  });

  test('a failed base returns to describing with the backend message', () {
    fakeAsync((async) {
      backend.baseFailure = 'The image service would not draw that.';
      build();
      c.generate('x y z');
      async.elapse(poll * 3);
      expect(c.phase, AvatarCreatorPhase.describing);
      expect(c.error, 'The image service would not draw that.');
      expect(c.description, 'x y z');
      c.dispose();
    });
  });

  test('create errors: AvatarCreatorException message vs generic', () {
    fakeAsync((async) {
      build();
      backend.createError = const AvatarCreatorException('Daily limit reached.');
      c.generate('abc');
      async.flushMicrotasks();
      expect(c.error, 'Daily limit reached.');
      expect(c.busy, isFalse);
      backend.createError = StateError('socket');
      c.generate('abc');
      async.flushMicrotasks();
      expect(c.error, AvatarCreatorController.genericError);
      c.dispose();
    });
  });

  test('a failed approve stays on review so the user can retry', () {
    fakeAsync((async) {
      build();
      c.generate('abc');
      async.elapse(poll * 2);
      backend.finalizeError = StateError('down');
      c.approve();
      async.flushMicrotasks();
      expect(c.phase, AvatarCreatorPhase.reviewing);
      expect(c.error, AvatarCreatorController.genericError);
      backend.finalizeError = null;
      c.approve();
      async.flushMicrotasks();
      expect(c.phase, AvatarCreatorPhase.generatingFrames);
      expect(c.error, isNull);
      c.dispose();
    });
  });

  test('a deferred finalize is done straight away', () {
    fakeAsync((async) {
      backend.deferFinalize = true;
      build();
      c.generate('abc');
      async.elapse(poll * 2);
      c.approve();
      async.flushMicrotasks();
      expect(c.phase, AvatarCreatorPhase.done);
      expect(c.draft!.status, AvatarDraftStatus.baseReady);
      c.dispose();
    });
  });

  test('tolerates a blip in polling but gives up after repeated failures', () {
    fakeAsync((async) {
      build();
      c.generate('abc');
      async.flushMicrotasks();
      backend.fetchError = StateError('offline');
      async.elapse(poll * 2);
      expect(c.phase, AvatarCreatorPhase.generatingBase);
      async.elapse(poll);
      expect(c.phase, AvatarCreatorPhase.describing);
      expect(c.error, AvatarCreatorController.genericError);
      c.dispose();
    });
  });

  test('times out a generation that never settles', () {
    fakeAsync((async) {
      backend.basePolls = 1000;
      build(timeout: poll * 5);
      c.generate('abc');
      async.elapse(poll * 6);
      expect(c.phase, AvatarCreatorPhase.describing);
      expect(c.error, AvatarCreatorController.timeoutError);
      c.dispose();
    });
  });

  test('startOver cancels polling and keeps the description', () {
    fakeAsync((async) {
      build();
      c.generate('abc');
      async.flushMicrotasks();
      c.startOver();
      final before = backend.calls.length;
      async.elapse(poll * 5);
      expect(backend.calls.length, before);
      expect(c.phase, AvatarCreatorPhase.describing);
      expect(c.description, 'abc');
      c.dispose();
    });
  });

  test('dispose stops polling', () {
    fakeAsync((async) {
      build();
      c.generate('abc');
      async.flushMicrotasks();
      c.dispose();
      final before = backend.calls.length;
      async.elapse(poll * 5);
      expect(backend.calls.length, before);
    });
  });

  test('AvatarDraft.fromJson parses the wire format', () {
    final d = AvatarDraft.fromJson({
      'draft_id': 'abc',
      'status': 'generating_frames',
      'description': 'a robot',
      'progress': 3,
      'total': 16,
      'preview_url': 'https://x/sil.png',
      'avatar_url': null,
      'error': null,
    });
    expect(d.status, AvatarDraftStatus.generatingFrames);
    expect(d.isGenerating, isTrue);
    expect((d.progress, d.total, d.previewUrl), (3, 16, 'https://x/sil.png'));
    expect(AvatarDraft.parseStatus('weird'), AvatarDraftStatus.failed);
  });
}
