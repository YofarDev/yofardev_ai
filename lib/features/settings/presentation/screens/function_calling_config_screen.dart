import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/design/components/components.dart';
import '../../../../core/l10n/failure_localization.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/models/failure.dart';
import '../../../../core/design/design.dart';
import '../bloc/settings_cubit.dart';
import '../bloc/settings_state.dart';
import '../widgets/function_calling_section.dart';
import '../widgets/settings_app_bar.dart';

/// Screen for configuring function calling API keys and settings
class FunctionCallingConfigScreen extends StatefulWidget {
  const FunctionCallingConfigScreen({super.key});

  @override
  State<FunctionCallingConfigScreen> createState() =>
      _FunctionCallingConfigScreenState();
}

class _FunctionCallingConfigScreenState
    extends State<FunctionCallingConfigScreen> {
  // Google Search controllers
  final TextEditingController _googleSearchKeyController =
      TextEditingController();
  final TextEditingController _googleSearchEngineIdController =
      TextEditingController();

  // Weather controller
  final TextEditingController _openWeatherKeyController =
      TextEditingController();

  // News controller
  final TextEditingController _newYorkTimesKeyController =
      TextEditingController();

  /// What each field held when it was last loaded or saved. A field left alone
  /// is never written, even when the page opened before the keys were read.
  final Map<TextEditingController, String> _saved =
      <TextEditingController, String>{};

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  void _loadSettings() {
    final SettingsCubit settingsCubit = context.read<SettingsCubit>();
    final SettingsState state = settingsCubit.state;

    // Load existing values into controllers
    void load(TextEditingController controller, String? value) {
      controller.text = value ?? '';
      _saved[controller] = controller.text;
    }

    load(_googleSearchKeyController, state.googleSearchKey);
    load(_googleSearchEngineIdController, state.googleSearchEngineId);
    load(_openWeatherKeyController, state.openWeatherKey);
    load(_newYorkTimesKeyController, state.newYorkTimesKey);
  }

  Future<void> _onSave() async {
    final SettingsCubit settingsCubit = context.read<SettingsCubit>();

    // Only what changed: an emptied field removes its key.
    Failure? failure;
    Future<void> save(
      TextEditingController controller,
      Future<Failure?> Function(String) update,
    ) async {
      final String text = controller.text.trim();
      if (text == _saved[controller]) return;
      final Failure? error = await update(text);
      if (error == null) {
        _saved[controller] = text;
      } else {
        failure = error;
      }
    }

    await save(_googleSearchKeyController, settingsCubit.updateGoogleSearchKey);
    await save(
      _googleSearchEngineIdController,
      settingsCubit.updateGoogleSearchEngineId,
    );
    await save(_openWeatherKeyController, settingsCubit.updateOpenWeatherKey);
    await save(_newYorkTimesKeyController, settingsCubit.updateNewYorkTimesKey);

    final Failure? failed = failure;
    if (failed != null) {
      if (!mounted) return;
      // Stay on the page: what was typed is not stored.
      showAppToast(
        context,
        localizeFailure(AppLocalizations.of(context), failed),
        error: true,
      );
      return;
    }

    // Show success message
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).settings_functionCalling_saved,
          ),
          backgroundColor: context.tokens.success,
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _googleSearchKeyController.dispose();
    _googleSearchEngineIdController.dispose();
    _openWeatherKeyController.dispose();
    _newYorkTimesKeyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[context.tokens.background, context.colors.surface],
          ),
        ),
        child: Column(
          children: <Widget>[
            SafeArea(bottom: false, child: SettingsAppBar(onSave: _onSave)),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        AppLocalizations.of(
                          context,
                        ).settings_functionCalling_description,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: context.colors.onSurface.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    BlocBuilder<SettingsCubit, SettingsState>(
                      builder: (BuildContext context, SettingsState state) {
                        return Column(
                          children: <Widget>[
                            // Google Search Section
                            FunctionCallingSection(
                              title: AppLocalizations.of(
                                context,
                              ).settings_googleSearch,
                              apiName: AppLocalizations.of(
                                context,
                              ).googleSearchApiTitle,
                              icon: '🔍',
                              isEnabled: state.googleSearchEnabled,
                              onToggle: (bool value) {
                                context
                                    .read<SettingsCubit>()
                                    .toggleGoogleSearch(value);
                              },
                              fields: <Widget>[
                                _buildTextField(
                                  controller: _googleSearchKeyController,
                                  labelText: AppLocalizations.of(
                                    context,
                                  ).settings_apiKey,
                                  hintText: AppLocalizations.of(
                                    context,
                                  ).googleSearchApiKeyHint,
                                ),
                                const SizedBox(height: 12),
                                _buildTextField(
                                  controller: _googleSearchEngineIdController,
                                  labelText: AppLocalizations.of(
                                    context,
                                  ).settings_engineId,
                                  hintText: AppLocalizations.of(
                                    context,
                                  ).searchEngineIdHint,
                                ),
                              ],
                            ),
                            // Weather Section
                            FunctionCallingSection(
                              title: AppLocalizations.of(
                                context,
                              ).settings_weather,
                              apiName: AppLocalizations.of(
                                context,
                              ).openWeatherApiTitle,
                              icon: '🌤️',
                              isEnabled: state.openWeatherEnabled,
                              onToggle: (bool value) {
                                context.read<SettingsCubit>().toggleOpenWeather(
                                  value,
                                );
                              },
                              fields: <Widget>[
                                _buildTextField(
                                  controller: _openWeatherKeyController,
                                  labelText: AppLocalizations.of(
                                    context,
                                  ).settings_apiKey,
                                  hintText: AppLocalizations.of(
                                    context,
                                  ).openWeatherApiKeyHint,
                                ),
                              ],
                            ),
                            // News Section
                            FunctionCallingSection(
                              title: AppLocalizations.of(context).settings_news,
                              apiName: AppLocalizations.of(context).nytApiTitle,
                              icon: '📰',
                              isEnabled: state.newYorkTimesEnabled,
                              onToggle: (bool value) {
                                context
                                    .read<SettingsCubit>()
                                    .toggleNewYorkTimes(value);
                              },
                              fields: <Widget>[
                                _buildTextField(
                                  controller: _newYorkTimesKeyController,
                                  labelText: AppLocalizations.of(
                                    context,
                                  ).settings_apiKey,
                                  hintText: AppLocalizations.of(
                                    context,
                                  ).nytApiKeyHint,
                                ),
                              ],
                            ),
                            const SizedBox(height: 32),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String labelText,
    required String hintText,
  }) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: context.colors.surface.withValues(alpha: 0.5),
      ),
      obscureText: true,
    );
  }
}
