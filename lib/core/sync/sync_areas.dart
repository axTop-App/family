part of 'sync_engine.dart';

/// Reading the areas the device holds as rows: one function each, all through
/// the same store.
extension SyncAreas on SyncEngine {
  Future<bool> _rewardsDue(bool fresh) async {
    if (fresh) return true;
    if (await db.readMeta(rewardsDueKey) != null) return true;
    // It is open what became of a request; the server knows.
    if (await db.readMeta(rewardsUnsettledKey) != null) return true;
    return _isStale(rewardsReadAtKey, _rewardsMaxAge);
  }

  /// The step of a run that reads the rewards. Nothing else depends on it,
  /// so its failure does not fail the run: what the device holds goes on
  /// applying and the next run tries again. Only two answers reach further:
  /// a sign-in that ended ends the run, and a refusal counts like one of the
  /// calendar.
  Future<void> _readRewards() async {
    try {
      await pullRewards();
      // The pocket money belongs to the rewards on the server: the same
      // right, and read at the same pace. A wall display does not show it.
      if (api.display) {
        await AreaStore(db).forget(moneyArea);
      } else {
        await pullMoney();
      }
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      if (e.kind != ApiErrorKind.forbidden) return;
      _forbidden.add('rewards');
      await db.transaction(() => forgetRewards(db));
      await AreaStore(db).forget(moneyArea);
    }
  }

  /// The step of a run that reads an area the app only shows. Like the
  /// rewards: its failure does not fail the run, a sign-in that ended ends
  /// it, and a refusal removes what the device holds of the area.
  Future<void> _readArea(
    String area,
    bool fresh,
    Future<void> Function() pull,
  ) async {
    final store = AreaStore(db);
    if (!readableModules.contains(area)) {
      await store.forget(area);
      // The photos go with the contacts they belong to.
      if (area == contactsArea) await store.forget(contactPhotosArea);
      return;
    }
    if (!fresh && !await _isStale(AreaStore.readAtKey(area))) return;
    try {
      await pull();
      await _touch(AreaStore.readAtKey(area));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      if (e.kind != ApiErrorKind.forbidden) return;
      _forbidden.add(area);
      await store.forget(area);
      // The photos go with the contacts they belong to.
      if (area == contactsArea) await store.forget(contactPhotosArea);
    }
  }

  /// Reads the birthdays where the account may read the calendar and the
  /// household has not switched them off; forgets them otherwise.
  Future<void> _readBirthdays(bool fresh) async {
    final store = AreaStore(db);
    if (!readableModules.contains(birthdaysModule) ||
        (await readDisabledModules(db)).contains(birthdaysSwitch)) {
      await store.forget(birthdaysArea);
      return;
    }
    if (!fresh && !await _isStale(AreaStore.readAtKey(birthdaysArea))) return;
    try {
      await pullBirthdays();
      await _touch(AreaStore.readAtKey(birthdaysArea));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      if (e.kind != ApiErrorKind.forbidden) return;
      await store.forget(birthdaysArea);
    }
  }

  /// Reads the recipes where the account may read the kitchen and the
  /// household has not switched them off; forgets them otherwise.
  Future<void> _readRecipes(bool fresh) async {
    final store = AreaStore(db);
    if (!readableModules.contains(recipesModule) ||
        (await readDisabledModules(db)).contains(recipesSwitch)) {
      await store.forget(recipesArea);
      return;
    }
    if (!fresh && !await _isStale(AreaStore.readAtKey(recipesArea))) return;
    try {
      await pullRecipes();
      await _touch(AreaStore.readAtKey(recipesArea));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      if (e.kind != ApiErrorKind.forbidden) return;
      await store.forget(recipesArea);
    }
  }

  /// Reads the household's current week of the meal plan.
  Future<void> pullMeals() async =>
      AreaStore(db)
          .replace(mealsArea, await readMealRows(api), idOf: mealRowId);

  /// Reads the pantry: batches, products, places and categories.
  Future<void> pullPantry() async =>
      AreaStore(db)
          .replace(pantryArea, await readPantryRows(api), idOf: pantryRowId);

  /// Reads the recipes with their ingredients, without their images.
  Future<void> pullRecipes() async =>
      AreaStore(db)
          .replace(recipesArea, await readRecipeRows(api), idOf: recipeRowId);

  /// Reads the birthdays of the household, without their pictures.
  Future<void> pullBirthdays() async => AreaStore(db)
      .replace(birthdaysArea, await readBirthdayRows(api), idOf: birthdayRowId);

  /// Reads the running month of the budget with its sum, in the view the
  /// person chose where each member keeps an own budget, the categories in
  /// the language of the app and the accounts with the net worth. Reading the
  /// month makes the server book the occurrences of its series, as the web
  /// app's does.
  Future<void> pullBudget() async {
    final scope = budgetScopeFor(
      await db.readMeta(budgetModeKey),
      BudgetScope.named(await db.readMeta(budgetScopeKey)),
    );
    final reader = BudgetReader(api);
    final categories = await reader.categories(budgetLanguage());
    final (accounts, worth) = await reader.accounts();
    final (entries, summary) = await reader.monthRows(null, scope);
    await AreaStore(db).replace(
      budgetArea,
      budgetRows(
        categories: categories,
        accounts: accounts,
        worth: worth,
        entries: entries,
        summary: summary,
        scope: scope,
      ),
      idOf: budgetRowId,
    );
  }

