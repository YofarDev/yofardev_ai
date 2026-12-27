import 'dart:convert';

import '../../../../core/models/avatar_config.dart';
import '../../../../core/models/avatar_mood.dart';
import '../../../../core/models/avatar_cue.dart';
import '../../../../core/models/avatar_gesture.dart';
import '../../../../core/models/avatar_scene.dart';
import '../../../../core/services/stream_processor/json_stream_extractor.dart';
import '../../../../core/utils/logger.dart';

/// The clean text and the cues completed within one parsed stream chunk.
class ParsedChunk {
  const ParsedChunk(this.text, this.cues);

  /// Text with every cue removed — used for both display and TTS.
  final String text;

  /// Cues whose closing bracket appeared in this chunk, in order.
  final List<AvatarCue> cues;
}

/// Incremental parser for gestures, events and changes of place, costume or mood.
///
/// The parser is stateful across chunks: a cue split across two chunks
/// (`[g:la` + `ugh]`) is still parsed, while text that merely looks like a
/// cue (`[note]`) passes through untouched. Cues are removed from the text
/// and returned per chunk so they can fire in time with TTS.
///
/// Unknown cue names are dropped and logged. Whether the place can play a
/// scene event is checked when it fires (`AvatarCueService`): the reply that
/// holds it may also move the avatar.
class CueParser {
  CueParser({this.chatId});

  /// The chat the changes of place, clothes and mood are saved in.
  final String? chatId;

  /// The clothes the reply has asked for so far. Generation runs ahead of
  /// playback: the next sentence's voice follows these, not the screen's.
  AvatarCostume? scriptedCostume;

  /// Tail of the input that may still grow into a cue.
  String _pending = '';

  static const List<String> _prefixes = <String>[
    '[g:',
    '[s:',
    '[scene:',
    '[costume:',
    '[mood:',
  ];
  static final RegExp _cuePrefix = RegExp(
    r'^\[(g|s|scene|costume|mood):([a-zA-Z0-9_-]*)',
  );

  /// Parses one chunk, returning clean text plus the cues it completed.
  ParsedChunk parse(String input) {
    final StringBuffer out = StringBuffer();
    final List<AvatarCue> cues = <AvatarCue>[];
    final String buffer = _pending + input;
    _pending = '';

    int i = 0;
    while (i < buffer.length) {
      final int start = buffer.indexOf('[', i);
      if (start < 0) {
        out.write(buffer.substring(i));
        break;
      }
      out.write(buffer.substring(i, start));

      final String rest = buffer.substring(start);
      if (_prefixes.any((String prefix) => prefix.startsWith(rest))) {
        // The buffer ends on the opening of a possible cue: hold it.
        _pending = rest;
        break;
      }
      final RegExpMatch? match = _cuePrefix.firstMatch(rest);
      if (match == null) {
        // Cannot be a cue: emit the bracket literally and rescan after it.
        out.write('[');
        i = start + 1;
        continue;
      }

      final int nameEnd = start + match.end;
      final bool atBufferEnd = nameEnd == buffer.length;
      final bool closed =
          !atBufferEnd && buffer.codeUnitAt(nameEnd) == 0x5D; // ']'
      if (!closed) {
        if (atBufferEnd &&
            match.group(2)!.length <=
                AvatarScene.trainCompartment.name.length) {
          // The buffer ends inside a possible cue: hold until more input
          // arrives.
          _pending = buffer.substring(start);
          break;
        }
        // Followed by something other than ']' (or too long): never a cue,
        // emit literally.
        out.write('[');
        i = start + 1;
        continue;
      }

      final AvatarCue? cue = _resolveCue(match.group(1)!, match.group(2)!);
      if (cue != null) {
        cues.add(cue);
      }
      i = start + match.end + 1;
    }

    return ParsedChunk(out.toString(), cues);
  }

  /// Emits whatever the parser was still holding as literal text. Call at
  /// the end of the stream.
  String flush() {
    final String remaining = _pending;
    _pending = '';
    return remaining;
  }

  /// Drops any held partial text, e.g. when a new stream starts.
  void reset() {
    scriptedCostume = null;
    _pending = '';
  }

