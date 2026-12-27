import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nested/nested.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../../../core/design/components/components.dart';
import '../../../../../core/l10n/failure_localization.dart';
import '../../../../../core/l10n/generated/app_localizations.dart';
import '../../../../../core/models/avatar_config.dart';
import '../../../../../core/models/chat.dart';
import '../../../../../core/models/failure.dart';
import '../../../../../core/models/chat_entry.dart';
import '../../../../../core/models/talking_phase.dart';
import '../../../../../core/utils/extensions.dart';
import '../../../../../core/utils/logger.dart';
import '../../../../../core/utils/platform_utils.dart';
import '../current_prompt_text.dart';
import '../glassmorphic_text_field.dart';
import '../../../../talking/talking.dart';
import '../../bloc/chat_cubit.dart';
import '../../bloc/chat_state.dart';
import '../function_calling_widget.dart';
import './picked_image_preview.dart';
import '../../../../settings/settings.dart';

class AiTextInput extends StatefulWidget {
  final bool onlyText;
  final Avatar? avatar;
  const AiTextInput({super.key, this.onlyText = false, this.avatar});

  @override
  State<AiTextInput> createState() => _AiTextInputState();
}

class _AiTextInputState extends State<AiTextInput> {
  final FocusNode _inputFocus = FocusNode();
  final TextEditingController _controller = TextEditingController();
  File? _pickedImage;
  SpeechToText? _speechToText;
  bool _speechEnabled = false;
  bool _speechInitializing = false;
  int _speechSessionId = 0;
  String? _speechChatId;
  bool _isSubmitting = false;

  bool get _isSpeechListening => _speechToText?.isListening ?? false;

  bool get _speechSupported {
    final String platform = PlatformUtils.checkPlatform();
    // speech_to_text currently crashes on startup on macOS in this app setup.
    return platform != 'Web' && platform != 'Linux' && platform != 'MacOS';
  }

