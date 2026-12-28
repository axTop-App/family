import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/bar_order.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../pantry/pantry_providers.dart' show pantryAttentionProvider;

/// Where the kitchen shows [part]: the shopping list where it always was,
/// the others beside it.
String kitchenPath(String part) =>
    part == 'shopping' ? '/shopping' : '/kitchen/$part';

/// Where the kitchen goes instead of the shopping list, which the account
/// cannot open: its first part; null where it stays.
String? kitchenRedirect(Session session) {
  final parts = kitchenParts(session);
  return parts.isEmpty || parts.contains('shopping')
      ? null
      : kitchenPath(parts.first);
}

String kitchenPartLabel(AppLocalizations l, String part) => switch (part) {
  'meals' => l.moduleMeals,
  'recipes' => l.moduleRecipes,
  'shopping' => l.navShopping,
  _ => l.modulePantry,
};

/// The parts of the kitchen as choices under the head, as the web app
/// shows them over its kitchen pages; null where fewer than two parts are
/// open to the account, as there is nothing to choose then.
PreferredSizeWidget? kitchenPartsBar(WidgetRef ref, String current) {
  final session = ref.watch(authProvider).value;
  if (session == null) return null;
  final parts = kitchenParts(session);
  if (parts.length < 2) return null;
  return KitchenParts(parts: parts, current: current);
}

class KitchenParts extends ConsumerWidget implements PreferredSizeWidget {
  const KitchenParts({super.key, required this.parts, required this.current});

  final List<String> parts;
  final String current;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final attention = parts.contains('pantry')
        ? ref.watch(pantryAttentionProvider)
        : null;
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        children: [
          for (final part in parts)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                key: ValueKey('kitchen part $part'),
                selected: part == current,
                showCheckmark: false,
                onSelected: (_) {
                  if (part != current) context.go(kitchenPath(part));
                },
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(kitchenPartLabel(l, part)),
                    if (part == 'pantry' && (attention ?? 0) > 0) ...[
                      const SizedBox(width: 6),
                      Semantics(
                        label:
                            '${l.modulePantry}: '
                            '${l.kitchenPantryAttention(attention!)}',
                        child: ExcludeSemantics(
                          child: Badge(
                            key: const ValueKey('kitchen part pantry badge'),
                            backgroundColor:
                                theme.colorScheme.tertiaryContainer,
                            textColor: theme.colorScheme.onTertiaryContainer,
                            largeSize: 20,
                            label: Text('$attention'),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
