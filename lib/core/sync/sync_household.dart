part of 'sync_engine.dart';

/// Reading what belongs to the household as a whole: its members, the notes
/// of the day, the weather and its settings.
extension SyncHousehold on SyncEngine {
  /// The members with their pictures. A failure keeps what the device
  /// holds and does not fail the run.
  Future<void> _readMembers() async {
    try {
      await pullMembers(api, db);
      await _touch(AreaStore.readAtKey(membersArea));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
    }
  }

  Future<void> _readDayNotes() async {
    final Object? answer;
    try {
      answer = await api.get('/dashboard');
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      return;
    }
    // A paired display may read neither the pantry nor the household
    // help; the answer for a wall names what of them hangs there (#1903).
    // Without it the rest still counts.
    WallNotes? wall;
    if (api.display) {
      try {
        wall = WallNotes.fromOverview(
          await api.get('/dashboard', query: {'audience': 'household'}),
          dayOfClock(clock()),
        );
      } on ApiException catch (e) {
        if (e.kind == ApiErrorKind.unauthorized) rethrow;
      }
    }
    final notes = DayNotes.fromOverview(answer, wall: wall).encode();
    await db.transaction(() async {
      if (await db.readMeta(dayNotesKey) != notes) {
        await db.writeMeta(dayNotesKey, notes);
      }
      await _touch(_dayNotesReadAtKey);
    });
  }

  /// The weather for "Today". Gone where the household has none set up;
  /// where the provider or the connection failed, the last one stays.
  Future<void> _readWeather() => pullWeather(api, db, clock());

