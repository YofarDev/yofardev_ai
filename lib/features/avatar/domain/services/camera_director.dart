import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/models/performance/performance.dart';
import '../../../../core/models/talking_phase.dart';

/// A rules-based camera: turns the avatar's situation into [CameraShot]
/// commands. No AI, no Flutter widgets, no Rive.
///
/// Rules, highest priority first, evaluated on every input:
/// 1. reduce motion: `medium`, emitted once as a cut, then nothing more;
/// 2. a journey running: `wide`, held until it ends;
/// 3. a scene event: `wide`, held 2.5 s;
/// 4. a prop out: `propInsert`;
/// 5. speaking: `medium` or `closeUp`, chosen in [onSentence] (see there);
///    every sentence pushes in slowly (creep). A higher rule that ends
///    mid-sentence gives back `medium` without waiting for the next one;
/// 6. composing, or the phase generating: `medium`;
/// 7. between two sentences of a reply (the phase still speaking): held;
/// 8. otherwise, 2.5 s later: `wide`.
///
/// The camera never cuts (the reduce-motion lock aside): the stage is one
/// drawing seen from one place, and its shots are at most 1.5 times the whole
/// stage, so a cut between two of them reads as a jump, not as an edit.
/// On the low quality tier ([setTier]) there is no creep. A command equal to
/// the current one is never emitted.
class CameraDirector {
  /// [now] is the injected clock, for how long a framing has held; the scene
  /// hold and the idle delay run on timers, so tests drive them with
  /// `fakeAsync`.
  CameraDirector({required this.now});

  final DateTime Function() now;

  /// Pull-back to `wide` (journey, scene event).
  static const Duration pullBack = Duration(milliseconds: 900);

  /// Push to `propInsert`.
  static const Duration propPush = Duration(milliseconds: 1000);

  /// Push to `medium` (composing, thinking, starting to speak).
  static const Duration mediumPush = Duration(milliseconds: 1600);

  /// Push from `medium` to `closeUp`.
  static const Duration closePush = Duration(milliseconds: 1800);

  /// Pull-back from `closeUp` to `medium`.
  static const Duration closeRelease = Duration(milliseconds: 2200);

  /// Pull-back to `wide` when nothing is going on.
  static const Duration idlePullBack = Duration(milliseconds: 2600);

  /// How long a scene event holds the camera wide.
  static const Duration sceneHold = Duration(milliseconds: 2500);

  /// How long nothing must happen before the idle pull-back.
  static const Duration idleDelay = Duration(milliseconds: 2500);

  /// Extra zoom each sentence pushes in.
  static const double creepPerSentence = 0.035;

  /// The most creep allowed on one framing.
  static const double maxCreep = 0.07;

  /// The time one sentence's creep takes.
  static const Duration creepDuration = Duration(seconds: 5);

  /// The least a framing holds before a sentence may change it.
  static const Duration minHold = Duration(seconds: 6);

  /// Intensity from which a sentence earns a close-up.
  static const double closeUpIntensity = 0.6;

  /// A `medium` that held this many sentences gives way to a close-up, so a
  /// long calm reply does not stay on one framing.
  static const int sentencesPerFraming = 4;

  final ValueNotifier<CameraShot> _shot = ValueNotifier<CameraShot>(
    CameraShot.initial,
  );

  bool _reduceMotion = false;
  QualityTier _tier = QualityTier.ultra;
  bool _journey = false;
  bool _sceneHold = false;
  AvatarProp _prop = AvatarProp.none;
  TalkingPhase _phase = TalkingPhase.idle;
  bool _composing = false;
  bool _speaking = false;

  int _sentences = 0;
  int _heldSentences = 0;
  double _creep = 0;
  DateTime? _framedAt;

  Timer? _sceneTimer;
  Timer? _idleTimer;
  bool _disposed = false;

  /// The current camera command.
  ValueListenable<CameraShot> get shot => _shot;

  void setReduceMotion(bool value) {
    _reduceMotion = value;
    _evaluate();
  }

  /// The quality tier in force: low drops the slow push-in.
  void setTier(QualityTier value) {
    _tier = value;
  }

  void setJourney(bool value) {
    _journey = value;
    _evaluate();
  }

  /// A scene cue (flare, meteor, ...): pull back and hold 2.5 s.
  void onSceneEvent() {
    _sceneHold = true;
    _sceneTimer?.cancel();
    _sceneTimer = Timer(sceneHold, () {
      _sceneTimer = null;
      _sceneHold = false;
      _evaluate();
    });
    _evaluate();
  }

  void setProp(AvatarProp value) {
    _prop = value;
    _evaluate();
  }

