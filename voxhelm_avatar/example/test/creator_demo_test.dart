import 'package:flutter_test/flutter_test.dart';
import 'package:voxhelm_avatar/avatar_creator.dart';
import 'package:voxhelm_avatar_example/creator_main.dart';

void main() {
  testWidgets('demo: create an avatar end to end with the in-memory backend', (tester) async {
    await tester.pumpWidget(const CreatorDemoApp());
    await tester.tap(find.text('Create avatar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(AvatarCreator.descriptionFieldKey), 'a friendly woman');
    await tester.pump();
    await tester.ensureVisible(find.byKey(AvatarCreator.generateButtonKey));
    await tester.tap(find.byKey(AvatarCreator.generateButtonKey));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Happy with this face?'), findsOneWidget);
    await tester.ensureVisible(find.byKey(AvatarCreator.approveButtonKey));
    await tester.tap(find.byKey(AvatarCreator.approveButtonKey));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await tester.pumpAndSettle();
    expect(find.text('Change avatar'), findsOneWidget);
  });
}