  @override
  void initState() {
    super.initState();
    _isSubmitting = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.onlyText) {
        FocusScope.of(context).requestFocus(_inputFocus);
      }
    });
  }

  Future<bool> _ensureSpeechInitialized() async {
    if (_speechEnabled) return true;
    if (!_speechSupported || _speechInitializing) return false;
    _speechInitializing = true;
    try {
      bool enable = false;
      if (PlatformUtils.isMobile()) {
        final PermissionStatus status = await Permission.microphone.request();
        enable = status.isGranted;
      } else {
        // Desktop platforms (Windows) don't need permission checks.
        enable = true;
      }
      if (!enable || !mounted) return false;

      _speechToText ??= SpeechToText();
      _speechEnabled = await _speechToText!.initialize();
      if (mounted) {
        setState(() {});
      }
      return _speechEnabled;
    } catch (e) {
      AppLogger.error('Failed to initialize speech-to-text', error: e);
      _speechEnabled = false;
      return false;
    } finally {
      _speechInitializing = false;
    }
  }

  @override
  void dispose() {
    _speechSessionId++;
    _speechToText?.cancel();
    _inputFocus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return MultiBlocListener(
      listeners: <SingleChildWidget>[
        BlocListener<ChatCubit, ChatState>(
          listenWhen: (ChatState previous, ChatState current) =>
              previous.status != current.status,
          listener: (BuildContext context, ChatState state) {
            if (state.status == ChatStatus.error && state.error != null) {
              final AppLocalizations l10n = AppLocalizations.of(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(localizeFailure(l10n, state.error!)),
                  backgroundColor: colorScheme.error,
                ),
              );
              // TalkingCubit manages its own error state
            }
          },
        ),
        BlocListener<TalkingCubit, TalkingState>(
          listenWhen: (TalkingState previous, TalkingState current) =>
              previous.runtimeType != current.runtimeType,
          listener: (BuildContext context, TalkingState talkingState) {
            if (talkingState.phase == TalkingPhase.idle && _isSubmitting) {
              setState(() {
                _isSubmitting = false;
              });
            }
          },
        ),
      ],
      child: BlocBuilder<ChatCubit, ChatState>(
        buildWhen: (ChatState previous, ChatState current) =>
            previous.currentChat != current.currentChat ||
            previous.functionCallingEnabled != current.functionCallingEnabled,
        builder: (BuildContext context, ChatState state) {
          return BlocBuilder<TalkingCubit, TalkingState>(
            builder: (BuildContext context, TalkingState talkingState) {
              ChatEntry? lastUserEntry;
              final List<ChatEntry> lastFunctionCallEntries = <ChatEntry>[];
              if (state.currentChat.entries.isNotEmpty) {
                for (final ChatEntry entry
                    in state.currentChat.entries.reversed) {
                  if (entry.entryType == EntryType.user) {
                    lastUserEntry = entry;
                    break;
                  }
                }
                if (state.currentChat.entries.last.entryType ==
                    EntryType.functionCalling) {
                  for (final ChatEntry entry
                      in state.currentChat.entries.reversed) {
                    if (entry.entryType == EntryType.functionCalling) {
                      lastFunctionCallEntries.add(entry);
                    } else {
                      break;
                    }
                  }
                }
              }

              return Column(
                children: <Widget>[
                  if (_pickedImage != null)
                    PickedImagePreview(imagePath: _pickedImage!.path),
                  Stack(
                    children: <Widget>[
                      Opacity(
                        opacity:
                            widget.onlyText ||
                                (!talkingState.shouldShowTalking &&
                                    !_isSubmitting)
                            ? 1
                            : 0,
                        child: _buildTextField(
                          currentAvatar: widget.avatar ?? const Avatar(),
                          currentLanguage: context
                              .read<SettingsCubit>()
                              .state
                              .currentLanguage,
                          currentChat: state.currentChat,
                          functionCallingEnabled: state.functionCallingEnabled,
                        ),
                      ),
                      Column(
                        children: <Widget>[
                          ...lastFunctionCallEntries.map(
                            (ChatEntry entry) => FunctionCallingWidget(
                              functionCallingText: entry.body,
                            ),
                          ),
                        ],
                      ),
                      if (lastUserEntry != null &&
                          !widget.onlyText &&
                          (talkingState.shouldShowTalking || _isSubmitting))
                        Padding(
                          padding: const EdgeInsets.only(right: 82),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Flexible(
                                child: CurrentPromptText(
                                  prompt: lastUserEntry.body.getVisiblePrompt(),
                                ),
                              ),
                              if (lastUserEntry.attachedImage != null)
                                PickedImagePreview(
                                  imagePath: lastUserEntry.attachedImage!,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildTextField({
    required Avatar currentAvatar,
    required String currentLanguage,
    required Chat currentChat,
    required bool functionCallingEnabled,
  }) => Row(
    children: <Widget>[
      if (PlatformUtils.checkPlatform() != 'Web')
        PickerButtons(onImageSelected: _onImageSelected),
      Expanded(
        child: GlassmorphicTextField(
          focusNode: _inputFocus,
          autofocus: true,
          controller: _controller,
          keyboardType: TextInputType.text,
          onChanged: (_) {
            setState(() {});
          },
          onSubmitted: (_) => _onTextSubmitted(
            currentAvatar: currentAvatar,
            currentLanguage: currentLanguage,
            currentChat: currentChat,
            functionCallingEnabled: functionCallingEnabled,
          ),
          textCapitalization: TextCapitalization.sentences,
          maxLines: 3,
          minLines: 1,
          enableSpeechToText: _speechSupported,
          isSpeechListening: _isSpeechListening,
          onSpeechPressed: () async {
            if (_isSpeechListening) {
              // Keep the session id active so stop()'s final result arrives.
              await _speechToText?.stop();
            } else {
              final bool ready = await _ensureSpeechInitialized();
              if (!ready || !mounted) return;
              final int sessionId = ++_speechSessionId;
              final String chatId = currentChat.id;
              _speechChatId = chatId;
              final String localeId =
                  context.read<SettingsCubit>().state.currentLanguage == 'fr'
                  ? 'fr_FR'
                  : 'en_US';
              await _speechToText?.listen(
                onResult: (SpeechRecognitionResult result) => _onSpeechResult(
                  result,
                  sessionId: sessionId,
                  chatId: chatId,
                  currentAvatar: currentAvatar,
                  currentLanguage: currentLanguage,
                  currentChat: currentChat,
                  functionCallingEnabled: functionCallingEnabled,
                ),
                listenOptions: SpeechListenOptions(
                  partialResults: false,
                  localeId: localeId,
                ),
              );
            }
            if (!mounted) return;
            setState(() {});
          },
        ),
      ),
    ],
  );

  void _onImageSelected(File? file) async {
    _inputFocus.unfocus();
    if (file != null) {
      _controller.text = AppLocalizations.of(context).describeThisImage;
      setState(() {
        _pickedImage = file;
      });
    }
    // to reopen the keyboard
    await Future<dynamic>.delayed(const Duration(milliseconds: 50)).then((_) {
      FocusScope.of(context).requestFocus(_inputFocus);
    });
  }

  void _onSpeechResult(
    SpeechRecognitionResult result, {
    required int sessionId,
    required String chatId,
    required Avatar currentAvatar,
    required String currentLanguage,
    required Chat currentChat,
    required bool functionCallingEnabled,
  }) {
    if (!mounted ||
        sessionId != _speechSessionId ||
        _speechChatId != chatId ||
        context.read<ChatCubit>().state.currentChat.id != chatId) {
      return;
    }
    setState(() {
      _controller.text = result.recognizedWords;
    });
    if (_controller.text.isEmpty) return;
    _onTextSubmitted(
      currentAvatar: currentAvatar,
      currentLanguage: currentLanguage,
      currentChat: currentChat,
      functionCallingEnabled: functionCallingEnabled,
    );
  }

  void _onTextSubmitted({
    required Avatar currentAvatar,
    required String currentLanguage,
    required Chat currentChat,
    required bool functionCallingEnabled,
  }) async {
    if (!widget.onlyText) {
      FocusScope.of(context).requestFocus(_inputFocus);
      if (_controller.text.isEmpty) return;
      // TalkingCubit now manages its own loading state
    }
    if (_controller.text.isEmpty) return;
    final String prompt = _controller.text;
    final File? attachment = _pickedImage;
    _controller.clear();
    setState(() {
      _pickedImage = null;
      _isSubmitting = true;
    });

    // Use ChatCubit for streaming
    AppLogger.debug(
      'AiTextInput: Calling streamResponse, onlyText=${widget.onlyText}',
      tag: 'AiTextInput',
    );
    await context.read<ChatCubit>().streamResponse(
      prompt,
      onlyText: widget.onlyText,
      attachedImage: attachment?.path,
      avatar: currentAvatar,
      currentChat: currentChat,
      language: currentLanguage,
      functionCallingEnabled: functionCallingEnabled,
    );

    if (!mounted) return;

    final ChatState state = context.read<ChatCubit>().state;
    if (state.status == ChatStatus.error &&
        state.error is DemoEndedFailure &&
        state.currentChat.id == currentChat.id &&
        _controller.text.isEmpty &&
        _pickedImage == null) {
      setState(() {
        _controller.text = prompt;
        _pickedImage = attachment;
        _isSubmitting = false;
      });
    }

    // Reset UI state to success once the streaming request safely returns
    AppLogger.debug(
      'AiTextInput: streamResponse completed, calling resetStatus. '
      'Current status: ${context.read<ChatCubit>().state.status}',
      tag: 'AiTextInput',
    );
    context.read<ChatCubit>().resetStatus();

    // TTS is handled automatically during streaming via TtsQueueManager
    // TalkingMouth will play audio from queue regardless of loading state
  }
}
