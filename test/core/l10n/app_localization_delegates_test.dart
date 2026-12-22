import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yofardev_ai/core/l10n/app_localization_delegates.dart';
import 'package:yofardev_ai/core/l10n/generated/app_localizations.dart';

/// Every supported locale must resolve both material_ui's own strings and the
/// app's. The generated `appLocalizationsDelegates` fails this
/// for non-English locales (deprecated flutter_localizations delegates).
///
/// No wording is hard-coded, so adding a language or a regional variant
/// (es, fr_CA, ...) needs no change here.
void main() {
  // gen-l10n sorts by language code: without `preferred-supported-locales` in
  // l10n.yaml, adding `ar` or `de` makes it the fallback of every device in an
  // unsupported language.
  test('a device in an unsupported language gets the template language', () {
    final Locale resolved = basicLocaleListResolution(const <Locale>[
      Locale('tlh'),
    ], AppLocalizations.supportedLocales);

    expect(resolved.languageCode, 'en');
  });

  for (final Locale locale in AppLocalizations.supportedLocales) {
    testWidgets('material and app strings resolve in $locale', (
      WidgetTester tester,
    ) async {
      late Locale resolved;
      late MaterialLocalizations material;
      late AppLocalizations app;
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (BuildContext context) {
              resolved = Localizations.localeOf(context);
              material = MaterialLocalizations.of(context);
              app = AppLocalizations.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      // The app resolved the requested locale, script and region included...
      expect(resolved, locale);
      // ...its own resources are that locale's...
      expect(app.localeName, locale.toString());
      // ...and material_ui reads its table for that locale, not an English
      // fallback.
      final MaterialLocalizations expected = await GlobalMaterialLocalizations
          .delegate
          .load(locale);
      expect(material.cancelButtonLabel, expected.cancelButtonLabel);
    });
  }
}
