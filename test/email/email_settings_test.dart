import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/email/email_settings.dart';

/// What the app reads of the SMTP access and what it would send.
void main() {
  test('the answer of the server is read, unknown values as it reads them', () {
    final config = EmailConfig.of({
      'host': 'smtp.example.org',
      'port': 465,
      'secure': 'tls1.3',
      'user': 'u',
      'fromAddress': 'a@b.de',
      'fromName': 'Familie',
      'passwordSet': true,
      'configured': true,
      'envControlled': {'host': true, 'port': false, 'pass': true},
    });
    expect(config.security, EmailSecurity.starttls);
    expect(config.port, 465);
    expect(config.fromEnvironment, {EmailField.host, EmailField.pass});
    expect(EmailConfig.of(null).configured, isFalse);
    expect(EmailConfig.of({'port': '2525'}).port, 2525);
  });

  test('unchanged entries send nothing new and keep the password', () {
    const loaded = EmailConfig(
      host: 'smtp.example.org',
      fromAddress: 'a@b.de',
      passwordSet: true,
    );
    final draft = EmailDraft.of(loaded);
    expect(draft.changed, isFalse);
    expect(draft.check(), isNull);
    expect(draft.body.containsKey('pass'), isFalse);
    expect(draft.body['port'], 587);
  });

  test('port and sender are checked as the web app does', () {
    EmailDraftProblem? check({String port = '587', String from = ''}) =>
        EmailDraft(
          loaded: const EmailConfig(),
          port: port,
          fromAddress: from,
        ).check();
    for (final port in ['', '0', '65536', '25.5', 'abc']) {
      expect(check(port: port), EmailDraftProblem.portInvalid, reason: port);
    }
    expect(check(port: ' 25 '), isNull);
    expect(check(from: ''), isNull);
    expect(check(from: 'a@b'), isNull);
    for (final from in ['yuvomi', 'a b@c.de', 'a@@b.de']) {
      expect(check(from: from), EmailDraftProblem.fromInvalid, reason: from);
    }
  });

  test('a locked field is neither checked nor sent', () {
    const loaded = EmailConfig(
      fromEnvironment: {EmailField.port, EmailField.fromAddress},
    );
    const draft = EmailDraft(
      loaded: loaded,
      port: 'kaputt',
      fromAddress: 'kaputt',
      password: 'p',
    );
    expect(draft.check(), isNull);
    expect(draft.body.keys, isNot(contains('port')));
    expect(draft.body.keys, isNot(contains('fromAddress')));
    expect(draft.body['pass'], 'p');
    expect(draft.changed, isTrue);
  });
}
