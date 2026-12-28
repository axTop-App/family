import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/features/admin/account_action.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the page says where the server fetched no picture.
void main() {
  final l = lookupAppLocalizations(const Locale('de'));

  test('every reason has its own sentence', () {
    final said = {
      for (final reason in gravatarReasons)
        reason: gravatarErrorText(l, reason, 'gravatar.com'),
    };

    expect(said.values.toSet(), hasLength(gravatarReasons.length));
    expect(
      said['gravatar_unreachable'],
      'gravatar.com war nicht erreichbar. Bitte später noch einmal versuchen.',
    );
    expect(
      said['gravatar_too_large'],
      'Das Bild bei gravatar.com ist zu groß.',
    );
    expect(said['no_email'], l.profileGravatarNeedsEmail);
  });

  test('a service without a name is called Gravatar', () {
    expect(
      gravatarErrorText(l, 'gravatar_not_image', null),
      'Gravatar hat kein gültiges Bild geliefert.',
    );
  });

  test('a refusal without a reason counts as too many', () {
    expect(gravatarErrorText(l, null, null), l.profileGravatarRateLimited);
  });
}
