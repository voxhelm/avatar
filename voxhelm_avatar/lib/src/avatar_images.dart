import 'package:flutter/widgets.dart';

/// Builds the [ImageProvider] used for every network image the avatar
/// renders (PNG visemes and idle/listening/thinking animation frames).
typedef AvatarImageProviderBuilder = ImageProvider Function(String url);

/// Where the avatar gets its network images from.
///
/// The default is [NetworkImage], which only caches in memory. Apps that want
/// frames to survive restarts (a call loads ~100 frames) set [builder] once at
/// startup, e.g. to a disk-caching provider:
///
/// ```dart
/// AvatarImages.builder = (url) => CachedNetworkImageProvider(url);
/// ```
class AvatarImages {
  AvatarImages._();

  static ImageProvider _network(String url) => NetworkImage(url);

  /// The provider factory. Replace it to change caching; reset with [reset].
  static AvatarImageProviderBuilder builder = _network;

  /// Restores the default [NetworkImage] builder (for tests).
  static void reset() => builder = _network;

  /// The provider for [url], using [builder].
  static ImageProvider provider(String url) => builder(url);
}
