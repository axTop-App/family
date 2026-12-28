import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/features/calendar/new_event_button.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

Session session({String calendar = 'write', Set<String> disabled = const {}}) =>
    Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: const SessionUser(
          id: 1,
          username: 'ada',
          displayName: 'Ada',
          avatarColor: '#FF2D55',
        ),
        modules: {'calendar': calendar},
      ),
      disabledModules: disabled,
    );

/// "New appointment" as the calendar and "Today" show it.
void main() {
  String? opened;

  Widget app(Session? session) {
    opened = null;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            floatingActionButton: newEventButton(
              context,
              session,
              '2026-11-28',
            ),
          ),
        ),
        GoRoute(
          path: '/calendar/new',
          builder: (context, state) {
            opened = state.uri.toString();
            return const Scaffold();
          },
        ),
      ],
    );
    return MaterialApp.router(
      locale: const Locale('de'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    );
  }

  testWidgets('an account that may write the calendar opens the form at '
      'the day', (tester) async {
    await tester.pumpWidget(app(session()));

    await tester.tap(find.text('Neuer Termin'));
    await tester.pumpAndSettle();

    expect(opened, '/calendar/new?day=2026-11-28');
  });

  testWidgets('no button where the account may only read', (tester) async {
    await tester.pumpWidget(app(session(calendar: 'read')));

    expect(find.text('Neuer Termin'), findsNothing);
  });

  testWidgets('no button without access to the calendar', (tester) async {
    await tester.pumpWidget(app(session(calendar: 'none')));

    expect(find.text('Neuer Termin'), findsNothing);
  });

  testWidgets('no button where the household switched the calendar off', (
    tester,
  ) async {
    await tester.pumpWidget(app(session(disabled: {'calendar'})));

    expect(find.text('Neuer Termin'), findsNothing);
  });

  testWidgets('no button while nobody is signed in', (tester) async {
    await tester.pumpWidget(app(null));

    expect(find.text('Neuer Termin'), findsNothing);
  });
}
