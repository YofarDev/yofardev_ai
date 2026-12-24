import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/design/theme/app_theme.dart';
import 'package:yofardev_ai/core/l10n/app_localization_delegates.dart';
import 'package:yofardev_ai/core/l10n/generated/app_localizations.dart';
import 'package:yofardev_ai/core/models/llm_config.dart';
import 'package:yofardev_ai/features/settings/presentation/bloc/settings_cubit.dart';
import 'package:yofardev_ai/features/settings/presentation/bloc/settings_state.dart';
import 'package:yofardev_ai/features/settings/presentation/screens/llm/llm_config_page.dart';

class _MockSettingsCubit extends Mock implements SettingsCubit {}

void main() {
  const LlmConfig config = LlmConfig(
    id: 'local',
    label: 'Local',
    baseUrl: 'http://localhost:8099/v1',
    apiKey: 'key',
    model: 'small',
  );

  setUpAll(() => registerFallbackValue(config));

  /// Opens the page on [edited], taps the tools switch and saves.
  Future<LlmConfig> toggleToolsAndSave(
    WidgetTester tester,
    LlmConfig edited,
  ) async {
    final _MockSettingsCubit cubit = _MockSettingsCubit();
    when(
      () => cubit.stream,
    ).thenAnswer((_) => const Stream<SettingsState>.empty());
    when(
      () => cubit.state,
    ).thenReturn(SettingsState(availableLlmConfigs: <LlmConfig>[edited]));
    when(cubit.refreshLlmConfigs).thenAnswer((_) async {});
    when(() => cubit.saveLlmConfig(any())).thenAnswer((_) async => null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider<SettingsCubit>.value(
          value: cubit,
          child: LlmConfigPage(configId: edited.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder tools = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(tools).value, edited.useTools);
    await tester.ensureVisible(tools);
    await tester.pumpAndSettle();
    await tester.tap(tools);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.save));
    await tester.pumpAndSettle();

    return verify(() => cubit.saveLlmConfig(captureAny())).captured.single
        as LlmConfig;
  }

  testWidgets('turns the tools off for a model', (WidgetTester tester) async {
    expect(
      await toggleToolsAndSave(tester, config),
      config.copyWith(useTools: false),
    );
  });

  testWidgets('turns the tools back on', (WidgetTester tester) async {
    expect(
      await toggleToolsAndSave(tester, config.copyWith(useTools: false)),
      config,
    );
  });
}
