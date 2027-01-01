import 'package:clock/clock.dart' as system;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../api/api_exception.dart';
import '../icons/lucide.dart';
import '../look/clock.dart';

const appVersion = '0.1.0';

/// The name under the icon, as `android:label` of the manifest says it:
/// short, like "Quota" of axTop Quota. Inside the app it is `appTitle`.
const launcherName = 'Family';

extension L10nContext on BuildContext {
  /// The app's texts. Asking for them also has the widget built anew when
  /// the household changes how it writes dates and times, so that no page
  /// keeps showing the old way.
  AppLocalizations get l10n {
    FormatsScope.of(this);
    return AppLocalizations.of(this);
  }
}

Color parseHexColor(String hex, {Color fallback = const Color(0xFF6C3AED)}) {
  final cleaned = hex.replaceFirst('#', '');
  if (cleaned.length != 6) return fallback;
  final value = int.tryParse(cleaned, radix: 16);
  return value == null ? fallback : Color(0xFF000000 | value);
}

/// The colour letters take on [background]: white, or black where white
/// stays under the contrast small text needs (WCAG AA) and black reads
/// better.
Color inkOn(Color background) {
  final light = background.computeLuminance() + 0.05;
  final white = 1.05 / light;
  return white < 4.5 && light / 0.05 > white ? Colors.black : Colors.white;
}

/// A message a person can act on for a failed request.
String describeError(AppLocalizations l, Object error) {
  if (error is! ApiException) return l.errorGeneric;
  switch (error.reason) {
    case 'account_cannot_sign_in':
      return l.errorAccountCannotSignIn;
    case 'password_login_disabled':
      return l.errorPasswordLoginDisabled;
    case 'invalid_pairing_code':
      return l.errorPairingCode;
    case 'not_a_household_member':
      return l.errorNotHouseholdMember;
    case 'two_factor_no_pending_sign_in':
      return l.errorSecondFactorExpired;
  }
  return switch (error.kind) {
    ApiErrorKind.network => l.errorNetwork,
    ApiErrorKind.rateLimited => l.errorRateLimited,
    ApiErrorKind.server => l.errorServer,
    ApiErrorKind.protocol => l.errorNotYuvomi,
    _ => l.errorGeneric,
  };
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? description;

  /// A way out, such as a button that takes a filter away.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 40,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (description != null) ...[
              const SizedBox(height: 8),
              Text(
                description!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action case final action?) ...[
              const SizedBox(height: 16),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

/// Fills the viewport so a pull-to-refresh also works on an empty screen.
class ScrollableFill extends StatelessWidget {
  const ScrollableFill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(height: constraints.maxHeight, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.icon,
    this.lucide,
    this.color,
    this.trailing,
  });

  final String title;
  final IconData? icon;

  /// A name of the Lucide set, in place of [icon].
  final String? lucide;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = color ?? theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 6),
      child: Row(
        children: [
          if (lucide case final lucide?) ...[
            LucideIcon(lucide, size: 18, color: tone),
            const SizedBox(width: 8),
          ] else if (icon != null) ...[
            Icon(icon, size: 18, color: tone),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: tone,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

Future<String?> promptText(
  BuildContext context, {
  required String title,
  required String label,
  required String confirm,
  String initial = '',
  String? helper,
  int? maxLength,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _PromptDialog(
      title: title,
      label: label,
      confirm: confirm,
      initial: initial,
      helper: helper,
      maxLength: maxLength,
    ),
  );
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.label,
    required this.confirm,
    required this.initial,
    this.helper,
    this.maxLength,
  });

  final String title;
  final String label;
  final String confirm;
  final String initial;
  final String? helper;
  final int? maxLength;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        maxLength: widget.maxLength,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          helperMaxLines: 4,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirm)),
      ],
    );
  }
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  String? detail,
  required String confirm,
  bool destructive = false,
}) async {
  final scheme = Theme.of(context).colorScheme;
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: detail == null ? null : Text(detail),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                )
              : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return answer ?? false;
}

// ---- dates, kept as the `YYYY-MM-DD` strings the server uses ----

String dayKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

DateTime? parseDay(String? day) => day == null ? null : DateTime.tryParse(day);

/// A moment as day and time on this device, in the app's language: "Do.,
/// 26. Nov. 17:45", with the year where it is not this one.
String formatMoment(BuildContext context, DateTime moment) {
  final local = moment.toLocal();
  final locale = Localizations.localeOf(context).toLanguageTag();
  final day = local.year == DateTime.now().year
      ? DateFormat.MMMEd(locale)
      : DateFormat.yMMMEd(locale);
  return dayAndClock(day, local, locale);
}

/// "Heute", "Morgen", "Gestern" or a short date in the app's language.
String formatDay(BuildContext context, String day) {
  final date = parseDay(day);
  if (date == null) return day;
  final now = system.clock.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = DateTime(
    date.year,
    date.month,
    date.day,
  ).difference(today).inDays;
  final l = context.l10n;
  if (diff == 0) return l.today;
  if (diff == 1) return l.tomorrow;
  if (diff == -1) return l.yesterday;
  final locale = Localizations.localeOf(context).toLanguageTag();
  return date.year == now.year
      ? DateFormat.MMMEd(locale).format(date)
      : DateFormat.yMMMd(locale).format(date);
}

/// Asks for a day and then for a time, starting at [at]; `null` where the
/// person gave up either.
Future<DateTime?> pickDayAndTime(
  BuildContext context, {
  required DateTime at,
  required DateTime firstDate,
  required DateTime lastDate,
}) async {
  final day = await showDatePicker(
    context: context,
    initialDate: DateTime(at.year, at.month, at.day),
    firstDate: firstDate,
    lastDate: lastDate,
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: at.hour, minute: at.minute),
  );
  if (time == null) return null;
  return DateTime(day.year, day.month, day.day, time.hour, time.minute);
}
