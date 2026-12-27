import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../bloc/chat_cubit.dart';
import '../bloc/chat_state.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/errors/exception_mapper.dart';
import '../../../../core/l10n/failure_localization.dart';
import '../../../../core/l10n/generated/app_localizations.dart';

import '../../../../core/design/components/components.dart';
import '../../../../core/models/chat.dart';
import '../../../../core/models/chat_entry.dart';
import '../widgets/ai_text_input/ai_text_input.dart';
import '../widgets/chat_conversation_list.dart';
import '../widgets/chat_details_actions.dart';
import '../widgets/chat_details_background.dart';
import '../widgets/floating_stop_button.dart';

class ChatDetailsPage extends StatefulWidget {
  const ChatDetailsPage({super.key, this.chatId});

  final String? chatId;

  @override
  State<ChatDetailsPage> createState() => _ChatDetailsPageState();
}

class _ChatDetailsPageState extends State<ChatDetailsPage> {
  bool _showEverything = false;
  bool _requestedChat = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requestedChat || widget.chatId == null) {
      return;
    }
    _requestChat(widget.chatId!);
  }

  @override
  void didUpdateWidget(covariant ChatDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatId != widget.chatId && widget.chatId != null) {
      _requestedChat = false;
      _requestChat(widget.chatId!);
    }
  }

  void _requestChat(String chatId) {
    final ChatCubit cubit = context.read<ChatCubit>();
    // Returning to the current chat must invalidate any pending open.
    _requestedChat = true;
    unawaited(cubit.openChatById(chatId));
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ChatCubit, ChatState>(
      listenWhen: (ChatState previous, ChatState current) =>
          previous.status != current.status,
      listener: (BuildContext context, ChatState state) {
        if (state.status == ChatStatus.interrupted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context).responseInterrupted),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      },
      child: Scaffold(
        body: BlocBuilder<ChatCubit, ChatState>(
          buildWhen: (ChatState previous, ChatState current) =>
              previous.status != current.status ||
              previous.currentChat != current.currentChat ||
              previous.error != current.error,
          builder: (BuildContext context, ChatState state) {
            final bool matchesRoute =
                widget.chatId == null || state.currentChat.id == widget.chatId;
            if (!matchesRoute) {
              return Stack(
                children: <Widget>[
                  const ChatDetailsBackground(),
                  Center(
                    child:
                        state.status == ChatStatus.error && state.error != null
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              localizeFailure(
                                AppLocalizations.of(context),
                                state.error!,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : const CircularProgressIndicator(),
                  ),
                  const _TopLeftBackButton(),
                ],
              );
            }
            final Chat chat = state.currentChat;
            return Stack(
              children: <Widget>[
                const ChatDetailsBackground(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child: Builder(
                          builder: (BuildContext context) {
                            final bool isTyping =
                                state.status == ChatStatus.typing;
                            final bool isStreaming =
                                state.status == ChatStatus.streaming;
                            return ChatConversationList(
                              persona: chat.persona,
                              entries: chat.entries.reversed.toList(),
                              isTyping: isTyping,
                              isStreaming: isStreaming,
                              showEverything: _showEverything,
                              limitParameterSize: _limitParamaterSize,
                            );
                          },
                        ),
                      ),
                      AiTextInput(onlyText: true, avatar: chat.avatar),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                const _TopLeftBackButton(),
                Builder(
                  builder: (BuildContext context) {
                    final bool functionCallingEnabled = context
                        .select<ChatCubit, bool>(
                          (ChatCubit cubit) =>
                              cubit.state.functionCallingEnabled,
                        );
                    return ChatDetailsActions(
                      showEverything: _showEverything,
                      onToggleVisibility: () {
                        setState(() {
                          _showEverything = !_showEverything;
                        });
                      },
                      onDownload: () => _downloadConversation(context),
                      isFunctionCallingEnabled: functionCallingEnabled,
                      onFunctionCallingToggle: () =>
                          context.read<ChatCubit>().toggleFunctionCalling(),
                    );
                  },
                ),
                const FloatingStopButton(onlyText: true),
              ],
            );
          },
        ),
      ),
    );
  }

  String _limitParamaterSize(String body, bool isFromUser) {
    if (!isFromUser) return body;
    try {
      const int limit = 2000;
      if (body.length > limit) {
        final String reduced = '${body.substring(0, limit)} [...]';
        String userMessage = '';
        final int startIndex = body.indexOf("'''");
        final int endIndex = body.lastIndexOf("'''");
        if (startIndex != -1 && endIndex != -1 && endIndex > startIndex) {
          userMessage = body.substring(startIndex + 3, endIndex);
        } else {
          return body;
        }
        return "$reduced\nUser's message : \n'''$userMessage'''";
      }
      return body;
    } catch (e) {
      AppLogger.error(
        'Error limiting parameter size',
        tag: 'ChatDetails',
        error: e,
      );
      return body;
    }
  }

  Future<void> _downloadConversation(BuildContext context) async {
    try {
      final Chat chat = context.read<ChatCubit>().state.currentChat;

      final Map<String, dynamic> conversationData = <String, dynamic>{
        'metadata': <String, dynamic>{
          'chat_id': chat.id,
          'persona': chat.persona.name,
          'language': chat.language,
          'avatar_config': chat.avatar.toMap(),
          'created_at': chat.entries.isNotEmpty
              ? chat.entries.first.timestamp.toIso8601String()
              : DateTime.now().toIso8601String(),
          'exported_at': DateTime.now().toIso8601String(),
        },
        'entries': chat.entries
            .map(
              (ChatEntry entry) => <String, dynamic>{
                'id': entry.id,
                'type': entry.entryType.name,
                'body': entry.body,
                'timestamp': entry.timestamp.toIso8601String(),
                'attached_image': entry.attachedImage,
              },
            )
            .toList(),
      };

      final String jsonString = const JsonEncoder.withIndent(
        '  ',
      ).convert(conversationData);
      final DateTime now = DateTime.now();
      final String fileName =
          'chat_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}.json';

      Directory? downloadsDir;
      if (Platform.isMacOS || Platform.isLinux) {
        downloadsDir = Directory('${Platform.environment['HOME']}/Downloads');
      } else if (Platform.isWindows) {
        downloadsDir = Directory(
          '${Platform.environment['USERPROFILE']}\\Downloads',
        );
      } else {
        downloadsDir = await getApplicationDocumentsDirectory();
      }

      final String filePath =
          '${downloadsDir.path}${Platform.pathSeparator}$fileName';
      final File file = File(filePath);
      await file.writeAsString(jsonString);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).conversationDownloaded(fileName),
            ),
            duration: const Duration(seconds: 3),
            action: SnackBarAction(
              label: AppLocalizations.of(context).ok,
              onPressed: () {},
            ),
          ),
        );
      }
    } catch (e, st) {
      AppLogger.error(
        'Error downloading conversation',
        tag: 'ChatDetails',
        error: e,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).failedToDownload(
                localizeFailure(
                  AppLocalizations.of(context),
                  mapExceptionToFailure(
                    e,
                    stackTrace: st,
                    tag: 'ChatDetailsScreen',
                  ),
                ),
              ),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
}

class _TopLeftBackButton extends StatelessWidget {
  const _TopLeftBackButton();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 8,
      top: 8,
      child: SafeArea(
        child: AppIconButton(
          icon: Icons.arrow_back_ios_new_outlined,
          semanticLabel: AppLocalizations.of(context).commonBack,
          onPressed: () {
            context.pop();
          },
        ),
      ),
    );
  }
}
