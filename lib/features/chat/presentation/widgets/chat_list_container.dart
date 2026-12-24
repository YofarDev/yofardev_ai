import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../bloc/chat_cubit.dart';
import '../../../../core/design/design.dart';
import '../../../../core/router/route_constants.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/models/chat.dart';
import '../../../../core/models/chat_entry.dart';
import './chat_list_item.dart';

/// Widget that displays a list of chats.
class ChatListContainer extends StatelessWidget {
  const ChatListContainer({
    super.key,
    required this.chats,
    required this.currentChat,
  });

  final List<Chat> chats;
  final Chat currentChat;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: chats.length,
        itemBuilder: (BuildContext context, int index) {
          final Chat chat = chats[index];
          final bool isSelected = chat.id == currentChat.id;

          final String previewText = _resolvePreview(context, chat);
          final String timeLabel = _relativeTime(
            context,
            chat.entries.isNotEmpty ? chat.entries.last.timestamp : null,
          );

          return ChatListItem(
            chat: chat,
            isSelected: isSelected,
            previewText: previewText,
            timeLabel: timeLabel,
            messageCount: chat.entries.length,
            onTap: () => _openChat(context, chat),
            onDismissed: () => context.read<ChatCubit>().deleteChat(chat.id),
            onDismissConfirm: () => _confirmDelete(context),
          );
        },
      ),
    );
  }

  void _openChat(BuildContext context, Chat chat) {
    context.read<ChatCubit>().openChat(chat);
    context.push('${RouteConstants.chats}/${chat.id}');
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: context.tokens.glassSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(AppLocalizations.of(context).deleteChatTitle),
        content: Text(AppLocalizations.of(context).deleteChatConfirmation),
        actions: <Widget>[
          TextButton(
            onPressed: () => context.pop(false),
            child: Text(AppLocalizations.of(context).commonCancel),
          ),
          TextButton(
            onPressed: () => context.pop(true),
            style: TextButton.styleFrom(foregroundColor: context.colors.error),
            child: Text(AppLocalizations.of(context).commonDelete),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  String _resolvePreview(BuildContext context, Chat chat) {
    if (chat.entries.isEmpty) {
      return AppLocalizations.of(context).empty;
    }

    if (chat.titleGenerated && chat.title.isNotEmpty) {
      return chat.title;
    }

    // No title yet: the last thing said
    for (int i = chat.entries.length - 1; i >= 0; i--) {
      final ChatEntry entry = chat.entries[i];
      if (entry.body.trim().isEmpty ||
          entry.entryType == EntryType.functionCalling) {
        continue;
      }
      final String visible = entry.getMessage(
        isFromUser: entry.entryType == EntryType.user,
      );
      if (visible.trim().isNotEmpty) {
        return visible.length > 50 ? '${visible.substring(0, 47)}...' : visible;
      }
    }
    return AppLocalizations.of(context).empty;
  }

  String _relativeTime(BuildContext context, DateTime? date) {
    if (date == null) return '';
    final Duration diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return AppLocalizations.of(context).timeJustNow;
    if (diff.inMinutes < 60) {
      return AppLocalizations.of(context).timeMinutesAgo(diff.inMinutes);
    }
    if (diff.inHours < 24) {
      return AppLocalizations.of(context).timeHoursAgo(diff.inHours);
    }
    if (diff.inDays == 1) return AppLocalizations.of(context).timeYesterday;
    if (diff.inDays < 7) {
      return AppLocalizations.of(context).timeDaysAgo(diff.inDays);
    }
    return '${date.day}/${date.month}/${date.year}';
  }
}