  void setPhase(TalkingPhase value) {
    _phase = value;
    _evaluate();
  }

  void setComposing(bool value) {
    _composing = value;
    _evaluate();
  }

  /// The avatar starts or stops speaking a reply. Starting a reply resets the
  /// sentence count; stopping changes nothing at once.
  void setSpeaking(bool value) {
    if (value && !_speaking) {
      _sentences = 0;
    }
    _speaking = value;
    _evaluate();
  }

  /// A sentence of the reply starts, with the director's emotion [intensity]
  /// (0..1).
  ///
  /// The first sentence of a reply frames `medium`. After it, a question, an
  /// intensity of at least 0.6 or a fifth sentence on the same `medium` earns
  /// a `closeUp`; any other frames `medium`. A framing holds [minHold] before
  /// a sentence changes it; a sentence that changes nothing adds creep.
  /// Higher rules (reduce motion, journey, scene event, prop) still win: the
  /// sentence is counted but frames nothing.
  void onSentence(String text, {required double intensity}) {
    if (_disposed) {
      return;
    }
    _sentences++;
    if (_reduceMotion || _journey || _sceneHold || _prop != AvatarProp.none) {
      return;
    }
    _cancelIdle();

    final Shot current = _shot.value.shot;
    final bool onFace = current == Shot.medium || current == Shot.closeUp;
    final bool closeUp =
        _sentences > 1 &&
        (text.trimRight().endsWith('?') ||
            intensity >= closeUpIntensity ||
            (current == Shot.medium && _heldSentences >= sentencesPerFraming));
    final Shot target = onFace && closeUp ? Shot.closeUp : Shot.medium;

    if (target != current && (!onFace || _heldLongEnough)) {
      _frame(target, switch (target) {
        Shot.closeUp => closePush,
        _ => current == Shot.closeUp ? closeRelease : mediumPush,
      }, creeps: true);
      _heldSentences = 1;
      return;
    }

    _heldSentences++;
    if (!_tier.allowsCameraCreep) {
      return;
    }
    final double creep = (_creep + creepPerSentence).clamp(0.0, maxCreep);
    if (creep <= _creep) {
      return;
    }
    _creep = creep;
    _shot.value = CameraShot(
      shot: current,
      move: CameraMove.ease,
      creep: creep,
      creepDuration: creepDuration,
      serial: _shot.value.serial + 1,
    );
  }

  bool get _heldLongEnough {
    final DateTime? framed = _framedAt;
    return framed == null || now().difference(framed) >= minHold;
  }

  void _evaluate() {
    if (_disposed) {
      return;
    }
    if (_reduceMotion) {
      _cancelIdle();
      if (_shot.value.shot != Shot.medium) {
        _frame(Shot.medium, Duration.zero, move: CameraMove.cut);
      }
      return;
    }
    if (_journey || _sceneHold) {
      _ease(Shot.wide, pullBack);
    } else if (_prop != AvatarProp.none) {
      _ease(Shot.propInsert, propPush);
    } else if (_speaking) {
      _cancelIdle();
      if (_shot.value.shot != Shot.closeUp) {
        _ease(Shot.medium, mediumPush);
      }
    } else if (_composing || _phase == TalkingPhase.generating) {
      _ease(Shot.medium, mediumPush);
    } else if (_phase == TalkingPhase.speaking) {
      _cancelIdle();
    } else if (_idleTimer == null && _shot.value.shot != Shot.wide) {
      _idleTimer = Timer(idleDelay, () {
        _idleTimer = null;
        _ease(Shot.wide, idlePullBack);
      });
    }
  }

  void _ease(Shot target, Duration duration) {
    _cancelIdle();
    if (_shot.value.shot != target) {
      _frame(target, duration);
    }
  }

  /// Commands [target]; with [creeps], its push-in starts right away.
  void _frame(
    Shot target,
    Duration duration, {
    CameraMove move = CameraMove.ease,
    bool creeps = false,
  }) {
    final bool creep = creeps && _tier.allowsCameraCreep;
    _creep = creep ? creepPerSentence : 0;
    _heldSentences = 0;
    _framedAt = now();
    _shot.value = CameraShot(
      shot: target,
      move: move,
      duration: duration,
      creep: _creep,
      creepDuration: creep ? creepDuration : Duration.zero,
      serial: _shot.value.serial + 1,
    );
  }

  void _cancelIdle() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }

  /// Cancels the timers and closes [shot].
  void dispose() {
    _disposed = true;
    _sceneTimer?.cancel();
    _sceneTimer = null;
    _cancelIdle();
    _shot.dispose();
  }
}
