import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look/clock.dart';
import '../../core/quick_add/quick_add.dart';
import '../../l10n/app_localizations.dart';

/// What the title of a new appointment or task proposes for day and time,
/// as the web app does it: the text proposes, the form decides. The fields
/// are filled on a tap, or once before saving, so that the person sees them
/// first.
class QuickTitle {
  QuickTitle({required this.title, required this.read, required this.fill});

  final TextEditingController title;
  final QuickDateTime? Function(String text) read;

  /// Writes a proposal into the form, its title among it.
  final void Function(QuickDateTime found) fill;

  /// The text typed last, and the title a proposal left.
  String? _typed;
  String? _left;

  /// Texts filled in once: typing one again means it is to stay.
  final _taken = <String>{};
  var _touched = false;

  /// Whether the fields were just filled, which the line then says.
  bool get filled => _left != null && title.text == _left;

  /// What the title as typed proposes; read anew each time, as "tomorrow"
  /// means another day after midnight.
  QuickDateTime? get proposal {
    if (title.text != _typed) return null;
    final found = read(title.text);
    return found == null || found.title.isEmpty ? null : found;
  }

  void typed() {
    if (title.text != _left) _left = null;
    _typed = title.text;
  }

  /// The person set day or time in the form: only a tap changes them now.
  void touched() => _touched = true;

  void take() {
    final found = proposal;
    if (found == null) return;
    _taken.add(title.text);
    title.value = TextEditingValue(
      text: found.title,
      selection: TextSelection.collapsed(offset: found.title.length),
    );
    _left = found.title;
    fill(found);
  }

  /// Fills in a proposal nobody answered; whether there was one, and saving
  /// waits for a second tap.
  bool takeBeforeSaving() {
    if (_touched || _taken.contains(title.text) || proposal == null) {
      return false;
    }
    take();
    return true;
  }
}

/// The line under the title: an example, the proposal with its button, or
/// that the fields are filled.
class QuickTitleLine extends StatelessWidget {
  const QuickTitleLine({
    super.key,
    required this.quick,
    required this.hint,
    required this.onTake,
  });

  final QuickTitle quick;
  final String hint;
  final VoidCallback onTake;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final found = quick.proposal;
    if (found == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
        child: Semantics(
          liveRegion: quick.filled,
          child: Text(
            quick.filled ? l.quickAddApplied : hint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    final date = found.date;
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 2),
      child: Row(
        children: [
          Icon(
            Icons.auto_awesome_outlined,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                [
                  found.title,
                  if (date != null)
                    DateFormat.yMMMEd(l.localeName)
                        .format(DateTime.parse(date)),
                  if (found.time case final time?)
                    clockOfText(time, l.localeName, FormatsScope.of(context)),
                ].join(' · '),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
          TextButton(onPressed: onTake, child: Text(l.quickAddApply)),
        ],
      ),
    );
  }
}
