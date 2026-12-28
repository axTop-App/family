import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database.dart';
import 'shared_content.dart';

/// What a form held when the camera or the file chooser opened over it.
/// Android may end the app meanwhile; the entries then wait here, and the
/// app opens the form with them again (see `MainActivity.rescue`).
class FormStash {
  const FormStash({required this.route, required this.draft});

  /// Where the form is.
  final String route;
  final Map<String, dynamic> draft;

  static const _key = 'form_stash';

  /// Older entries are not what the person is coming back to.
  static const _maxAge = Duration(hours: 1);

  Future<void> keep(AppDatabase db, DateTime now) => db.writeMeta(
    _key,
    jsonEncode({
      'route': route,
      'at': now.toUtc().toIso8601String(),
      'draft': draft,
    }),
  );

  static Future<void> clear(AppDatabase db) => db.writeMeta(_key, '');

  /// Takes out what waits; `null` where nothing does.
  static Future<FormStash?> take(AppDatabase db, DateTime now) async {
    final raw = await db.readMeta(_key) ?? '';
    if (raw.isEmpty) return null;
    await clear(db);
    final Object? held;
    try {
      held = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (held is! Map<String, dynamic>) return null;
    final at = DateTime.tryParse('${held['at']}');
    final route = held['route'];
    final draft = held['draft'];
    if (at == null || route is! String || draft is! Map<String, dynamic>) {
      return null;
    }
    if (now.difference(at) > _maxAge) return null;
    return FormStash(route: route, draft: draft);
  }
}

/// A form that is to open with what it held, and the file the person had
/// just taken or chosen for it.
typedef RescuedForm = ({FormStash stash, SharedFile file});

final rescuedFormProvider = NotifierProvider<RescuedFormNotifier, RescuedForm?>(
  RescuedFormNotifier.new,
);

class RescuedFormNotifier extends Notifier<RescuedForm?> {
  @override
  RescuedForm? build() => null;

  void set(RescuedForm? form) => state = form;
}