  /// Reads the household helps and the visits of the running month.
  Future<void> pullHousekeeping() async {
    await AreaStore(db).replace(
      housekeepingArea,
      await readHousekeepingRows(api),
      idOf: housekeepingRowId,
    );
  }

  /// Reads the collections of the coming months, the reminder settings
  /// and the kinds of waste.
  Future<void> pullWaste() async {
    await AreaStore(
      db,
    ).replace(wasteArea, await readWasteRows(api, clock()), idOf: wasteRowId);
  }

  /// Reads categories and contacts. The list does not name the numbers,
  /// e-mail addresses and addresses of a contact that has several, so each
  /// contact that is new or changed is read by itself, up to a limit per
  /// run; the others keep what the device holds of them.
  Future<void> pullContacts() async {
    final store = AreaStore(db);
    final categories = _rowList(await api.get('/contacts/categories'));
    final listed = _rowList(await api.get('/contacts'));
    final held = {
      for (final row in await store.read(contactsArea))
        if (contactHasDetails(row)) contactRowId(row): row,
    };
    final rows = <Map<String, dynamic>>[...categories];
    var read = 0;
    for (final contact in listed) {
      final id = contactRowId(contact);
      final before = held[id];
      if (before != null && before['updated_at'] == contact['updated_at']) {
        rows.add(contactRowKeeping(contact, before));
        continue;
      }
      if (id == null || read >= contactDetailsPerRun) {
        rows.add(contactRow(contact));
        continue;
      }
      read++;
      try {
        final answer = await api.get('/contacts/$id');
        final details = answer is Map<String, dynamic> ? answer['data'] : null;
        rows.add(
          contactRow(
            contact,
            details: details is Map<String, dynamic> ? details : null,
          ),
        );
      } on ApiException catch (e) {
        if (e.kind == ApiErrorKind.unauthorized ||
            e.kind == ApiErrorKind.forbidden) {
          rethrow;
        }
        // Deleted between the two answers: it is gone. Anything else: the
        // contact stays with what the list says, and the next run asks
        // again.
        if (e.kind != ApiErrorKind.notFound) rows.add(contactRow(contact));
      }
      await _keepLock();
    }
    await store.replace(contactsArea, rows, idOf: contactRowId);
    await pullContactPhotos(api, store, listed);
  }

  /// Reads the categories, the places and the things of the inventory.
  /// The things come with their photos; the device keeps them without.
  /// The history of a thing is read when its page opens: what the device
  /// holds of it stays as long as the thing does.
  Future<void> pullInventory() async {
    final categories = _rowList(await api.get('/inventory/categories'));
    final places = _rowList(await api.get('/inventory/locations'));
    final items = _rowList(await api.get('/inventory/items'));
    // The photos first, so that a row names none the device could hold and
    // does not. Those that are no longer named go after the read.
    final photos = inventoryPhotos;
    if (photos != null) {
      for (final item in items) {
        final id = item['id'];
        if (id is! int) continue;
        try {
          await photos.add(id, item['photo_data']);
        } on Exception {
          // The storage cannot be written right now: the next run tries
          // again.
        }
      }
    }
    final things = {for (final item in items) item['id']};
    await AreaStore(db).replace(
      inventoryArea,
      [
        ...categories,
        ...inventoryLocationRows(places),
        for (final item in items) inventoryItemRow(item),
      ],
      idOf: inventoryRowId,
      keep: (id) => things.contains(inventoryHistoryItem(id)),
    );
  }

  /// Removes the photos no thing on the device names any more: replaced or
  /// deleted on the server, or gone with the right to read the inventory.
  Future<void> _dropInventoryPhotos() async {
    final photos = inventoryPhotos;
    if (photos == null) return;
    final rows = await AreaStore(db).read(inventoryArea);
    try {
      await photos.keepOnly({
        for (final item in inventoryItemsOf(rows))
          if (item.photoKey case final key?) (item.id, key),
      });
    } on Exception {
      // The storage cannot be reached right now: the next run tries again.
    }
  }

  /// Reads the folders and the documents the account may see; no file.
  Future<void> pullDocuments() async {
    final folders = _rowList(await api.get('/documents/folders'));
    final documents = _rowList(await api.get('/documents'));
    // The list names what is in use; what was put aside comes by itself.
    final archived = _rowList(
      await api.get('/documents', query: {'status': 'archived'}),
    );
    await AreaStore(db).replace(documentsArea, [
      ...folders,
      for (final document in [...documents, ...archived]) documentRow(document),
    ], idOf: documentRowId);
  }

