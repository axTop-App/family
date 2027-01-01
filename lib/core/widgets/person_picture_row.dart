import 'package:material_ui/material_ui.dart';

import '../inventory/inventory_photos.dart' show photoBytesOf;
import 'common.dart';
import 'square_photo_flow.dart';

/// The picture of a person in a form: the picture or the first letter of
/// the name on the person's colour, and beside it the ways to take one, to
/// choose one and to remove it. [busy] switches the ways off.
class PersonPictureRow extends StatelessWidget {
  const PersonPictureRow({
    super.key,
    required this.pictureKey,
    required this.picture,
    required this.name,
    required this.color,
    required this.busy,
    required this.onPick,
    required this.onRemove,
  });

  /// The key of the picture itself, for the page that shows the row.
  final Key pictureKey;

  /// The picture as a data URL; `null` where the person has none.
  final String? picture;
  final String name;
  final String color;
  final bool busy;
  final void Function(PhotoFrom from) onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final bytes = photoBytesOf(picture);
    final initial = ExcludeSemantics(
      child: CircleAvatar(
        radius: 36,
        backgroundColor: parseHexColor(color),
        foregroundColor: inkOn(parseHexColor(color)),
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: const TextStyle(fontSize: 28),
        ),
      ),
    );
    return Row(
      children: [
        SizedBox(
          key: pictureKey,
          width: 72,
          height: 72,
          child: bytes == null
              ? initial
              : ClipOval(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    cacheWidth: 256,
                    gaplessPlayback: true,
                    semanticLabel: l.profilePicture,
                    errorBuilder: (_, _, _) => initial,
                  ),
                ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: busy ? null : () => onPick(PhotoFrom.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(l.documentTakePhoto),
              ),
              TextButton.icon(
                onPressed: busy ? null : () => onPick(PhotoFrom.gallery),
                icon: const Icon(Icons.image_outlined),
                label: Text(l.inventoryPhotoPick),
              ),
              if (picture != null)
                TextButton.icon(
                  onPressed: busy ? null : onRemove,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l.profilePictureRemove),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
