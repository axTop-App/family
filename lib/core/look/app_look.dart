import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/session.dart';
import '../providers.dart';
import '../reminders/reminders_controller.dart';

/// The languages the app can be told to speak.
const appLanguages = ['de', 'en'];

/// The language the person chose for the app on this device; `null` where
/// it follows the system. Kept here as well for what builds texts without a
/// screen: notifications and the widget on the home screen.
String? chosenAppLanguage;

/// The look of the app on this device, as the web app offers it.
enum AppThemeChoice {
  system(ThemeMode.system),
  light(ThemeMode.light),
  dark(ThemeMode.dark);

  const AppThemeChoice(this.mode);

  final ThemeMode mode;

  static AppThemeChoice named(String? name) =>
      values.firstWhere((choice) => choice.name == name, orElse: () => system);
}

/// What the person chose for language and look on this device.
class AppLook {
  const AppLook({this.language, this.theme = AppThemeChoice.system});

  /// `de` or `en`; `null` follows the system.
  final String? language;
  final AppThemeChoice theme;

  Locale? get locale => language == null ? null : Locale(language!);
}

String? _known(String? code) => appLanguages.contains(code) ? code : null;

/// Reads the chosen language before anything speaks: at the start of the
/// app and of a run in the background.
Future<void> loadChosenAppLanguage(SessionStore store) async {
  try {
    chosenAppLanguage = _known(await store.appLanguage());
  } catch (_) {
    // A store that cannot be read leaves the language of the system.
    chosenAppLanguage = null;
  }
}

class AppLookController extends AsyncNotifier<AppLook> {
  @override
  Future<AppLook> build() async {
    final store = ref.read(sessionStoreProvider);
    final language = _known(await store.appLanguage());
    chosenAppLanguage = language;
    return AppLook(
      language: language,
      theme: AppThemeChoice.named(await store.appTheme()),
    );
  }

  AppLook get _now => state.value ?? const AppLook();

  /// Speaks [code] from now on, `null` the language of the system. The
  /// notifications already planned are worded anew.
  Future<void> setLanguage(String? code) async {
    final language = _known(code);
    await ref.read(sessionStoreProvider).setAppLanguage(language);
    chosenAppLanguage = language;
    // The app speaks it at once; the notifications follow when planned anew.
    state = AsyncData(AppLook(language: language, theme: _now.theme));
    await ref.read(remindersControllerProvider).refreshNow();
  }

  Future<void> setTheme(AppThemeChoice theme) async {
    await ref.read(sessionStoreProvider).setAppTheme(theme.name);
    state = AsyncData(AppLook(language: _now.language, theme: theme));
  }
}

final appLookProvider = AsyncNotifierProvider<AppLookController, AppLook>(
  AppLookController.new,
);
