import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../members/member_pictures.dart';
import 'common.dart';

/// A member of the household as a circle: the picture, where the member
/// has one, else [child] on [color].
class MemberCircle extends ConsumerWidget {
  const MemberCircle({
    super.key,
    required this.id,
    required this.color,
    required this.child,
    this.foregroundColor,
    this.radius,
  });

  /// The number of the member's account; `null` shows no picture.
  final int? id;
  final Color color;

  /// What [child] is drawn in; `null` takes what reads well on [color].
  final Color? foregroundColor;
  final Widget child;
  final double? radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = this.id;
    final picture = id == null
        ? null
        : ref.watch(memberPicturesProvider.select((all) => all[id]));
    return CircleAvatar(
      radius: radius,
      backgroundColor: color,
      foregroundColor: foregroundColor ?? inkOn(color),
      foregroundImage: picture == null ? null : MemoryImage(picture),
      child: child,
    );
  }
}
