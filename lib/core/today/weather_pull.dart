import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../budget/budget_language.dart';
import '../db/database.dart';
import 'weather.dart';

/// Reads the weather for "Today" and keeps it. Gone where the household
/// has none set up; where the provider or the connection failed, the last
/// one stays. Only a session that ended fails it.
Future<void> pullWeather(ApiClient api, AppDatabase db, DateTime now) async {
  final Object? answer;
  try {
    answer = await api.get('/weather', query: {'lang': budgetLanguage()});
  } on ApiException catch (e) {
    if (e.kind == ApiErrorKind.unauthorized) rethrow;
    return;
  }
  final read = weatherOfAnswer(answer, now.toUtc());
  if (read.weather case final weather?) {
    await db.writeMeta(weatherKey, weather.encode());
  } else if (!read.configured) {
    await (db.delete(db.meta)..where((m) => m.key.equals(weatherKey))).go();
  }
}
