import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/paperless_folders.dart';
import 'package:yuvomi_mobile/features/documents/paperless_tags.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// Choosing the tags of a Paperless document.
void main() {
  testWidgets('tags are chosen from those released; one the document has '
      'that is not released stays', (tester) async {
    List<int>? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<List<int>>(
                context: context,
                builder: (context) => const PaperlessTagsDialog(
                  name: 'Beleg',
                  assigned: [PaperlessTag(3, 'Steuer'), PaperlessTag(9, 'Alt')],
                  catalogue: [
                    PaperlessTag(5, 'Arzt'),
                    PaperlessTag(3, 'Steuer'),
                  ],
                ),
              );
            },
            child: const Text('auf'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('auf'));
    await tester.pumpAndSettle();

    expect(find.text('Tags: Beleg'), findsOneWidget);
    expect(find.text('Alt'), findsOneWidget);
    expect(
      find.text('Vom Haushalt nicht zum Ändern freigegeben'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('paperless tag 5')));
    await tester.tap(find.byKey(const ValueKey('paperless tag 3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('paperless tags save')));
    await tester.pumpAndSettle();

    expect(result!..sort(), [5, 9]);
  });
}
