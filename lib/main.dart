import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workmanager/workmanager.dart' show Workmanager;

import 'background.dart';
import 'core/screensaver/screensaver.dart' show displayPreferencesPollProvider;
import 'core/api/auth_api.dart' show invitingServer;
import 'core/auth/scanner_license.dart';
import 'core/auth/auth_controller.dart';
import 'core/auth/session.dart';
import 'core/icons/lucide_license.dart';
import 'core/lock/app_lock.dart';
import 'core/look/app_look.dart';
import 'core/look/clock.dart';
import 'core/look/large_text.dart';
import 'core/today/wall_mode.dart';
import 'core/displays/keep_screen_on.dart';
import 'core/providers.dart';
import 'core/reminders/local_reminder_notifier.dart';
import 'core/share/form_stash.dart';
import 'core/share/shared_content.dart';
import 'core/shortcuts/app_shortcut.dart';
import 'core/sync/sync_controller.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/status_bar_style.dart';
import 'core/widgets/common.dart';
import 'core/widgets/form_guard.dart';
import 'features/screensaver/screensaver_host.dart';
import 'features/today/today_widget.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/share/share_providers.dart';
import 'features/more/app_lock_gate.dart';
import 'l10n/app_localizations.dart';
import 'router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerLucideLicense();
  registerScannerLicense();
  await initializeDateFormatting();
  // The first frame and the first notification speak the chosen language.
  await loadChosenAppLanguage(SecureSessionStore());
  // A locked app shows nothing of itself, also not in its first frame.
  int? lockMinutes;
  try {
    lockMinutes = await SecureSessionStore().appLockMinutes();
  } catch (_) {
    // A store that cannot be read leaves the lock off, as it starts.
  }

  // Reminders tapped while the app runs arrive here; the one that started
  // the app is asked for once.
  final taps = StreamController<ReminderResponse>.broadcast();
  ReminderResponse? launchedBy;
  try {
    await localReminderNotifier.init(
      onTap: taps.add,
      onAction: reminderActionCallback,
    );
    launchedBy = await localReminderNotifier.launchResponse();
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await Workmanager().initialize(backgroundDispatcher);
    }
  } catch (e, stack) {
    // Everything else in the app works without reminders.
    debugPrint('reminders are not available: $e\n$stack');
  }

  runApp(
    ProviderScope(
      overrides: [appLockAtStartProvider.overrideWithValue(lockMinutes)],
      child: YuvomiApp(reminderTaps: taps.stream, launchedBy: launchedBy),
    ),
  );
}

class YuvomiApp extends ConsumerStatefulWidget {
  const YuvomiApp({
    super.key,
    this.reminderTaps = const Stream.empty(),
    this.launchedBy,
  });

  /// Reminders tapped while the app is running.
  final Stream<ReminderResponse> reminderTaps;

  /// The reminder whose tap started the app, if one did.
  final ReminderResponse? launchedBy;

  @override
  ConsumerState<YuvomiApp> createState() => _YuvomiAppState();
}