  /// Removes the files of documents the device no longer holds: deleted on
  /// the server, or gone with the right to read them.
  Future<void> _dropDocumentFiles() async {
    final files = documentFiles;
    if (files == null) return;
    final rows = await AreaStore(db).read(documentsArea);
    try {
      await files.keepOnly({
        for (final document in allDocumentsOf(rows)) document.id,
      });
    } on Exception {
      // The storage cannot be reached right now: the next run tries again.
    }
  }

  /// Reads the medications with their plan and the doses of the last days,
  /// the measurements of the last months and whom the account cares for.
  /// All three or nothing.
  Future<void> pullHealth() async {
    final now = clock().toUtc();
    final dosesFrom = dayKey(
      now.subtract(const Duration(days: healthDoseDays + 1)),
    );
    final vitalsFrom = dayKey(
      now.subtract(const Duration(days: healthVitalDays + 1)),
    );
    final medications = _rowList(
      await api.get(
        '/health/medications',
        // Those not taken at present as well: they can be switched on
        // again.
        query: {'include': 'schedules,logs', 'logs_from': dosesFrom},
      ),
    );
    final vitals = _rowList(
      await api.get('/health/vitals', query: {'from': vitalsFrom}),
    );
    final care = await api.get('/health/caregivers/me');
    await AreaStore(db).replace(healthArea, [
      careRow(care is Map<String, dynamic> ? care['data'] : null),
      ...medications,
      ...vitals,
    ], idOf: healthRowId);
  }

  /// Reads the notes the account may see, with the categories it sees and
  /// whether it may manage those of the household. All or nothing: a note
  /// names its categories, the form offers the catalogue.
  Future<void> pullNotes() async {
    final catalogue = await api.get('/notes/categories');
    final notes = _rowList(await api.get('/notes'));
    await AreaStore(db).replace(notesArea, [
      ...noteCategoryRows(catalogue),
      for (final note in notes) noteRow(note),
    ], idOf: noteRowId);
  }

  /// Reads who the schedule plans for, what everybody has on the coming
  /// days and the kinds of shift. All or nothing: the days name people only
  /// by their id. The holidays of these days come with them where they can
  /// be read; where not, the ones the device holds stay.
  Future<void> pullSchedule() async {
    final now = clock();
    final rows = await readScheduleRows(api, now);
    final holidays = await readScheduleHolidays(api, now);
    await AreaStore(db).replace(
      scheduleArea,
      [...rows, ...?holidays],
      idOf: scheduleRowId,
      keep: holidays == null ? isHolidayRowId : null,
    );
  }

  /// Reads the pocket money of the signed-in person: the account, their
  /// requests and the latest entries. A device is shown its own account
  /// only; without one the area holds nothing.
  Future<void> pullMoney() async {
    final answer = await api.get('/rewards/money');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final accounts = data is Map<String, dynamic> ? data['accounts'] : null;
    if (accounts is! List) throw const ApiException(ApiErrorKind.protocol);
    final own = accounts.whereType<Map<String, dynamic>>().firstOrNull;
    final rows = <Map<String, dynamic>>[];
    if (own != null && own['id'] is int) {
      rows.add(moneyAccountRow(own));
      final requests = _rowList(
        await api.get('/rewards/redemptions', query: {'kind': 'money'}),
      );
      final entries = _rowList(
        await api.get(
          '/rewards/money/ledger',
          query: {'user_id': own['id'], 'limit': moneyEntryLimit},
        ),
      );
      rows
        ..addAll(requests.map(moneyRow))
        ..addAll(entries.map(moneyRow));
    }
    await AreaStore(db).replace(moneyArea, rows, idOf: moneyRowId);
    await _touch(AreaStore.readAtKey(moneyArea));
  }

  /// Reads balances, rewards, the account's own requests and the latest
  /// entries, and brings the device in line with them.
  Future<void> pullRewards() async {
    // Both as they stand before the server is asked: what changes while the
    // answers are on their way is newer than they are.
    final touched = await db.readMeta(rewardsTouchedKey);
    final unsettled = await db.readMeta(rewardsUnsettledKey);

    final read = RewardsRead.parse(
      overview: await api.get('/rewards/overview'),
      requests: await api.get('/rewards/redemptions'),
      entries: await api.get(
        '/rewards/ledger',
        query: {'limit': rewardEntryLimit},
      ),
    );

    await db.transaction(() async {
      // The device wrote the answer to a request into its tables meanwhile.
      // These answers may be older than that; the run it asked for reads
      // afresh.
      if (await db.readMeta(rewardsTouchedKey) != touched) return;
      await keepRewards(db, read);
      await (db.delete(
        db.meta,
      )..where((m) => m.key.equals(rewardsDueKey))).go();
      if (unsettled != null &&
          await db.readMeta(rewardsUnsettledKey) == unsettled) {
        // The device shows what the server keeps: the question is answered.
        await (db.delete(
          db.meta,
        )..where((m) => m.key.equals(rewardsUnsettledKey))).go();
      }
      await _touch(rewardsReadAtKey);
    });
  }
}
