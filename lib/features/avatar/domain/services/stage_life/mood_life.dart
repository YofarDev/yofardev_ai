import 'dart:math' as math;

import '../../../../../core/models/avatar_mood.dart';
import '../../../../../core/models/performance/viseme.dart';
import 'stage_life_frame.dart';

/// What a mood draws on the stage's avatar, in the view model's units (y down
/// is positive). [neutral] changes nothing.
class MoodFace {
  const MoodFace({
    this.brow = 0,
    this.browTilt = 0,
    this.lid = -1,
    this.gazeX = 0,
    this.gazeY = 0,
    this.yaw = 0,
    this.nod = 0,
    this.roll = 0,
    this.bendL = 0,
    this.bendR = 0,
    this.idleHead = .5,
    this.idleGaze = .25,
    this.first = Viseme.sil,
    this.rest = Viseme.sil,
    this.glancesBack = false,
  });

  static const MoodFace neutral = MoodFace(idleHead: 1, idleGaze: 1);

  static const MoodFace _happy = MoodFace(
    brow: .35,
    lid: -.9,
    nod: -.03,
    roll: .09,
    bendL: .56,
    bendR: .56,
    idleGaze: .6,
    first: Viseme.ih,
  );
  static const MoodFace _sad = MoodFace(
    brow: .15,
    browTilt: 1,
    lid: -.45,
    gazeX: -.2,
    gazeY: .8,
    nod: .13,
    roll: -.06,
    bendL: -1,
    bendR: -1,
    first: Viseme.pp,
    rest: Viseme.pp,
  );
  // Lower than -.6, the brows sink onto the glasses: the tilt does the rest.
  static const MoodFace _angry = MoodFace(
    brow: -.6,
    browTilt: -.85,
    lid: -.5,
    gazeY: -.4,
    nod: .10,
    bendL: -.8,
    bendR: -.8,
    first: Viseme.ss,
    rest: Viseme.pp,
  );
  static const MoodFace _surprised = MoodFace(
    brow: .9,
    nod: -.11,
    first: Viseme.oh,
  );
  static const MoodFace _thinking = MoodFace(
    brow: .1,
    lid: -.85,
    gazeX: .8,
    gazeY: -1,
    yaw: .10,
    nod: -.06,
    roll: .14,
    bendL: -.4,
    bendR: .17,
    first: Viseme.pp,
    rest: Viseme.pp,
    glancesBack: true,
  );
  static const MoodFace _embarrassed = MoodFace(
    brow: .2,
    browTilt: .5,
    lid: -.7,
    gazeX: -1,
    gazeY: .7,
    yaw: -.24,
    nod: .09,
    roll: .10,
    bendL: .39,
    bendR: -.2,
    first: Viseme.pp,
    rest: Viseme.pp,
    glancesBack: true,
  );

  static MoodFace of(AvatarMood mood) => switch (mood) {
    AvatarMood.neutral => neutral,
    AvatarMood.happy => _happy,
    AvatarMood.sad => _sad,
    AvatarMood.angry => _angry,
    AvatarMood.surprised => _surprised,
    AvatarMood.thinking => _thinking,
    AvatarMood.embarrassed => _embarrassed,
  };

  final double brow;

  /// 1 lifts the inner ends (worry), -1 drops them (anger).
  final double browTilt;

  /// How closed the eyes stay between two blinks: -1 open, 1 closed.
  final double lid;
  final double gazeX;
  final double gazeY;
  final double yaw;
  final double nod;
  final double roll;

  /// The corners of the mouth: 1 up, -1 down.
  final double bendL;
  final double bendR;

  /// How much of the idle head and eye moves stays.
  final double idleHead;
  final double idleGaze;

  /// The silent mouth as the mood comes, then once it has settled.
  final Viseme first;
  final Viseme rest;

  /// The eyes look away, and come back to the viewer now and then.
  final bool glancesBack;
}

// When each part starts and how long it takes, in seconds: the brows lead, the
// head follows.
const (double, double) _browTime = (0, .2), _lidTime = (.06, .2);
const (double, double) _gazeTime = (.12, .12), _headTime = (0, .5);
const (double, double) _mouthTime = (.08, .25), _startled = (0, .12);
// The open mouth of a mood lasts this long.
const double _firstMouth = 2.5;
// The eyes are away for [_away] of every [_glanceEvery] seconds.
const double _glanceEvery = 6.5, _away = 5, _glanceSpeed = 12;

/// Eases the avatar's face from one mood to the next.
class MoodLife {
  AvatarMood? _mood;
  MoodFace _from = MoodFace.neutral, _to = MoodFace.neutral;
  double _age = 0, _glance = 1;

  /// The face of this frame.
  MoodFace get now => _now;
  MoodFace _now = MoodFace.neutral;

  bool get isNeutral => _mood == null || _mood == AvatarMood.neutral;

  /// The mouth while nobody speaks.
  Viseme get mouth => _age < _firstMouth ? _to.first : _to.rest;

  /// Advances by [dt] towards [mood]. [calm]: the eyes hold still (reduced
  /// motion).
  void step(double dt, AvatarMood mood, {bool calm = false}) {
    if (mood != _mood) {
      // The first frame wears its mood already, without its opening.
      final bool first = _mood == null;
      _mood = mood;
      _from = _now;
      _to = MoodFace.of(mood);
      _age = first ? _firstMouth : 0;
    } else {
      _age += dt;
    }
    final bool away = calm || !_to.glancesBack || _age % _glanceEvery < _away;
    _glance = glide(_glance, away ? 1 : 0, _glanceSpeed, dt);

    final double brow = _part(_browTime), lid = _part(_lidTime);
    final double gaze = _part(_gazeTime), head = _part(_headTime);
    final double mouth = _part(_mouthTime);
    double mix(double from, double to, double k) => from + (to - from) * k;
    _now = MoodFace(
      brow: mix(_from.brow, _to.brow, brow),
      browTilt: mix(_from.browTilt, _to.browTilt, brow),
      lid: mix(_from.lid, _to.lid, lid),
      gazeX: mix(_from.gazeX, _to.gazeX * _glance, gaze),
      gazeY: mix(_from.gazeY, _to.gazeY * _glance, gaze),
      yaw: mix(_from.yaw, _to.yaw, head),
      nod: mix(_from.nod, _to.nod, head),
      roll: mix(_from.roll, _to.roll, head),
      bendL: mix(_from.bendL, _to.bendL, mouth),
      bendR: mix(_from.bendR, _to.bendR, mouth),
      idleHead: mix(_from.idleHead, _to.idleHead, head),
      idleGaze: mix(_from.idleGaze, _to.idleGaze, head),
    );
  }

  /// How far (0..1) a part timed ([time]: delay, duration) has come.
  double _part((double, double) time) {
    final (double delay, double length) = _mood == AvatarMood.surprised
        ? _startled
        : time;
    final double t = math.min(1, math.max(0, (_age - delay) / length));
    return t * t * (3 - 2 * t);
  }
}