  AvatarCue? _resolveCue(String kind, String name) {
    if (kind == 'scene') {
      final AvatarScene? place = AvatarScene.drawn.asNameMap()[name];
      if (place == null) return null;
      return AvatarCue.change(AvatarConfig(background: place), chatId: chatId);
    }
    if (kind == 'costume') {
      final AvatarCostume? costume = AvatarCostume.drawn.asNameMap()[name];
      if (costume == null) return null;
      scriptedCostume = costume;
      return AvatarCue.change(AvatarConfig(costume: costume), chatId: chatId);
    }
    if (kind == 'mood') {
      final AvatarMood? mood = AvatarMood.values.asNameMap()[name];
      if (mood == null) return null;
      return AvatarCue.change(AvatarConfig(mood: mood), chatId: chatId);
    }
    if (kind == 'g') {
      final AvatarGesture? gesture = AvatarGesture.llmCues.firstWhereOrNull(
        (AvatarGesture g) => g.name == name,
      );
      if (gesture == null) {
        AppLogger.debug('Dropped unknown gesture cue: $name', tag: 'CueParser');
        return null;
      }
      return AvatarCue.gesture(gesture);
    }
    final SceneEvent? event = SceneEvent.values.firstWhereOrNull(
      (SceneEvent e) => e.name == name,
    );
    if (event == null) {
      AppLogger.debug(
        'Dropped unknown scene event cue: $name',
        tag: 'CueParser',
      );
      return null;
    }
    return AvatarCue.sceneEvent(event);
  }

  /// One-shot convenience: removes every cue from a complete text.
  static String stripCues(String text) {
    final CueParser parser = CueParser();
    final ParsedChunk result = parser.parse(text);
    return '${result.text}${parser.flush()}';
  }

  /// Reply-JSON keys that may hold the spoken text; the same keys, in the
  /// same order, as `JsonStreamExtractor` and `ChatEntry.getMessage`.
  static const List<String> _replyTextKeys = <String>[
    'text',
    'content',
    'message',
    'response',
  ];

  /// Removes avatar cues from the text field of a stored JSON reply, or from
  /// the whole of a plain-text one, so saved entries keep only the clean text.
  /// Returns [raw] unchanged when it is damaged JSON.
  static String? stripCuesFromReplyJson(String? raw) {
    if (raw == null) {
      return null;
    }
    if (isPlainTextReply(raw)) {
      return stripCues(raw).trim();
    }
    final int start = raw.indexOf('{');
    final int end = raw.lastIndexOf('}');
    if (start == -1 || end <= start) {
      return raw;
    }
    try {
      final Object? decoded = jsonDecode(raw.substring(start, end + 1));
      if (decoded is! Map<String, dynamic>) {
        return raw;
      }
      bool changed = false;
      for (final String key in _replyTextKeys) {
        final Object? value = decoded[key];
        if (value is String) {
          final CueParser parser = CueParser();
          final ParsedChunk parsed = parser.parse(value);
          decoded[key] = '${parsed.text}${parser.flush()}';
          // Legacy fields fire at stream completion, often before playback.
          // Do not let them pre-empt or undo an inline direction.
          for (final AvatarCueChange cue
              in parsed.cues.whereType<AvatarCueChange>()) {
            if (cue.config.background != null) decoded.remove('background');
            if (cue.config.costume != null) decoded.remove('costume');
            if (cue.config.mood != null) decoded.remove('mood');
          }
          changed = true;
        }
      }
      return changed ? jsonEncode(decoded) : raw;
    } on FormatException catch (e) {
      AppLogger.debug(
        'Reply JSON could not be parsed for cue stripping: ${e.message}',
        tag: 'CueParser',
      );
      return raw;
    }
  }
}

/// What one stream chunk (or the end of the stream) has ready to deliver.
class CueDelivery {
  const CueDelivery(this.text, this.cues);

  /// Clean, trimmed text to show and speak; empty for a cue-only delivery.
  final String text;

  /// Every cue carried since the previous delivery, in order.
  final List<AvatarCue> cues;
}

/// Groups parsed cues with the sentence they should fire with.
///
/// Cues from a chunk that has no speakable text ride the next sentence. At
/// the end of the stream, [finish] returns any leftover text and the cues
/// still carried, so a trailing cue (`See you! [g:wave]`) is not lost.
class CueSentenceCollector {
  CueSentenceCollector(this._parser);

  final CueParser _parser;
  final List<AvatarCue> _carried = <AvatarCue>[];

  /// Parses one sentence chunk. Returns a delivery when the chunk has
  /// speakable text; null for a cue-only chunk (its cues are carried).
  CueDelivery? add(String chunk) {
    final ParsedChunk parsed = _parser.parse(chunk);
    _carried.addAll(parsed.cues);
    final String cleanText = parsed.text.trim();
    if (cleanText.isEmpty) {
      return null;
    }
    return _take(cleanText);
  }

  /// Ends the stream: a cue still waiting for its closing bracket is spoken
  /// as literal text, and cues still carried are delivered on their own.
  /// Returns null when nothing is left.
  CueDelivery? finish() {
    final String leftover = _parser.flush().trim();
    if (leftover.isEmpty && _carried.isEmpty) {
      return null;
    }
    return _take(leftover);
  }

  CueDelivery _take(String text) {
    final CueDelivery delivery = CueDelivery(
      text,
      List<AvatarCue>.unmodifiable(_carried),
    );
    _carried.clear();
    return delivery;
  }
}

extension _FirstWhereOrNull<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T) test) {
    for (final T element in this) {
      if (test(element)) {
        return element;
      }
    }
    return null;
  }
}
