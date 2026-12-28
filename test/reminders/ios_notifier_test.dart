import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/reminders/local_reminder_notifier.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_notifier.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_en.dart';

ReminderNotification _notification({required bool completable}) =>
    ReminderNotification(
      id: 7,
      title: 'Aufgaben',
      body: 'Müll rausbringen',
      channel: ReminderChannel.tasks,
      payload: '{}',
      completable: completable,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> calls;
  late Object? Function(MethodCall call) answer;
  late AppLocalizations texts;
  late LocalReminderNotifier notifier;

  Map<Object?, Object?> sent(String method) =>
      calls.lastWhere((call) => call.method == method).arguments
          as Map<Object?, Object?>;

  /// The answers of each kind of notification, as the system was told.
  Map<Object?, List<Object?>> categories() => {
    for (final category
        in sent('initialize')['notificationCategories'] as List<Object?>)
      (category as Map)['identifier']: [
        for (final action in category['actions'] as List<Object?>)
          (action as Map)['title'],
      ],
  };

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    calls = [];
    answer = (_) => true;
    texts = AppLocalizationsDe();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer(call);
    });
    notifier = LocalReminderNotifier(texts: () => texts);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('the start asks for no permission and names the answers', () async {
    await notifier.init();

    final given = sent('initialize');
    expect(given['requestAlertPermission'], isFalse);
    expect(given['requestSoundPermission'], isFalse);
    expect(given['requestBadgePermission'], isFalse);
    expect(categories(), {
      'reminder_completable': ['Erledigt', 'Später'],
      'reminder': ['Später'],
    });
  });

  test('the answers follow the language once the plan is made anew', () async {
    await notifier.init();
    texts = AppLocalizationsEn();
    await notifier.prepare();

    expect(categories()['reminder_completable'], ['Done', 'Later']);
  });

  test('only a task offers to be ticked off', () async {
    await notifier.init();

    for (final (completable, category) in [
      (true, 'reminder_completable'),
      (false, 'reminder'),
    ]) {
      await notifier.schedule(
        _notification(completable: completable),
        DateTime.now().add(const Duration(hours: 1)),
        exact: true,
      );
      final details = sent('zonedSchedule')['platformSpecifics'] as Map;
      expect(details['categoryIdentifier'], category);
      expect(details['presentBanner'], isTrue);
      expect(details['presentSound'], isTrue);
    }
  });

  test(
    'the times are exact, and the permission is the one the person gave',
    () async {
      for (final enabled in [true, false]) {
        answer = (_) => {'isEnabled': enabled};
        final rights = await notifier.permissions();
        expect(rights.notifications, enabled);
        expect(rights.exactTiming, isTrue);
      }
    },
  );

  test('asking wants the notification and its sound, no badge', () async {
    answer = (_) => false;
    expect(await notifier.requestPermission(), isFalse);

    final asked = sent('requestPermissions');
    expect(asked['alert'], isTrue);
    expect(asked['sound'], isTrue);
    expect(asked['badge'], isFalse);
  });
}
