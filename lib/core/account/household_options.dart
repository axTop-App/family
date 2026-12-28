import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../budget/budget.dart' show budgetModeKey;
import '../health/cycle.dart' show cycleShownKey;
import '../providers.dart';
import '../schedule/schedule_presets.dart' show scheduleHiddenTemplatesKey;
import '../tasks/subtask_display.dart'
    show subtasksExpandedKey, taskCreatorShownKey;
import '../sync/sync_controller.dart';
import '../today/countdowns.dart' show countdownGraceDefault, countdownGraceKey;
import 'own_account.dart';
import 'own_defaults.dart' show eventLengthKey;

/// The quick-start templates of the shift plan in the web app, by the key
/// the server keeps.
const scheduleTemplates = ['work', 'school', 'university'];

/// The lengths of a new event the web app offers, in minutes.
const eventLengths = [15, 30, 45, 60, 90, 120];

/// What an instance is called while no admin has named it.
const defaultAppName = 'Yuvomi';

/// The longest name of the instance the field takes, as the web app's;
/// the server takes up to 100 characters.
const maxAppNameLength = 60;

/// The longest grace period of an expired countdown, in days.
const maxCountdownGraceDays = 90;

/// The grace period as typed, as the web app reads it: a whole number from
/// 0 to [maxCountdownGraceDays]; `null` for anything else, an empty field
/// too, since 0 is no default here but makes every expired one go.
int? parseGraceDays(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final days = num.tryParse(trimmed);
  if (days == null || !days.isFinite) return null;
  final whole = days.truncate();
  return whole < 0 || whole > maxCountdownGraceDays ? null : whole;
}

/// What an admin sets for the whole household in the parts of the web
/// app, as `GET /preferences` names it; where a value is missing, the
/// server's default.
class HouseholdOptions {
  const HouseholdOptions({
    this.personalBudgets = false,
    this.cycle = true,
    this.paymentTasks = false,
    this.subtasksExpanded = false,
    this.showCreator = false,
    this.hiddenTemplates = const {},
    this.eventLength = 60,
    this.graceDays = countdownGraceDefault,
    this.appName = defaultAppName,
  });

  factory HouseholdOptions.of(Map<String, dynamic> data) => HouseholdOptions(
    personalBudgets: data['budget_mode'] == 'personal',
    cycle: data['health_cycle_enabled'] != false,
    paymentTasks: data['housekeeping_payment_tasks'] == true,
    subtasksExpanded: data['tasks_subtasks_expanded'] == true,
    showCreator: data['tasks_show_creator'] == true,
    hiddenTemplates: switch (data['schedule_hidden_templates']) {
      final List<dynamic> keys => keys.whereType<String>().toSet(),
      _ => const {},
    },
    eventLength: switch (data['calendar_default_duration']) {
      final num minutes when minutes > 0 => minutes.toInt(),
      _ => 60,
    },
    graceDays: switch (data['countdown_grace_days']) {
      final int days when days >= 0 => days,
      _ => countdownGraceDefault,
    },
    appName: switch (data['app_name']) {
      final String name when name.trim().isNotEmpty => name.trim(),
      _ => defaultAppName,
    },
  );

  /// `budget_mode` `personal`: each member has private entries and shares
  /// what counts for the household.
  final bool personalBudgets;

  /// `health_cycle_enabled`: the household offers the cycle.
  final bool cycle;

  /// `housekeeping_payment_tasks`: checking in makes a task to pay.
  final bool paymentTasks;

  /// `tasks_subtasks_expanded`: the task list shows subtasks open.
  final bool subtasksExpanded;

  /// `tasks_show_creator`: the tasks say who set them up.
  final bool showCreator;

  /// `schedule_hidden_templates`: the quick-start templates not offered.
  final Set<String> hiddenTemplates;

  /// `calendar_default_duration`: minutes a new event lasts.
  final int eventLength;

  /// `countdown_grace_days`: days an expired countdown stays on the
  /// overview.
  final int graceDays;

  /// `app_name`: what the instance is called; the server's own name while
  /// no admin has set one.
  final String appName;

  /// What to send to show or hide one template: the whole list, in the
  /// order the web app has them.
  Map<String, Object?> showTemplate(String key, bool shown) => {
    'schedule_hidden_templates': [
      for (final template in scheduleTemplates)
        if (template == key ? !shown : hiddenTemplates.contains(template))
          template,
    ],
  };
}

/// Reads the household's options and saves one with the administration.
class HouseholdOptionsService {
  HouseholdOptionsService(this._ref);

  final Ref _ref;

  Future<HouseholdOptions> read() async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    try {
      return HouseholdOptions.of(_data(await api.get('/preferences')));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
  }

  /// Sends [change] and keeps what the app knows of the answer: the
  /// budget mode, whether the cycle shows for this person and the length
  /// of a new event; then syncs.
  Future<HouseholdOptions> save(Map<String, Object?> change) async {
    final answer = await _ref
        .read(ownAccountProvider)
        .administered((api) => api.put('/preferences', body: change));
    final data = _data(answer);
    final options = HouseholdOptions.of(data);
    final db = _ref.read(databaseProvider);
    await db.writeMeta(
      budgetModeKey,
      options.personalBudgets ? 'personal' : 'shared',
    );
    if (data['health_cycle_effective'] case final bool shown) {
      await db.writeMeta(cycleShownKey, shown ? '1' : '0');
    }
    await db.writeMeta(eventLengthKey, '${options.eventLength}');
    await db.writeMeta(
      scheduleHiddenTemplatesKey,
      jsonEncode(options.hiddenTemplates.toList()..sort()),
    );
    await db.writeMeta(
      subtasksExpandedKey,
      options.subtasksExpanded ? '1' : '0',
    );
    if (data.containsKey('tasks_show_creator')) {
      await db.writeMeta(taskCreatorShownKey, options.showCreator ? '1' : '0');
    }
    if (data.containsKey('countdown_grace_days')) {
      await db.writeMeta(countdownGraceKey, '${options.graceDays}');
    }
    unawaited(_ref.read(syncProvider.notifier).syncNow());
    return options;
  }

  Map<String, dynamic> _data(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> ? data : const {};
  }
}

final householdOptionsProvider = Provider<HouseholdOptionsService>(
  HouseholdOptionsService.new,
);
