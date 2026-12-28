import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/notifications/notification_channels.dart';

/// What the app reads from a channel and checks before it sends one.
void main() {
  test('the stored reason of a failure is read, never shown as it is', () {
    ChannelProblem of(String text) => ChannelError.of(text).problem;
    expect(of('Gotify authentication failed.'), ChannelProblem.authRejected);
    expect(
      of('ntfy topic or endpoint was not found.'),
      ChannelProblem.notFound,
    );
    expect(of('Webhook endpoint was not found.'), ChannelProblem.notFound);
    expect(ChannelError.of('ntfy returned HTTP 429').detail, '429');
    expect(of('ECONNREFUSED'), ChannelProblem.unreachable);
    expect(ChannelError.of('ENOTFOUND').detail, 'ENOTFOUND');
    expect(
      of(
        'Email is not configured. Set up SMTP in Settings before using an '
        'email channel.',
      ),
      ChannelProblem.noSmtp,
    );
    expect(of('Email delivery timed out.'), ChannelProblem.timeout);
    expect(
      of('Notification target response exceeds the 1 MB limit.'),
      ChannelProblem.tooLarge,
    );
    expect(
      of('The test notification could not be delivered.'),
      ChannelProblem.unknown,
    );
  });

  test('a webhook template is checked as the server does', () {
    expect(templateProblem(''), isNull);
    expect(templateProblem('{"t": "{{title}}", "b": "{{ body }}"}'), isNull);
    // The sample holds quotes and a line break: they must stay inside a
    // string of the template.
    expect(
      templateProblem('{"t": {{title}}}'),
      ChannelDraftProblem.templateInvalid,
    );
    expect(
      templateProblem('{"t": "{{when}}"}'),
      ChannelDraftProblem.templatePlaceholder,
    );
    expect(templateProblem('kein json'), ChannelDraftProblem.templateInvalid);
  });

  test('a change keeps the stored secret, unless ntfy is let in anew', () {
    final channel = NotificationChannel.of({
      'id': 1,
      'provider': 'ntfy',
      'name': 'Handy',
      'enabled': true,
      'scope': 'household',
      'config': {
        'baseUrl': 'https://ntfy.example.org',
        'topic': 'familie',
        'priority': 'high',
        'authType': 'token',
      },
      'secretSet': true,
    })!;
    final kept = ChannelDraft.of(channel);
    expect(kept.check(), isNull);
    expect(kept.body.containsKey('secrets'), isFalse);
    expect(kept.body.containsKey('provider'), isFalse);
    expect(kept.changed, isFalse);

    final basic = ChannelDraft(
      service: ChannelService.ntfy,
      name: 'Handy',
      baseUrl: channel.baseUrl,
      topic: channel.topic,
      ntfyAuth: NtfyAuth.basic,
      editing: channel,
    );
    expect(basic.check(), ChannelDraftProblem.loginMissing);
  });

  test('the body holds the fields of its service only', () {
    const gotify = ChannelDraft(
      service: ChannelService.gotify,
      name: ' Küche ',
      baseUrl: 'https://gotify.example.org',
      token: 'app',
      gotifyPriority: 8,
    );
    expect(gotify.check(), isNull);
    expect(gotify.body, {
      'provider': 'gotify',
      'name': 'Küche',
      'enabled': true,
      'config': {'baseUrl': 'https://gotify.example.org', 'priority': 8},
      'secrets': {'appToken': 'app'},
    });

    const mail = ChannelDraft(
      service: ChannelService.email,
      name: 'Mail',
      toAddress: 'anna@example.org',
    );
    expect(mail.check(), isNull);
    expect(mail.body['config'], {'toAddress': 'anna@example.org'});

    for (final address in ['anna', 'a@b', 'a@@b.de', 'a b@c.de', 'a@b.de;c']) {
      expect(
        ChannelDraft(
          service: ChannelService.email,
          name: 'Mail',
          toAddress: address,
        ).check(),
        ChannelDraftProblem.addressInvalid,
        reason: address,
      );
    }
  });
}
