import 'package:material_ui/material_ui.dart';

/// How a field that narrows a list looks: one quiet pill, the same on every
/// page. With the cursor in it, the accent draws its edge.
InputDecoration searchDecoration(
  BuildContext context, {
  required String hint,
  Widget? suffixIcon,
}) {
  final scheme = Theme.of(context).colorScheme;
  const shape = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(28)),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: hint,
    prefixIcon: const Icon(Icons.search),
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: scheme.surfaceContainerHigh,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(vertical: 12),
    border: shape,
    enabledBorder: shape,
    focusedBorder: shape.copyWith(
      borderSide: BorderSide(color: scheme.primary, width: 1.5),
    ),
  );
}