  /// Nothing else depends on this read, so its failure does not fail the
  /// run: the zone known so far goes on applying, and without one the
  /// device's own.
  Future<void> _readHouseholdZone() async {
    final Object? answer;
    try {
      answer = await api.get('/preferences');
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      return;
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return;
    final zone = data['timezone_effective'];
    final approval = data['rewards_require_approval'];
    final disabled = data['disabled_modules'];
    final hidden = data['hidden_modules'];
    final order = data['module_order'];
    final bar = data[barOrderKey];
    final dateFormat = data['date_format'];
    final timeFormat = data['time_format'];
    final weekStart = data['week_start'];
    final grace = data[countdownGraceKey];
    final eventReminders = data['calendar_default_reminders'];
    final assignMe = data['calendar_default_assign_me'];
    final eventLength = data['calendar_default_duration'];
    final eventTarget = data[eventTargetKey];
    final taskVisibility = data[taskVisibilityKey];
    final taskLocked = data[taskLockedKey];
    final taskTarget = data[taskTargetKey];
    final currency = data['currency'];
    final budgetMode = data[budgetModeKey];
    final cycleShown = data[cycleShownKey];
    final hiddenTemplates = data[scheduleHiddenTemplatesKey];
    final subtasksOpen = data[subtasksExpandedKey];
    final creatorShown = data[taskCreatorShownKey];
    final mealsShown = data['visible_meal_types'];
    final mealNames = data['meal_type_names'];
    await db.transaction(() async {
      // A wall display's own settings, for its night hours; every other
      // account reads `null`, and so does a display an admin set none for.
      // And whether the server has screensaver photos for this account.
      await keepScreensaverPreferences(db, data);
      // Larger text is the account's own; a server that does not name it
      // has no such choice.
      await _keepSetting(largeTextKey, largeTextHeld(data));
      // Whether the health page shows the cycle to this account. An answer
      // without it leaves what the device knew.
      if (cycleShown is bool) {
        await _keepSetting(cycleShownKey, cycleShown ? '1' : '0');
      }
      // Whether each member keeps an own budget. An answer without it
      // leaves what the device knew.
      if (budgetMode is String) await _keepSetting(budgetModeKey, budgetMode);
      if (subtasksOpen is bool) {
        await _keepSetting(subtasksExpandedKey, subtasksOpen ? '1' : '0');
      }
      if (creatorShown is bool) {
        await _keepSetting(taskCreatorShownKey, creatorShown ? '1' : '0');
      }
      // Which ready-made kinds of shift the household does not offer. An
      // answer without the list leaves what the device knew.
      if (hiddenTemplates is List) {
        final names = hiddenTemplates.whereType<String>().toList()..sort();
        await _keepSetting(scheduleHiddenTemplatesKey, jsonEncode(names));
      }
      // Which meals the household plans, and its own names for them. An
      // answer without them leaves what the device knew.
      if (mealsShown is List) {
        await _keepSetting(mealTypesShownKey, jsonEncode(mealsShown));
      }
      if (mealNames is Map) {
        await _keepSetting(mealTypeNamesKey, jsonEncode(mealNames));
      }
      // What amounts of the household are counted in. An answer without it
      // leaves what the device knew.
      if (currency is String && currency.isNotEmpty) {
        await _keepSetting(householdCurrencyKey, currency);
      }
      // What the household has switched off. An answer without the list
      // leaves what the device knew.
      if (disabled is List) {
        final names = disabled.whereType<String>().toList()..sort();
        await _keepSetting(disabledModulesKey, jsonEncode(names));
      }
      // What the account has taken out of its own navigation, here or in
      // the web app.
      if (hidden is List) {
        final names = hidden.whereType<String>().toList()..sort();
        await _keepSetting(hiddenModulesKey, jsonEncode(names));
      }
      // How the household writes dates and times. What the server does not
      // name stays as it was.
      if (dateFormat is String) await _keepSetting(dateFormatKey, dateFormat);
      if (timeFormat is String) await _keepSetting(timeFormatKey, timeFormat);
      if (weekStart is String) await _keepSetting(weekStartKey, weekStart);
      if (data['contact_name_order'] case final String order) {
        await _keepSetting(contactNameOrderKey, order);
      }
      // The region the household chose; numbers are written its way. An
      // answer that names none (`null`) takes it away again.
      if (data.containsKey('region')) {
        final region = data['region'];
        await _keepSetting(householdRegionKey, region is String ? region : '');
      }
      // Whether the weather of the account follows the device.
      if (data.containsKey('weather_user') ||
          data.containsKey('weather_auto_locate')) {
        await _keepSetting(weatherFollowKey, followsDevice(data) ? '1' : '');
      }
      if (grace is int) await _keepSetting(countdownGraceKey, '$grace');
      // The own defaults for new appointments, and the household's length
      // of one.
      if (eventReminders is List) {
        await _keepSetting(eventRemindersKey, jsonEncode(eventReminders));
      }
      if (assignMe is bool) {
        await _keepSetting(eventAssignMeKey, assignMe ? '1' : '0');
      }
      if (eventLength is num) {
        await _keepSetting(eventLengthKey, '${eventLength.toInt()}');
      }
      if (eventTarget is String) {
        await _keepSetting(eventTargetKey, eventTarget);
      }
      // The own defaults for new tasks.
      if (taskVisibility is String) {
        await _keepSetting(
          taskVisibilityKey,
          TaskVisibility.of(taskVisibility),
        );
      }
      if (taskLocked is bool) {
        await _keepSetting(taskLockedKey, taskLocked ? '1' : '0');
      }
      if (taskTarget is String) {
        await _keepSetting(taskTargetKey, taskTarget);
      }
      // The own order of the areas, kept as the server lists it.
      if (order is List) {
        await _keepSetting(
          areaOrderKey,
          jsonEncode(order.whereType<String>().toList()),
        );
      }
      // The own places of the bottom bar, kept as the server lists them.
      if (bar is List) {
        await _keepSetting(
          barOrderKey,
          jsonEncode(bar.whereType<String>().toList()),
        );
      }
      // Whether an admin has to agree to a request for a reward. What the
      // server does not say, the device does not claim to know.
      await _keepSetting(
        rewardsRequireApprovalKey,
        approval is bool ? (approval ? '1' : '0') : null,
      );
      if (zone is! String || zone.isEmpty) return;
      await db.writeMeta(householdTimezoneKey, zone);
      await _touch('household_timezone_at');
    });
  }

  /// Writes a single value the household has set, or removes it where the
  /// server names none. Nothing is written when it is the same as before.
  Future<void> _keepSetting(String key, String? value) async {
    if (await db.readMeta(key) == value) return;
    if (value == null) {
      await (db.delete(db.meta)..where((m) => m.key.equals(key))).go();
    } else {
      await db.writeMeta(key, value);
    }
  }
}
