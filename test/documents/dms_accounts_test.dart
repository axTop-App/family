import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/documents/dms_accounts.dart';

void main() {
  test('an account reads the list row; the token never shows', () {
    final account = DmsAccount.of({
      'id': 4,
      'provider': 'papra',
      'name': 'Papra',
      'base_url': 'http://papra.example.org',
      'org_id': 'org-1',
      'created_at': '2026-12-12T11:14:33Z',
      'last_check': null,
      'has_token': true,
    })!;
    expect(account.provider, DmsProvider.papra);
    expect(account.org, 'org-1');
    expect(account.lastCheck, isNull);
    expect(DmsAccount.of({'name': 'ohne id'}), isNull);
  });

  test('a test reads ok, status and why it could not reach', () {
    final ok = DmsCheck.of({
      'data': {'ok': true, 'status': 200},
    });
    expect((ok.ok, ok.status, ok.detail), (true, 200, null));
    final refused = DmsCheck.of({
      'data': {
        'ok': false,
        'status': 0,
        'reason': 'remote_unreachable',
        'detail': 'ECONNREFUSED',
      },
    });
    expect((refused.ok, refused.detail), (false, 'ECONNREFUSED'));
  });

  test('the organisation goes only with Papra', () {
    const paperless = DmsDraft(
      provider: DmsProvider.paperless,
      name: ' Archiv ',
      url: 'https://p.example',
      token: 't',
      org: 'liegen geblieben',
    );
    expect(paperless.complete, isTrue);
    expect(paperless.body, {
      'provider': 'paperless',
      'name': 'Archiv',
      'base_url': 'https://p.example',
      'api_token': 't',
    });
    const papra = DmsDraft(
      provider: DmsProvider.papra,
      name: 'P',
      url: 'https://p.example',
      token: 't',
    );
    expect(papra.complete, isFalse);
  });
}
