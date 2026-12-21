/// Avatar creator: make a talking avatar from a text description.
///
/// A self-contained flow (describe -> review a portrait -> generate the
/// lip-sync frames) that any Flutter app can embed. The app supplies an
/// [AvatarCreatorBackend] that generates and stores the images; the package
/// never talks to a server itself. See the README's "Avatar creator" section.
///
/// ```dart
/// import 'package:voxhelm_avatar/avatar_creator.dart';
///
/// AvatarCreator(
///   backend: myBackend,
///   onSaved: (draft) => Navigator.pop(context, draft),
///   onCancel: () => Navigator.pop(context),
/// )
/// ```
library avatar_creator;

export 'src/avatar_images.dart' show AvatarImageProviderBuilder, AvatarImages;
export 'src/creator/avatar_creator.dart';
export 'src/creator/avatar_creator_controller.dart';
export 'src/creator/avatar_draft.dart';
