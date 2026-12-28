/// How an answer of the fake differs from the one of the real server.
enum DifferenceKind {
  /// Another status.
  status,

  /// The fake lacks a field the real server sends.
  missing,

  /// The fake sends a field the real server does not.
  extra,

  /// Another type, `null` counted as one.
  type,

  /// Another value.
  value,

  /// Another number of entries in a list.
  length,
}

/// One difference: where in the answer, and what both say.
class Difference {
  const Difference(this.place, this.kind, this.real, this.fake);

  /// The fields down to it, `[]` for any entry of a list.
  final String place;
  final DifferenceKind kind;
  final Object? real;
  final Object? fake;

  /// The name of the field, for whether the app reads it.
  String get field => place.split('.').last.replaceAll('[]', '');

  @override
  String toString() {
    String short(Object? value) {
      final text = value is String ? '"$value"' : '$value';
      return text.length > 90 ? '${text.substring(0, 90)}…' : text;
    }

    return switch (kind) {
      DifferenceKind.missing =>
        '$place fehlt im Nachbau (echt: ${short(real)})',
      DifferenceKind.extra => '$place nur im Nachbau (${short(fake)})',
      _ => '$place ${kind.name}: echt ${short(real)}, Nachbau ${short(fake)}',
    };
  }
}

final _moment = RegExp(
  r'^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})?$',
);

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// Ids of people: both servers know the same accounts by the same ids, so
/// these are told apart by their value.
const _people = {
  'user_id',
  'person_user_id',
  'person_id',
  'owner_id',
  'owner_user_id',
  'member_id',
  'created_by_id',
  'assignee_id',
};

/// Whether [field] carries an id each server hands out on its own.
bool _isId(String field) =>
    !_people.contains(field) &&
    (field == 'id' || field.endsWith('_id') || field.endsWith('_ids'));

/// Whether [field] carries a secret or a random name.
bool _isRandom(String field) =>
    field.contains('token') ||
    field.contains('secret') ||
    field == 'credential' ||
    field == 'csrfToken' ||
    field == 'snapshot' ||
    field == 'uid' ||
    field == 'etag' ||
    field == 'content_hash' ||
    field.endsWith('digest');

/// Whether both lead to the same page of their own server: the host and a
/// random part of the path are each server's own.
bool _sameLink(String real, String fake) {
  final a = Uri.tryParse(real);
  final b = Uri.tryParse(fake);
  if (a == null || b == null || a.host.isEmpty || b.host.isEmpty) return false;
  final feed = a.host == b.host && a.pathSegments.firstOrNull == 'feed';
  if (!feed && a.host != '127.0.0.1' && a.host != 'localhost') return false;
  if (a.pathSegments.length != b.pathSegments.length) return false;
  for (final (at, segment) in a.pathSegments.indexed) {
    final other = b.pathSegments[at];
    if (segment != other && !(segment.length > 30 && other.isNotEmpty)) {
      return false;
    }
  }
  return true;
}

String _typeOf(Object? value) => switch (value) {
  null => 'null',
  bool() => 'bool',
  num() => 'number',
  String() => 'text',
  List() => 'list',
  _ => 'object',
};

String _form(String moment) => moment.replaceAll(RegExp(r'\d'), '9');

/// Whether both say the moment each server read off its own clock while it
/// answered: to the second or finer, and at most a few seconds apart.
bool _sameNow(String real, String fake) {
  if (_form(real) != _form(fake) || real.length < 19) return false;
  final a = DateTime.parse(real);
  final b = DateTime.parse(fake);
  return a.difference(b).abs() < const Duration(seconds: 10);
}

/// What of the answer [fake] differs from [real]. Ids, random names and the
/// moments the server notes itself (`…_at`) are compared by their form.
List<Difference> differencesOf(Object? real, Object? fake) {
  final found = <Difference>[];
  void compare(String place, String field, Object? real, Object? fake) {
    if (_typeOf(real) != _typeOf(fake)) {
      found.add(Difference(place, DifferenceKind.type, real, fake));
      return;
    }
    switch (real) {
      case final Map<String, dynamic> real:
        final other = fake! as Map<String, dynamic>;
        String at(String key) => place.isEmpty ? key : '$place.$key';
        for (final key in real.keys) {
          if (!other.containsKey(key)) {
            found.add(
              Difference(at(key), DifferenceKind.missing, real[key], null),
            );
          } else {
            compare(at(key), key, real[key], other[key]);
          }
        }
        for (final key in other.keys) {
          if (!real.containsKey(key)) {
            found.add(
              Difference(at(key), DifferenceKind.extra, null, other[key]),
            );
          }
        }
      case final List<dynamic> real:
        final other = fake! as List<dynamic>;
        if (real.length != other.length) {
          found.add(
            Difference(place, DifferenceKind.length, real.length, other.length),
          );
        }
        for (var i = 0; i < real.length && i < other.length; i++) {
          compare('$place[]', field, real[i], other[i]);
        }
      case final String real:
        final other = fake! as String;
        if (real == other) return;
        if (_isRandom(field) && real.isEmpty == other.isEmpty) return;
        if (_sameLink(real, other)) return;
        if (_uuid.hasMatch(real) && _uuid.hasMatch(other)) return;
        if (_moment.hasMatch(real) && _moment.hasMatch(other)) {
          if (field.endsWith('_at') && _form(real) == _form(other)) return;
          if (_sameNow(real, other)) return;
        }
        found.add(Difference(place, DifferenceKind.value, real, other));
      case final num real:
        if (real == fake || _isId(field)) return;
        // The same for a moment told in milliseconds.
        if (real > 1.5e12 && (real - (fake! as num)).abs() < 10000) return;
        found.add(Difference(place, DifferenceKind.value, real, fake));
      default:
        if (real != fake) {
          found.add(Difference(place, DifferenceKind.value, real, fake));
        }
    }
  }

  compare('', '', real, fake);
  return found;
}
