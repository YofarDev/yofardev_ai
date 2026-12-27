import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:path_provider/path_provider.dart';

import '../../../../core/services/audio/voice_effects_service.dart';
import '../../../../core/utils/logger.dart';

/// Scratch space for one-shot TTS audio, shared by every engine: the
/// OS-managed temp dir, timestamp-named WAVs deleted after playback. A sweep
/// clears what an earlier run of the app left behind.
abstract final class TtsScratchFiles {
  static const Duration _staleAfter = Duration(minutes: 10);

  static Timer? _sweepTimer;

  /// Names (without extension) of the WAVs made by this run and not deleted
  /// yet. A sentence may wait longer than the sweep's age, when the app is
  /// away: the sweep leaves it alone.
  static final Set<String> _waiting = <String>{};

  /// `<timestamp>.wav`, or the voice-effect copy `<timestamp>_fx.wav`.
  static final RegExp _scratchName = RegExp(r'^(\d+)(?:_fx)?\.wav$');

  /// Starts the periodic sweep of stale WAVs (idempotent).
  static void ensureSweeping() {
    _sweepTimer ??= Timer.periodic(
      const Duration(minutes: 5),
      (_) => unawaited(sweep()),
    );
  }

  static void stopSweeping() {
    _sweepTimer?.cancel();
    _sweepTimer = null;
  }

  static Future<String> directoryPath() async {
    final Directory tempDir = await getTemporaryDirectory();
    return tempDir.path;
  }

  /// A fresh `<temp>/<millisecondsSinceEpoch>.wav` path.
  static Future<String> newWavPath() async {
    final String directory = await directoryPath();
    final String name = '${DateTime.now().millisecondsSinceEpoch}';
    _waiting.add(name);
    return '$directory/$name.wav';
  }

  /// The timestamp in the name of a scratch WAV or of its voice-effect copy;
  /// null for any other file.
  static String? _timestampOf(String path) =>
      _scratchName.firstMatch(path.split('/').last)?.group(1);

  /// Best-effort delete of a played file. A voice-effect copy takes the dry
  /// WAV it was written from with it: playback only knows the copy, and the
  /// dry file was kept for the speech analysis alone.
  static Future<void> delete(String path) async {
    if (kIsWeb) {
      return;
    }
    _waiting.remove(_timestampOf(path));
    await _deleteQuietly(path);
    final String? dryPath = VoiceEffectsService.dryPathOf(path);
    if (dryPath != null) {
      await _deleteQuietly(dryPath);
    }
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      final File file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      AppLogger.debug('Failed to delete TTS file: $e', tag: 'TtsService');
    }
  }

  /// Deletes the scratch WAVs older than 10 minutes, except those of this run
  /// still waiting to be played.
  @visibleForTesting
  static Future<void> sweep({DateTime? at}) async {
    try {
      final Directory dir = Directory(await directoryPath());
      if (!await dir.exists()) return;
      final int now = (at ?? DateTime.now()).millisecondsSinceEpoch;
      for (final FileSystemEntity file in await dir.list().toList()) {
        final String? timestamp = file is File ? _timestampOf(file.path) : null;
        if (timestamp == null || _waiting.contains(timestamp)) continue;
        final int? madeAt = int.tryParse(timestamp);
        if (madeAt == null || now - madeAt <= _staleAfter.inMilliseconds) {
          continue;
        }
        await _deleteQuietly(file.path);
      }
    } catch (e) {
      AppLogger.error(
        'Failed to clean old wav files',
        tag: 'TtsService',
        error: e,
      );
    }
  }
}
