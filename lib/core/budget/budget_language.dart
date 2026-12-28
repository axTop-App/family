import 'dart:ui' show PlatformDispatcher;

import '../look/app_look.dart' show chosenAppLanguage;

/// The language the categories of the budget are asked for in: the one the
/// app speaks, `de` or `en`.
String budgetLanguage() {
  final code =
      chosenAppLanguage ?? PlatformDispatcher.instance.locale.languageCode;
  return code == 'de' ? 'de' : 'en';
}
