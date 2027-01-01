import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';

// Larger text, as `public/utils/large-text.ts` of the web app: a choice of
// the account, which every device it is signed in on follows. On top of what
// the device itself has set.

/// Where the sync keeps `large_text` of `/preferences`: `1` or `0`, empty
/// where the server has no such choice (before v2.104.0).
const largeTextKey = 'large_text';

bool? _held(String? value) => switch (value) {
  '1' => true,
  '0' => false,
  _ => null,
};

/// What is kept for the answer [data] of `/preferences`.
String largeTextHeld(Map<String, dynamic> data) => switch (data['large_text']) {
  true => '1',
  false => '0',
  _ => '',
};

/// The choice of the account; `null` where the server has none to make.
/// Signing out empties what the device holds, and the size goes back.
final largeTextProvider = StreamProvider<bool?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(largeTextKey)))
      .watchSingleOrNull()
      .map((row) => _held(row?.value))
      .distinct();
});

/// Saves the choice. It applies after the server's yes, so that the size
/// never says more than the account holds.
class LargeText {
  LargeText(this._ref);

  final Ref _ref;

  Future<void> save(bool on) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    final db = _ref.read(databaseProvider);
    final Object? answer;
    try {
      answer = await api.put('/preferences', body: {'large_text': on});
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is Map<String, dynamic>) {
      await db.writeMeta(largeTextKey, largeTextHeld(data));
    }
  }
}

final largeTextSavingProvider = Provider<LargeText>(LargeText.new);

/// A quarter larger than [base], the size the device has set. Titles keep
/// theirs, as in the web app: scaled with the rest, the name of a page no
/// longer fits on a phone.
class LargerText extends TextScaler {
  const LargerText(this.base);

  final TextScaler base;

  static const _factor = 1.25;

  /// The largest size that grows by the whole factor.
  static const _whole = 18.0;

  /// The size a [fontSize] has before the device's own setting.
  static double larger(double fontSize) =>
      fontSize <= _whole ? fontSize * _factor : max(fontSize, _whole * _factor);

  @override
  double scale(double fontSize) => base.scale(larger(fontSize));

  @override
  @Deprecated('Use scale')
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor * _factor;

  @override
  bool operator ==(Object other) => other is LargerText && other.base == base;

  @override
  int get hashCode => Object.hash(LargerText, base);
}

/// Puts the larger text over [child] where the account chose it ([on]), on
/// top of what stands above it.
class LargeTextScope extends StatelessWidget {
  const LargeTextScope({required this.on, required this.child, super.key});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: on ? LargerText(MediaQuery.textScalerOf(context)) : null,
    ),
    child: child,
  );
}
