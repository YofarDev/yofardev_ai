import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:{{PROJECT_NAME}}/core/l10n/app_localization_delegates.dart';
import 'package:{{PROJECT_NAME}}/core/l10n/generated/app_localizations.dart';
import 'package:{{PROJECT_NAME}}/core/router/route_constants.dart';
import 'package:{{PROJECT_NAME}}/features/{{FEATURE_SNAKE}}/{{FEATURE_SNAKE}}_module.dart';

/// The {{FEATURE_SNAKE}} page through the module's real route: the localized
/// title and body render. Add a test for the page's one useful action when it
/// gains one (a link, a button), see the flutter-testing skill.
void main() {
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));

  Future<void> pumpRoute(WidgetTester tester) async {
    final GoRouter router = GoRouter(
      initialLocation: RouteConstants.{{FEATURE_CAMEL}},
      routes: {{FEATURE_CAMEL}}Routes(GetIt.asNewInstance()),
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pump();
  }

  testWidgets('renders the localized title and body', (
    WidgetTester tester,
  ) async {
    await pumpRoute(tester);

    expect(find.text(en.{{L10N_TITLE_KEY}}), findsOneWidget);
    expect(find.text(en.{{L10N_BODY_KEY}}), findsOneWidget);
  });

  // A text taller than the screen is cut without any error unless it scrolls.
  testWidgets('a text longer than the screen is not cut', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 150);
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpRoute(tester);

    final RenderParagraph body = tester.renderObject<RenderParagraph>(
      find.text(en.{{L10N_BODY_KEY}}),
    );
    expect(
      body.size.height,
      greaterThanOrEqualTo(body.getMaxIntrinsicHeight(body.size.width)),
    );
  });
}
