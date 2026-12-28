import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/account/own_devices.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/members/member_pictures.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

const prompt = VaultPrompt(title: 'Verwaltung', subtitle: 'Wer ist da?');

const ada = OwnProfile(
  id: 1,
  username: 'ada',
  displayName: 'Ada',
  avatarColor: '#0891B2',
);

const jpeg = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';
const png = 'data:image/png;base64,iVBORw0KGgo=';

OwnProfileDraft draftOf(
  OwnProfile profile, {
  String? displayName,
  String? avatarColor,
  String? avatarData,
  bool noPicture = false,
  String? phone,
  String? email,
  DateTime? birthDate,
  bool? birthYearUnknown,
  bool noBirthDate = false,
}) => OwnProfileDraft(
  displayName: displayName ?? profile.displayName,
  avatarColor: avatarColor ?? profile.avatarColor,
  avatarData: noPicture ? null : avatarData ?? profile.avatarData,
  phone: phone ?? profile.phone ?? '',
  email: email ?? profile.email ?? '',
  birthDate: noBirthDate ? null : birthDate ?? profile.birthDate,
  birthYearUnknown: birthYearUnknown ?? profile.birthYearUnknown,
);

void main() {
  group('what the server says of the account', () {
    test('is read with all it holds', () {
      final profile = OwnProfile.fromJson({
        'id': 4,
        'username': 'mia',
        'display_name': 'Mia',
        'avatar_color': '#EC4899',
        'phone': '+49 221 1',
        'email': 'mia@example.org',
        'birth_date': '2000-03-09',
        'birth_year_unknown': true,
      });

      expect(profile.id, 4);
      expect(profile.username, 'mia');
      expect(profile.displayName, 'Mia');
      expect(profile.avatarColor, '#EC4899');
      expect(profile.phone, '+49 221 1');
      expect(profile.email, 'mia@example.org');
      expect(profile.birthDate, DateTime.utc(2000, 3, 9));
      expect(profile.birthYearUnknown, isTrue);
    });

    test('leaves empty what is not there', () {
      final profile = OwnProfile.fromJson({
        'id': 4,
        'username': 'mia',
        'display_name': 'Mia',
        'avatar_color': '#EC4899',
        'phone': null,
        'email': '  ',
        'birth_date': null,
        'birth_year_unknown': true,
      });

      expect(profile.phone, isNull);
      expect(profile.email, isNull);
      expect(profile.birthDate, isNull);
      // A year can only be unknown where there is a day.
      expect(profile.birthYearUnknown, isFalse);
      expect(profile.avatarData, isNull);
      expect(profile.gravatar, isNull);
    });

    test('carries the picture, and the service beside it', () {
      final profile = OwnProfile.fromJson({
        'id': 4,
        'username': 'mia',
        'display_name': 'Mia',
        'avatar_color': '#EC4899',
        'avatar_data': jpeg,
      }, gravatar: GravatarOffer.fromMe({'gravatarAvailable': true}));

      expect(profile.avatarData, jpeg);
      expect(profile.gravatar, isNotNull);
      expect(profile.gravatar!.host, isNull);
    });

    test('offers the service only where the server says so', () {
      expect(GravatarOffer.fromMe({}), isNull);
      expect(
        GravatarOffer.fromMe({
          'gravatarAvailable': false,
          'gravatarHost': 'gravatar.com',
        }),
        isNull,
      );
      expect(
        GravatarOffer.fromMe({
          'gravatarAvailable': true,
          'gravatarHost': 'gravatar.com',
        })!.host,
        'gravatar.com',
      );
    });
  });

  group('what a change sends', () {
    test('nothing where nothing changed', () {
      expect(draftOf(ada).changes(ada), isEmpty);
    });

    test('only the name', () {
      expect(draftOf(ada, displayName: ' Ada L. ').changes(ada), {
        'display_name': 'Ada L.',
      });
    });

    test('a new picture, and its removal as null', () {
      const held = OwnProfile(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#0891B2',
        avatarData: png,
      );

      expect(draftOf(held).changes(held), isEmpty);
      expect(draftOf(ada, avatarData: jpeg).changes(ada), {
        'avatar_data': jpeg,
      });
      expect(draftOf(held, avatarData: jpeg).changes(held), {
        'avatar_data': jpeg,
      });
      expect(draftOf(held, noPicture: true).changes(held), {
        'avatar_data': null,
      });
    });

    test('a colour that is only written differently is the same', () {
      const held = OwnProfile(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#0891b2',
      );

      expect(draftOf(held, avatarColor: '#0891B2').changes(held), isEmpty);
      expect(draftOf(held, avatarColor: '#EF4444').changes(held), {
        'avatar_color': '#EF4444',
      });
    });

    test('a phone number and an address, and their removal', () {
      const held = OwnProfile(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#0891B2',
        phone: '123',
        email: 'ada@example.org',
      );

      expect(draftOf(ada, phone: ' 123 ', email: 'a@b.c').changes(ada), {
        'phone': '123',
        'email': 'a@b.c',
      });
      expect(draftOf(held, phone: '', email: ' ').changes(held), {
        'phone': '',
        'email': '',
      });
      expect(draftOf(held).changes(held), isEmpty);
    });

    test('a birthday with its year', () {
      final draft = draftOf(ada, birthDate: DateTime.utc(1990, 12, 10));

      expect(draft.changes(ada), {
        'birth_date': '1990-12-10',
        'birth_year_unknown': false,
      });
    });

    test('a birthday without its year', () {
      final draft = draftOf(
        ada,
        birthDate: DateTime.utc(1990, 12, 10),
        birthYearUnknown: true,
      );

      expect(draft.changes(ada), {
        'birth_date': '1990-12-10',
        'birth_year_unknown': true,
      });
    });

    test('a birthday that is taken away', () {
      final held = OwnProfile(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#0891B2',
        birthDate: DateTime.utc(1990, 12, 10),
      );

      expect(draftOf(held, noBirthDate: true).changes(held), {
        'birth_date': null,
      });
      expect(draftOf(held).changes(held), isEmpty);
    });

    test('the year alone, and the year becoming known or unknown', () {
      final held = OwnProfile(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#0891B2',
        birthDate: DateTime.utc(1990, 12, 10),
      );
      final yearless = OwnProfile(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#0891B2',
        birthDate: DateTime.utc(2000, 12, 10),
        birthYearUnknown: true,
      );

      expect(
        draftOf(held, birthDate: DateTime.utc(1991, 12, 10)).changes(held),
        {'birth_date': '1991-12-10', 'birth_year_unknown': false},
      );
      expect(draftOf(held, birthYearUnknown: true).changes(held), {
        'birth_date': '1990-12-10',
        'birth_year_unknown': true,
      });
      expect(draftOf(yearless, birthYearUnknown: false).changes(yearless), {
        'birth_date': '2000-12-10',
        'birth_year_unknown': false,
      });
      // Without a year the year the picker happened to give says nothing.
      expect(
        draftOf(
          yearless,
          birthDate: DateTime.utc(1987, 12, 10),
        ).changes(yearless),
        isEmpty,
      );
    });
  });

  group('the form for a new password', () {
    test('can be sent when everything fits', () {
      expect(passwordProblems('old', '12345678', '12345678'), isEmpty);
    });

    test('names every field that is missing', () {
      expect(passwordProblems('', '', ''), {
        'current': PasswordProblem.missing,
        'next': PasswordProblem.missing,
        'again': PasswordProblem.missing,
      });
    });

    test('wants eight characters', () {
      expect(passwordProblems('old', '1234567', '1234567'), {
        'next': PasswordProblem.tooShort,
      });
    });

    test('wants the same twice', () {
      expect(passwordProblems('old', '12345678', '12345679'), {
        'again': PasswordProblem.mismatch,
      });
    });
  });

  group('with the administration', () {
    late FakeServer server;
    late FakeVault vault;
    late MemorySessionStore store;
    late AppDatabase db;

    /// How often the app asked for a sync after a change.
    var syncs = 0;

    setUp(() {
      syncs = 0;
      server = FakeServer()..role = 'admin';
      vault = FakeVault();
      db = AppDatabase(NativeDatabase.memory());
      store = MemorySessionStore(
        Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          account: const Account(
            user: SessionUser(
              id: 1,
              username: 'ada',
              displayName: 'Ada',
              avatarColor: '#FF2D55',
              role: 'admin',
            ),
            modules: {'tasks': 'write'},
          ),
        ),
      );
    });

    tearDown(() => db.close());

    /// The app with the administration open, unless [open] says otherwise.
    Future<ProviderContainer> app({bool open = true}) async {
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          adminVaultProvider.overrideWithValue(vault),
          accountSyncProvider.overrideWithValue(() => syncs++),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      final unlock = container.read(adminUnlockProvider.notifier);
      await unlock.loaded;
      if (open) expect(await unlock.signIn('password', prompt), isNull);
      server.requests.clear();
      return container;
    }

    OwnAccount own(ProviderContainer c) => c.read(ownAccountProvider);
    AdminState admin(ProviderContainer c) => c.read(adminUnlockProvider);

    Future<AccountFailure> failure(Future<Object?> run) async {
      try {
        await run;
      } on AccountException catch (e) {
        return e.failure;
      }
      fail('nothing was refused');
    }

    group('the profile', () {
      test('is read as the server holds it', () async {
        server
          ..ownPhone = '+49 221 1'
          ..ownEmail = 'ada@example.org'
          ..ownBirthDate = '1990-12-10';
        final c = await app();

        final profile = await own(c).read();

        expect(profile.displayName, server.members.first['display_name']);
        expect(profile.phone, '+49 221 1');
        expect(profile.email, 'ada@example.org');
        expect(profile.birthDate, DateTime.utc(1990, 12, 10));
        expect(profile.birthYearUnknown, isFalse);
      });

      test('is not read while the administration is closed', () async {
        final c = await app(open: false);

        expect(await failure(own(c).read()), AccountFailure.locked);
        expect(server.requests, isEmpty);
      });

      test('sends only what changed', () async {
        final c = await app();
        final before = await own(c).read();

        final after = await own(c).save(before, draftOf(before, phone: '123'));

        expect(server.bodies['PATCH /auth/me/profile'], {'phone': '123'});
        expect(after.phone, '123');
        expect(server.ownPhone, '123');
      });

      test('sends nothing where nothing changed', () async {
        final c = await app();
        final before = await own(c).read();
        server.requests.clear();

        final after = await own(c).save(before, draftOf(before));

        expect(after, same(before));
        expect(server.requests, isEmpty);
      });

      test('shows the new name and colour at once', () async {
        final c = await app();
        final before = await own(c).read();

        await own(c).save(
          before,
          draftOf(before, displayName: 'Ada L.', avatarColor: '#EF4444'),
        );

        final user = c.read(authProvider).value!.account.user;
        expect(user.displayName, 'Ada L.');
        expect(user.avatarColor, '#EF4444');
        expect(store.session!.account.user.displayName, 'Ada L.');
        // Members and contacts follow with a sync.
        expect(syncs, 1);
      });

      test('keeps the change where the device cannot read it back', () async {
        final c = await app();
        final before = await own(c).read();
        server.failures.add((method: 'GET', path: '/auth/me', status: 503));

        final after = await own(c)
            .save(before, draftOf(before, displayName: 'Ada L.'));

        expect(after.displayName, 'Ada L.');
        expect(c.read(authProvider).value!.account.user.displayName, 'Ada');
      });

      test('shows a new picture everywhere at once, and its removal', () async {
        final c = await app();
        c.listen(memberPicturesProvider, (_, _) {});
        final before = await own(c).read();

        final after = await own(c)
            .save(before, draftOf(before, avatarData: png));
        await pumpEventQueue();

        expect(c.read(memberPicturesProvider)[after.id], isNotNull);

        await own(c).save(after, draftOf(after, noPicture: true));
        await pumpEventQueue();
        expect(c.read(memberPicturesProvider)[after.id], isNull);
      });

      test('keeps a birthday without its year', () async {
        final c = await app();
        final before = await own(c).read();

        final after = await own(c).save(
          before,
          draftOf(
            before,
            birthDate: DateTime.utc(1990, 12, 10),
            birthYearUnknown: true,
          ),
        );

        expect(after.birthDate, DateTime.utc(2000, 12, 10));
        expect(after.birthYearUnknown, isTrue);
        // What came back is what the form holds: nothing left to send.
        expect(draftOf(after).changes(after), isEmpty);
      });

      test('says that an address belongs to another account', () async {
        server
          ..role = 'member'
          ..takenEmails.add('taken@example.org');
        final c = await app();
        final before = await own(c).read();

        final refused = await failure(
          own(c).save(before, draftOf(before, email: 'taken@example.org')),
        );

        expect(refused, AccountFailure.emailTaken);
        expect(server.ownEmail, isNull);
      });

      test('says what else the server refuses, in its words', () async {
        final c = await app();
        final before = await own(c).read();

        try {
          await own(c).save(before, draftOf(before, phone: '1' * 101));
          fail('nothing was refused');
        } on AccountException catch (e) {
          expect(e.failure, AccountFailure.refused);
          expect(e.detail, contains('100'));
        }
      });

      test('says when the server cannot be reached', () async {
        final c = await app();
        final before = await own(c).read();
        server.offline = true;

        final refused = await failure(
          own(c).save(before, draftOf(before, phone: '123')),
        );

        expect(refused, AccountFailure.offline);
        expect(admin(c).stage, AdminStage.open);
      });

      test('forgets a sign-in the server ended', () async {
        final c = await app();
        final before = await own(c).read();
        server.browserSessions.clear();

        final refused = await failure(
          own(c).save(before, draftOf(before, phone: '123')),
        );

        expect(refused, AccountFailure.ended);
        expect(admin(c).stage, AdminStage.none);
        expect(vault.secret, isNull);
        // The device itself stays signed in.
        expect(c.read(authProvider).value, isNotNull);
      });
    });

    group('the picture', () {
      test('is read with what the server offers', () async {
        server
          ..ownAvatarData = png
          ..gravatarAvailable = true
          ..gravatarHost = 'gravatar.example';
        final c = await app();

        final profile = await own(c).read();

        expect(profile.avatarData, png);
        expect(profile.gravatar!.host, 'gravatar.example');
      });

      test('is sent with the other changes, and taken away', () async {
        server.gravatarAvailable = true;
        final c = await app();
        final before = await own(c).read();

        final after = await own(c)
            .save(before, draftOf(before, avatarData: jpeg));

        expect(server.bodies['PATCH /auth/me/profile'], {'avatar_data': jpeg});
        expect(server.ownAvatarData, jpeg);
        expect(after.avatarData, jpeg);
        // The answer does not say it; what was read stays.
        expect(after.gravatar, isNotNull);

        final gone = await own(c).save(after, draftOf(after, noPicture: true));

        expect(server.bodies['PATCH /auth/me/profile'], {'avatar_data': null});
        expect(server.ownAvatarData, isNull);
        expect(gone.avatarData, isNull);
      });

      test('is fetched for the saved address', () async {
        server
          ..gravatarAvailable = true
          ..ownEmail = 'Ada@Example.org'
          ..gravatarPicture = png;
        final c = await app();
        final before = await own(c).read();

        final after = await own(c).importGravatar(before);

        expect(server.bodies['POST /auth/me/avatar/gravatar'], {
          'email': 'Ada@Example.org',
        });
        expect(after.avatarData, png);
        expect(after.gravatar, isNotNull);
        expect(server.ownAvatarData, png);
        expect(syncs, 1);
      });

      test('is not fetched without a saved address', () async {
        server.gravatarAvailable = true;
        final c = await app();
        final before = await own(c).read();
        server.requests.clear();

        try {
          await own(c).importGravatar(before);
          fail('nothing was refused');
        } on AccountException catch (e) {
          expect(e.failure, AccountFailure.gravatar);
          expect(e.reason, 'no_email');
        }
        expect(server.requests, isEmpty);
      });

      Future<String?> refusedFor(ProviderContainer c) async {
        final before = await own(c).read();
        try {
          await own(c).importGravatar(before);
        } on AccountException catch (e) {
          if (e.failure != AccountFailure.gravatar) return e.failure.name;
          return e.reason;
        }
        fail('nothing was refused');
      }

      test('says why the server fetched nothing', () async {
        server
          ..gravatarAvailable = true
          ..ownEmail = 'ada@example.org';
        final c = await app();

        expect(await refusedFor(c), 'gravatar_not_found');
        expect(server.ownAvatarData, isNull);
        expect(syncs, 0);
      });

      test('does not take a failed fetch or many for no network', () async {
        server
          ..gravatarAvailable = true
          ..ownEmail = 'ada@example.org';
        final c = await app();
        const path = '/auth/me/avatar/gravatar';

        server.refusals.add((
          method: 'POST',
          path: path,
          status: 502,
          reason: 'gravatar_unreachable',
        ));
        expect(await refusedFor(c), 'gravatar_unreachable');

        server.refusals.add((
          method: 'POST',
          path: path,
          status: 429,
          reason: 'gravatar_rate_limited',
        ));
        expect(await refusedFor(c), 'gravatar_rate_limited');

        // A limit of the server as a whole says no reason.
        server.failures.add((method: 'POST', path: path, status: 429));
        expect(await refusedFor(c), 'gravatar_rate_limited');

        server.failures.add((method: 'POST', path: path, status: 503));
        expect(await refusedFor(c), 'offline');
      });

      test('says when the server cannot be reached', () async {
        server
          ..gravatarAvailable = true
          ..ownEmail = 'ada@example.org';
        final c = await app();
        final before = await own(c).read();
        server.offline = true;

        expect(
          await failure(own(c).importGravatar(before)),
          AccountFailure.offline,
        );
      });

      test('is not fetched while the administration is closed', () async {
        server.ownEmail = 'ada@example.org';
        final c = await app(open: false);
        const before = OwnProfile(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#0891B2',
          email: 'ada@example.org',
        );

        expect(
          await failure(own(c).importGravatar(before)),
          AccountFailure.locked,
        );
        expect(server.requests, isEmpty);
      });
    });

    group('the devices', () {
      OwnDevices devices(ProviderContainer c) => c.read(ownDevicesProvider);

      test('are read with the device, this one marked', () async {
        final c = await app(open: false);

        final list = await devices(c).list();

        expect([for (final d in list) d.name], ['Pixel', 'Tablet']);
        expect(list.first.current, isTrue);
        expect(list.last.current, isFalse);
        expect(list.last.platform, 'android');
        expect(list.last.lastUsedAt, DateTime.utc(2026, 12, 1, 9, 30));
      });

      test('another one is signed out without the administration', () async {
        final c = await app(open: false);
        final tablet = (await devices(c).list()).last;

        await devices(c).signOut(tablet);

        expect(server.otherDevices, isEmpty);
        expect(server.requests, contains('DELETE /auth/devices/9'));
      });

      test('one already gone counts as signed out', () async {
        final c = await app(open: false);
        final tablet = (await devices(c).list()).last;
        server.otherDevices.clear();

        await devices(c).signOut(tablet);
      });

      test('without a connection, it says so', () async {
        final c = await app(open: false);
        server.offline = true;

        expect(await failure(devices(c).list()), AccountFailure.offline);
      });

      test('a device the server no longer knows goes to the sign-in', () async {
        final c = await app(open: false);
        server.credential = 'ended-elsewhere';

        expect(await failure(devices(c).list()), AccountFailure.ended);
        expect(c.read(authProvider).value, isNull);
      });

      test('a pairing code comes with the administration, for the origin '
          'of the server', () async {
        final c = await app();
        final before = DateTime.now();

        final code = await devices(c).pair();

        expect(server.bodies['POST /auth/devices/pair'], {
          'server': 'https://yuvomi.test',
        });
        expect(code.code, server.pairingCodes.single);
        expect(code.link, startsWith('yuvomi://pair?server='));
        expect(code.qr, startsWith('data:image/svg+xml;base64,'));
        expect(
          code.deadline.difference(before),
          greaterThanOrEqualTo(pairingCodeLife),
        );
      });

      test('a pairing code needs the administration', () async {
        final c = await app(open: false);

        expect(await failure(devices(c).pair()), AccountFailure.locked);
        expect(server.pairingCodes, isEmpty);
      });

      test('only a member of the household gets one', () async {
        final c = await app();
        server.notMember = true;

        expect(await failure(devices(c).pair()), AccountFailure.notMember);
      });

      test('the code is grouped by five', () {
        expect(groupPairingCode('wpucxm4a6e'), 'WPUCX M4A6E');
        expect(groupPairingCode('ABCDEFGHIJKL'), 'ABCDE FGHIJ KL');
        expect(groupPairingCode('AB-CD EF'), 'ABCDE F');
      });
    });

    group('the second factor', () {
      test('is read as the server holds it', () async {
        final c = await app();
        server
          ..secondFactor = true
          ..recoveryCodes = ['A', 'B', 'C']
          ..twoFactorRequired = true;

        final status = await own(c).twoFactor();

        expect(status.enabled, isTrue);
        expect(status.pending, isFalse);
        expect(status.recoveryRemaining, 3);
        expect(status.required, isTrue);
      });

      test('is set up with a secret, a link and a QR code', () async {
        final c = await app();

        final setup = await own(c).setUpTwoFactor();

        expect(setup.secret, 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP');
        expect(setup.uri, startsWith('otpauth://totp/'));
        expect(setup.qr, startsWith('data:image/svg+xml;base64,'));
        expect(server.twoFactorPending, isTrue);
        expect(server.secondFactor, isFalse);
      });

      test('is switched on, and the device stays signed in', () async {
        final c = await app();
        final old = server.credential;
        await own(c).setUpTwoFactor();

        final on = await own(c).enableTwoFactor('123456');

        expect(on.codes, hasLength(10));
        expect(on.deviceLeft, isFalse);
        expect(server.secondFactor, isTrue);
        expect(server.credential, isNot(old));
        expect(c.read(authProvider).value!.credential, server.credential);
        expect(store.session!.credential, server.credential);
        expect(c.read(sessionEndedProvider), isFalse);
        expect(admin(c).stage, AdminStage.open);
      });

      test(
        'gives the codes also where the device could not sign in anew',
        () async {
          final c = await app();
          await own(c).setUpTwoFactor();
          server.dropped.add((method: 'POST', path: '/auth/devices'));

          final on = await own(c).enableTwoFactor('123456');

          expect(on.codes, hasLength(10));
          expect(on.deviceLeft, isTrue);
          expect(server.secondFactor, isTrue);
        },
      );

      test('says when a code is not right, and nothing changes', () async {
        final c = await app();
        final old = server.credential;
        await own(c).setUpTwoFactor();

        expect(
          await failure(own(c).enableTwoFactor('000000')),
          AccountFailure.invalidCode,
        );
        expect(server.secondFactor, isFalse);
        expect(c.read(authProvider).value!.credential, old);
      });

      test('says when it stands otherwise than the page thought', () async {
        final c = await app();

        expect(
          await failure(own(c).enableTwoFactor('123456')),
          AccountFailure.twoFactorStale,
        );
        server.secondFactor = true;
        expect(
          await failure(own(c).setUpTwoFactor()),
          AccountFailure.twoFactorStale,
        );
        server.secondFactor = false;
        expect(
          await failure(own(c).disableTwoFactor('123456')),
          AccountFailure.twoFactorStale,
        );
      });

      test(
        'gets new recovery codes, and the old ones no longer hold',
        () async {
          final c = await app();
          server
            ..secondFactor = true
            ..recoveryCodes = ['OLD-1', 'OLD-2'];

          final codes = await own(c).renewTwoFactorCodes('OLD-1');

          expect(codes, hasLength(10));
          expect(server.recoveryCodes, codes);
          expect(
            await failure(own(c).renewTwoFactorCodes('OLD-2')),
            AccountFailure.invalidCode,
          );
        },
      );

      test('is switched off with a recovery code', () async {
        final c = await app();
        server
          ..secondFactor = true
          ..recoveryCodes = ['OLD-1'];

        final status = await own(c).disableTwoFactor('OLD-1');

        expect(status.enabled, isFalse);
        expect(server.secondFactor, isFalse);
        expect(server.bodies['POST /auth/2fa/disable'], {'code': 'OLD-1'});
      });

      test('stays on where the household wants it', () async {
        final c = await app();
        server
          ..secondFactor = true
          ..twoFactorRequired = true;

        expect(
          await failure(own(c).disableTwoFactor('123456')),
          AccountFailure.twoFactorRequired,
        );
        expect(server.secondFactor, isTrue);
      });

      test('says when there were too many tries, not that the network is '
          'gone', () async {
        final c = await app();
        server.secondFactor = true;
        server.failures.add((
          method: 'POST',
          path: '/auth/2fa/disable',
          status: 429,
        ));

        expect(
          await failure(own(c).disableTwoFactor('123456')),
          AccountFailure.tooManyTries,
        );
      });

      test('needs the network and the open administration', () async {
        final c = await app();
        server.offline = true;
        expect(await failure(own(c).twoFactor()), AccountFailure.offline);

        final closed = await app(open: false);
        server.offline = false;
        expect(await failure(own(closed).twoFactor()), AccountFailure.locked);
      });
    });

    group('a new password', () {
      test('keeps the device signed in', () async {
        final c = await app();
        final old = server.credential;

        await own(c).changePassword(current: 'password', next: 'new-secret-1');

        expect(server.password, 'new-secret-1');
        expect(server.credential, isNot(old));
        expect(c.read(authProvider).value!.credential, server.credential);
        expect(store.session!.credential, server.credential);
        expect(c.read(sessionEndedProvider), isFalse);
        expect(admin(c).stage, AdminStage.open);
      });

      test('signs the device in under its name and number', () async {
        server.deviceName = 'Handy von Ada';
        final c = await app();

        await own(c).changePassword(current: 'password', next: 'new-secret-1');

        expect(server.bodies['POST /auth/devices'], {
          'name': 'Handy von Ada',
          'platform': 'android',
          'device_id': 'test-device',
        });
      });

      test('names the device where the server does not say', () async {
        final c = await app();
        server.failures.add((
          method: 'GET',
          path: '/auth/devices',
          status: 503,
        ));

        await own(c).changePassword(current: 'password', next: 'new-secret-1');

        expect(server.bodies['POST /auth/devices']!['name'], 'Android');
      });

      test('lets the device work on with what it holds', () async {
        final c = await app();
        await db.writeMeta('kept', 'yes');

        await own(c).changePassword(current: 'password', next: 'new-secret-1');
        final api = c.read(apiClientProvider)!;

        expect(await fetchAccount(api), isNotNull);
        expect(await db.readMeta('kept'), 'yes');
      });

      test('is refused with a wrong current password', () async {
        final c = await app();
        final old = server.credential;

        final refused = await failure(
          own(c).changePassword(current: 'wrong', next: 'new-secret-1'),
        );

        expect(refused, AccountFailure.wrongPassword);
        expect(server.password, 'password');
        expect(server.credential, old);
        expect(c.read(authProvider).value!.credential, old);
        expect(server.requests, isNot(contains('POST /auth/devices')));
      });

      test('is not sent while the administration is closed', () async {
        final c = await app(open: false);

        final refused = await failure(
          own(c).changePassword(current: 'password', next: 'new-secret-1'),
        );

        expect(refused, AccountFailure.locked);
        expect(server.requests, isNot(contains('PATCH /auth/me/password')));
      });

      test(
        'does not sign the device out for the credential it replaces',
        () async {
          final c = await app();
          server.onRequest = (request) async {
            if (request != 'POST /auth/devices') return;
            // A sync that ran into the old credential meanwhile.
            await c.read(authProvider.notifier).sessionEnded();
          };

          await own(c)
              .changePassword(current: 'password', next: 'new-secret-1');
          // And one whose answer came late.
          await c.read(authProvider.notifier).sessionEnded();

          expect(c.read(authProvider).value!.credential, server.credential);
          expect(c.read(sessionEndedProvider), isFalse);
          expect(admin(c).stage, AdminStage.open);
        },
      );

      test('says when the device could not sign in anew', () async {
        final c = await app();
        final old = server.credential;
        server.dropped.add((method: 'POST', path: '/auth/devices'));

        final refused = await failure(
          own(c).changePassword(current: 'password', next: 'new-secret-1'),
        );

        expect(refused, AccountFailure.deviceLeft);
        expect(server.password, 'new-secret-1');
        expect(c.read(authProvider).value!.credential, old);
        // From here on the refusal of the server counts again.
        await c.read(authProvider.notifier).sessionEnded();
        expect(c.read(authProvider).value, isNull);
        expect(c.read(sessionEndedProvider), isTrue);
      });

      test('says when the server cannot be reached', () async {
        final c = await app();
        final old = server.credential;
        server.offline = true;

        final refused = await failure(
          own(c).changePassword(current: 'password', next: 'new-secret-1'),
        );

        expect(refused, AccountFailure.offline);
        expect(server.password, 'password');
        expect(c.read(authProvider).value!.credential, old);
      });
    });

    group('the sign-in of the device', () {
      test('takes changes one after the other', () async {
        final c = await app();
        final auth = c.read(authProvider.notifier);
        const account = Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada L.',
            avatarColor: '#EF4444',
            role: 'admin',
          ),
          modules: {'tasks': 'write'},
        );

        await Future.wait([
          auth.updateAccount(account),
          auth.replaceCredential(() async => 'new-credential'),
          auth.updateDisabledModules({'meals'}),
        ]);

        final session = c.read(authProvider).value!;
        expect(session.account.user.displayName, 'Ada L.');
        expect(session.credential, 'new-credential');
        expect(session.disabledModules, {'meals'});
        expect(store.session!.credential, 'new-credential');
        expect(store.session!.disabledModules, {'meals'});
      });

      test('keeps its credential where the new one never came', () async {
        final c = await app();
        final auth = c.read(authProvider.notifier);
        final old = c.read(authProvider).value!.credential;

        await expectLater(
          auth.replaceCredential(() async => throw StateError('no')),
          throwsStateError,
        );

        expect(c.read(authProvider).value!.credential, old);
      });
    });
  });
}
