import 'dart:async';
import 'dart:convert';
import './typing_indicator.dart';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_parsed_text/flutter_parsed_text.dart';
import 'package:go_router/go_router.dart';
import 'package:audioplayers/audioplayers.dart';

import '../../../../core/models/sound_effects.dart';
import '../../../../core/design/design.dart';
import '../../../../core/router/route_constants.dart';
import '../../../../core/models/chat_entry.dart';
import './chat_avatar.dart';
import './modern_chat_bubble.dart';
import '../../../../../core/utils/logger.dart';
import '../../../../core/services/audio/foley_service.dart';

class ChatMessageItem extends StatelessWidget {
  final List<ChatEntry> entries;
  final int index;
  final bool isTyping;
  final bool showEverything;
  final bool isStreaming;
  final String Function(String, bool) limitParameterSize;

  const ChatMessageItem({
    super.key,
    required this.entries,
    required this.index,
    required this.isTyping,
    required this.showEverything,
    required this.isStreaming,
    required this.limitParameterSize,
  });

  @override
  Widget build(BuildContext context) {
    final bool isFromUser = entries[index].entryType == EntryType.user;
    String soundEffect = '';
    if (!isFromUser) {
      try {
        final dynamic json = jsonDecode(entries[index].body);
        soundEffect =
            (json as Map<String, dynamic>)['soundEffect'] as String? ?? '';
      } catch (e) {
        AppLogger.debug(
          'Failed to parse soundEffect from entry body: $e',
          tag: 'ChatMessageItem',
        );
        soundEffect = '';
      }
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: 12,
        left: isFromUser ? (isTyping ? 0 : 32) : 0,
        right: isFromUser ? 0 : 32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (entries[index].getMessage().isNotEmpty)
            ModernChatBubble(
              isUser: isFromUser,
              showAvatar: !isFromUser,
              avatar: const ChatAvatar(),
              timestamp: _formatTime(entries[index].timestamp),
              isStreaming: isStreaming && !isFromUser,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ParsedText(
                    selectable: true,
                    text: showEverything
                        ? limitParameterSize(entries[index].body, isFromUser)
                        : entries[index].getMessage(isFromUser: isFromUser),
                    style: TextStyle(
                      color: isFromUser
                          ? context.colors.onPrimary
                          : context.colors.onSurface,
                      fontSize: 15,
                    ),
                  ),
                  if (soundEffect.isNotEmpty) const SizedBox(height: 8),
                  if (soundEffect.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: _SoundEffectButton(
                        soundEffect: soundEffect,
                        isFromUser: isFromUser,
                      ),
                    ),
                ],
              ),
            ),
          if (entries[index].attachedImage != null)
            _AttachedImage(
              imagePath: entries[index].attachedImage!,
              isFromUser: isFromUser,
            ),
          if (index == 0 && isTyping) const _TypingIndicator(),
        ],
      ),
    );
  }

  String _formatTime(DateTime timestamp) {
    final String hour = timestamp.hour.toString().padLeft(2, '0');
    final String minute = timestamp.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

/// Plays a reply's sound effect. Its one player goes with it, and stops when
/// the app is not on screen any more.
class _SoundEffectButton extends StatefulWidget {
  final String soundEffect;
  final bool isFromUser;

  const _SoundEffectButton({
    required this.soundEffect,
    required this.isFromUser,
  });

  @override
  State<_SoundEffectButton> createState() => _SoundEffectButtonState();
}

class _SoundEffectButtonState extends State<_SoundEffectButton> {
  // The effects last up to 9 s: too long for the low-latency mode.
  final FoleyPlayer _player = AudioPlayersFoleyPlayer(
    mode: PlayerMode.mediaPlayer,
  );
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: () => _run(_player.stop()));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _run(_player.dispose());
    super.dispose();
  }

  void _run(Future<void> future) => unawaited(
    future.catchError((Object e) {
      AppLogger.warning(
        'Sound effect ${widget.soundEffect} failed ($e)',
        tag: 'ChatMessageItem',
      );
    }),
  );

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        final SoundEffects? sound = widget.soundEffect
            .getSoundEffectFromString();
        if (sound == null) return;
        _run(_player.play(sound.getPath().replaceFirst('assets/', ''), 1));
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: context.tokens.glassSurface.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: context.tokens.glassBorder.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Icon(
          Icons.volume_up_outlined,
          color: widget.isFromUser
              ? context.colors.onPrimary.withValues(alpha: 0.8)
              : context.colors.primary,
          size: 16,
        ),
      ),
    );
  }
}

class _AttachedImage extends StatelessWidget {
  final String imagePath;
  final bool isFromUser;

  const _AttachedImage({required this.imagePath, required this.isFromUser});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: Align(
        alignment: isFromUser ? Alignment.centerRight : Alignment.centerLeft,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16.0),
          child: GestureDetector(
            onTap: () {
              context.push(RouteConstants.imageFullScreenLocation(imagePath));
            },
            child: Hero(
              tag: imagePath,
              child: Image.file(
                File(imagePath),
                fit: BoxFit.cover,
                width: 150,
                height: 150,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 40, top: 8),
      child: Row(
        children: <Widget>[
          const ChatAvatar(),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[
                  context.tokens.glassSurface.withValues(alpha: 0.15),
                  context.tokens.glassSurface.withValues(alpha: 0.08),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: context.tokens.glassBorder.withValues(alpha: 0.4),
                width: 1.5,
              ),
            ),
            child: const TypingIndicator(),
          ),
        ],
      ),
    );
  }
}
