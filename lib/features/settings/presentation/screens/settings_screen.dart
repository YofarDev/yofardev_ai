import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/models/sound_effects.dart';
import '../../../../core/models/chat.dart';
import '../../../../core/design/design.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/router/route_constants.dart';
import '../bloc/settings_cubit.dart';
import '../bloc/settings_state.dart';
import '../widgets/api_key_field.dart';
import '../widgets/persona_dropdown.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/sound_effects_toggle.dart';
import '../widgets/tts_voice_status_tile.dart';
import '../widgets/task_llm_config_tile.dart';
import '../widgets/function_calling_config_tile.dart';
import '../widgets/username_field.dart';
import './memory_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  SettingsPageState createState() => SettingsPageState();
}

class SettingsPageState extends State<SettingsPage> {
  final TextEditingController _usernameController = TextEditingController();
  bool _isSoundEffectsEnabled = true;
  bool _soundEffectsTouched = false;
  ChatPersona _persona = ChatPersona.assistant;
  bool _personaSelected = false;

  @override
  void initState() {
    super.initState();
    // Seed from the cubit state so the fields reflect the stored settings
    // instead of hardcoded defaults. The app-root cubit (app.dart) has
    // already loaded them, and Cubit.emit skips equal states — so the
    // BlocListener below never fires on a plain reopen, and an unseeded
    // field would be saved back over the stored value.
    final SettingsState settingsState = context.read<SettingsCubit>().state;
    _isSoundEffectsEnabled = settingsState.soundEffectsEnabled;
    _persona = settingsState.persona;
    _usernameController.text = settingsState.username ?? '';
    _loadSettings();
  }

  void _loadSettings() async {
    final SettingsCubit settingsCubit = context.read<SettingsCubit>();
    await settingsCubit.loadSettings();

    // Load sound effects setting
    await settingsCubit.loadSoundEffects();

    if (!mounted) return;
    setState(() {
      // Nothing loads this one before the page: without it, the save would
      // write the default back over the stored choice.
      if (!_soundEffectsTouched) {
        _isSoundEffectsEnabled = settingsCubit.state.soundEffectsEnabled;
      }
    });
  }

  void _onSaveButtonPressed() async {
    final SettingsCubit settingsCubit = context.read<SettingsCubit>();

    // Cleared on purpose is a choice too: the avatar forgets the name.
    final String username = _usernameController.text.trim();
    if (username != (settingsCubit.state.username ?? '')) {
      await settingsCubit.setUsername(username);
    }
    await settingsCubit.setPersona(_persona);
    await settingsCubit.setSoundEffects(_isSoundEffectsEnabled);
    if (!mounted) return;
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final StringBuffer soundEffectsList = StringBuffer();
    for (final SoundEffects soundEffect in SoundEffects.values) {
      soundEffectsList.write("[$soundEffect], ");
    }
    return BlocListener<SettingsCubit, SettingsState>(
      // The persona only follows the state while the user has not picked
      // one: a late load (page opened before the app-root cubit finished
      // loading) still seeds the dropdown, but a pending selection is
      // never clobbered mid-save.
      listenWhen: (SettingsState previous, SettingsState current) =>
          previous.username != current.username ||
          previous.persona != current.persona,
      listener: (BuildContext context, SettingsState state) {
        _usernameController.text = state.username ?? '';
        if (!_personaSelected) {
          setState(() {
            _persona = state.persona;
          });
        }
      },
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                context.tokens.background,
                context.colors.surface,
              ],
            ),
          ),
          child: Column(
            children: <Widget>[
              SafeArea(
                bottom: false,
                child: SettingsAppBar(onSave: _onSaveButtonPressed),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const SizedBox(height: 16),
                        Text(
                          AppLocalizations.of(context).settingsSubstring,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: context.colors.onSurface.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                        ),
                        const SizedBox(height: 20),
                        const ApiKeyField(),
                        const SizedBox(height: 16),
                        UsernameField(controller: _usernameController),
                        const SizedBox(height: 16),
                        PersonaDropdown(
                          value: _persona,
                          onChanged: (ChatPersona newValue) {
                            _persona = newValue;
                            _personaSelected = true;
                            setState(() {});
                          },
                        ),
                        const SizedBox(height: 16),
                        SoundEffectsToggle(
                          value: _isSoundEffectsEnabled,
                          onChanged: (bool value) {
                            setState(() {
                              _isSoundEffectsEnabled = value;
                              _soundEffectsTouched = true;
                            });
                          },
                        ),
                        if (!kIsWeb) ...<Widget>[
                          const SizedBox(height: 16),
                          BlocBuilder<SettingsCubit, SettingsState>(
                            buildWhen:
                                (
                                  SettingsState previous,
                                  SettingsState current,
                                ) =>
                                    previous.ttsEngineStatus !=
                                    current.ttsEngineStatus,
                            builder:
                                (BuildContext context, SettingsState state) =>
                                    TtsVoiceStatusTile(
                                      status: state.ttsEngineStatus,
                                      onInstall: () => context
                                          .read<SettingsCubit>()
                                          .installTtsVoice(),
                                    ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        const TaskLlmConfigTile(),
                        const SizedBox(height: 16),
                        const FunctionCallingConfigTile(),
                        const SizedBox(height: 16),
                        const MemoryConfigTile(),
                        if (kDebugMode) ...<Widget>[
                          const SizedBox(height: 16),
                          // ignore-l10n: debug-only entry points
                          ListTile(
                            leading: const Icon(Icons.palette_outlined),
                            title: const Text('UI lab'),
                            onTap: () => context.push(RouteConstants.uiLab),
                          ),
                          ListTile(
                            leading: const Icon(Icons.pets_outlined),
                            title: const Text('Rive lab'),
                            onTap: () => context.push(RouteConstants.riveLab),
                          ),
                        ],
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