class _YuvomiAppState extends ConsumerState<YuvomiApp> {
  StreamSubscription<Uri>? _links;
  StreamSubscription<ReminderResponse>? _reminderTaps;
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    // Covers both the link that started the app and links that arrive
    // while it is running.
    _links = AppLinks().uriLinkStream.listen(_onLink, onError: (_) {});
    _reminderTaps = widget.reminderTaps.listen(_onReminderTap);
    final launchedBy = widget.launchedBy;
    if (launchedBy != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _onReminderTap(launchedBy),
      );
    }
  }

  @override
  void dispose() {
    _links?.cancel();
    _reminderTaps?.cancel();
    super.dispose();
  }

  /// Whether what leads elsewhere from outside may do so: a form with
  /// something unsaved asks first.
  Future<bool> _mayLeave() => FormGuard.mayLeave(
    ref.read(routerProvider).routerDelegate.navigatorKey.currentContext,
  );

  /// Takes the person to what the reminder is about, in the app. The
  /// reminder is settled with it.
  Future<void> _onReminderTap(ReminderResponse response) async {
    // "Done" and "Later" are answered without the app.
    if (response.action != null) return;
    final session = await ref.read(authProvider.future);
    if (!mounted || session == null) return;
    // Who stays with a form keeps the reminder as well.
    if (!await _mayLeave() || !mounted) return;
    final destination = await ref
        .read(reminderAnswersProvider)
        .tapped(response.payload);
    if (!mounted) return;
    ref.read(syncProvider.notifier).request();
    ref.read(routerProvider).go(destination);
  }

  Future<void> _onLink(Uri uri) async {
    final link = PairLink.parse(uri);
    if (link == null) return _onShortcut(uri);
    final session = await ref.read(authProvider.future);
    if (!mounted) return;
    if (session != null) {
      final context = _messenger.currentContext;
      if (context == null || !context.mounted) return;
      _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(context.l10n.pairLinkSignedIn)),
      );
      return;
    }
    ref.read(pendingPairLinkProvider.notifier).set(link);
  }

  /// A shortcut on the app's icon. Nobody signed in: the router shows the
  /// sign-in anyway.
  Future<void> _onShortcut(Uri uri) async {
    final shortcut = AppShortcut.parse(uri);
    if (shortcut == null) return _onShare(uri);
    final session = await ref.read(authProvider.future);
    if (!mounted || session == null) return;
    if (!await _mayLeave() || !mounted) return;
    ref.read(routerProvider).go(shortcut.route(session));
  }

  /// Something another app shared (`ShareActivity` put it down and started
  /// the app with its id). Nobody signed in: an invitation link in it goes
  /// to the sign-in; anything else is dropped, and the router shows the
  /// sign-in.
  Future<void> _onShare(Uri uri) async {
    final id = shareIdOf(uri);
    if (id == null) return;
    final cache = await ref.read(shareCacheProvider)();
    final session = await ref.read(authProvider.future);
    final content = await SharedContent.read(cache, id);
    if (!mounted) return;
    if (session == null) {
      await SharedContent.discard(cache);
      final invite = content == null || content.isFile
          ? null
          : invitingServer('${content.subject}\n${content.text}');
      if (invite != null && mounted) {
        ref.read(pendingInviteProvider.notifier).set(invite);
      }
      return;
    }
    if (content == null) {
      await SharedContent.discard(cache);
      return;
    }
    final router = ref.read(routerProvider);
    final file = content.file;
    if (uri.queryParameters['rescued'] == '1' && file != null) {
      // Taken for a form Android closed meanwhile: back to it, with what it
      // held.
      final stash = await FormStash.take(
        ref.read(databaseProvider),
        DateTime.now(),
      );
      if (!mounted) return;
      if (stash != null) {
        ref.read(rescuedFormProvider.notifier).set((stash: stash, file: file));
        router.go('/more');
        unawaited(router.push(stash.route));
        return;
      }
    }
    if (!await _mayLeave()) {
      await SharedContent.discard(cache);
      return;
    }
    if (!mounted) return;
    ref.read(pendingShareProvider.notifier).set(content);
    router.go('/today');
    unawaited(router.push('/share'));
  }

  @override
  Widget build(BuildContext context) {
    // The widget on the home screen follows the app while it is open.
    ref.watch(todayWidgetKeeperProvider);
    // A wall display does not go dark.
    ref.watch(keepScreenOnProvider);
    ref.watch(wallBarsProvider);
    // A wall display hears of what an admin changes for it.
    ref.watch(displayPreferencesPollProvider);
    final look = ref.watch(appLookProvider).value;
    final formats =
        ref.watch(householdFormatsProvider).value ?? householdFormats;
    final largeText = ref.watch(largeTextProvider).value ?? false;
    return MaterialApp.router(
      // What the system shows for the open app, as under its icon.
      title: launcherName,
      scaffoldMessengerKey: _messenger,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      themeMode: look?.theme.mode ?? ThemeMode.system,
      // Until the choice is read, the one read before the first frame.
      locale:
          look?.locale ??
          switch (chosenAppLanguage) {
            final code? => Locale(code),
            null => null,
          },
      routerConfig: ref.watch(routerProvider),
      localizationsDelegates: [
        AppLocalizations.delegate,
        // The household's first day of the week, for every date picker.
        HouseholdMaterialLocalizations(weekStart: formats.weekStart),
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      // The household's way of writing dates and times, for every page;
      // the time pickers follow its 12 or 24 hours.
      builder: (context, child) => withHouseholdFormats(
        context,
        formats,
        LargeTextScope(
          on: largeText,
          child: StatusBarStyle(
            child: AppLockGate(
              backButtons: ref.read(routerProvider).backButtonDispatcher,
              // Photos after a while untouched, over every page.
              child: ScreensaverHost(child: child ?? const SizedBox.shrink()),
            ),
          ),
        ),
      ),
    );
  }
}
