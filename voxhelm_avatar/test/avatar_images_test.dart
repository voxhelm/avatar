import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxhelm_avatar/voxhelm_avatar.dart';

// 1x1 transparent PNG, so the test never touches the network.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _TaggedImage extends MemoryImage {
  _TaggedImage(this.url) : super(_png);
  final String url;
}

void main() {
  tearDown(AvatarImages.reset);

  test('defaults to NetworkImage', () {
    final p = AvatarImages.provider('https://cdn.example/a.png');
    expect(p, isA<NetworkImage>());
    expect((p as NetworkImage).url, 'https://cdn.example/a.png');
  });

  test('builder override is used and reset restores the default', () {
    AvatarImages.builder = (url) => _TaggedImage(url);
    expect(AvatarImages.provider('u'), isA<_TaggedImage>());
    AvatarImages.reset();
    expect(AvatarImages.provider('u'), isNot(isA<_TaggedImage>()));
  });

  testWidgets('PNG viseme images come from the configured builder',
      (tester) async {
    final requested = <String>[];
    AvatarImages.builder = (url) {
      requested.add(url);
      return _TaggedImage(url);
    };
    final set = VisemeSet.fromCdnUrl('https://cdn.example/heads/x');
    await tester.pumpWidget(MaterialApp(
      home: VoxhelmAvatar(visemeSet: set, controller: VisemeController()),
    ));
    expect(requested, isNotEmpty);
    expect(requested, everyElement(startsWith('https://cdn.example/heads/x/')));
    final images = tester.widgetList<Image>(find.byType(Image));
    expect(images, isNotEmpty);
    expect(images.every((i) => i.image is _TaggedImage), isTrue);
  });
}
