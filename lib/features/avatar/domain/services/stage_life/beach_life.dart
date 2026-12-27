import 'dart:math' as math;

import 'covering_life.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
// Two waves, out of phase; each runs up the sand fast and goes back slowly.
const double _waveLength = 7.5, _otherLength = 9.7, _runUp = .36;
const double _reach = .8, _bigReach = 1.5;
const double _bigMin = 25, _bigMax = 60;
const double _dries = 5;
// The gull: on its post, off when touched, back later.
const Spot _post = (648, 796);
const double _offLength = 3.4, _backLength = 3.6;
const double _awayMin = 7, _awayMax = 14;
const double _lookMin = 2.5, _lookMax = 7, _lookLength = .9;
const double _fidgetLength = .45;
const double _flockMin = 30, _flockMax = 75, _flockLength = 24;

const PlaceLight _sun = (
  lit: 0xFFFFF7E8,
  shade: 0xFFA6B8DC,
  rim: 0xFFFFF2CC,
  rimStrength: .6,
);

/// What the gull is doing.
enum _Gull { sits, leaves, away, lands }

/// The beach in full sun: clouds, waves that wet the sand, birds far away and
/// a gull on its post.
///
/// Under reduced motion the gull stays on its post and calls, the clouds hold
/// still and the waves are small.
class BeachLife extends CoveringLife {
  BeachLife(int seed) : this._(math.Random(seed));

  BeachLife._(this._random)
    : _big = Now(_random, _bigMin, _bigMax),
      _looks = Now(_random, _lookMin, _lookMax),
      _flock = Now(_random, _flockMin, _flockMax, first: 9),
      super(
        place: StagePlace.beach,
        opacity: 'bgPlage',
        light: _sun,
        touches: const <StageTouch>{StageTouch.seagull, StageTouch.wave},
      );

  final math.Random _random;
  final Now _big, _looks, _flock;
  final Passing _birds = Passing(_flockLength);
  final Rounds _clouds = Rounds(
    <String, double>{
      'plageNuagesA': 170,
      'plageNuagesB': 120,
      'plageNuagesC': 260,
    },
    from: <String, double>{'plageNuagesA': .62, 'plageNuagesC': .2},
  );

  double _wavePhase = 0, _otherPhase = .55;
  double _waveReach = _reach;
  bool _bigNext = false;
  double _wet = 0;

  _Gull _gull = _Gull.sits;
  double _gullAge = 0, _awayFor = 0;
  double _lookAge = _lookLength, _fidgetAge = _fidgetLength;
  double _beat = 0;

  @override
  void advance(StageLifeFrame frame) {
    _clouds.advance(frame, speed: calm ? 0 : .6 + frame.wind);
    _sea(frame);
    _gullLife(frame);
    if (_flock.comes(frame.dt) && !calm) _birds.start();
    frame.numbers['plageOiseaux'] = _birds.advance(frame.dt);
  }

  /// How far up the sand a wave is at [phase], 0..1.
  static double _swash(double phase) => phase < _runUp
      ? soften(phase / _runUp)
      : 1 - soften((phase - _runUp) / (1 - _runUp));

  void _sea(StageLifeFrame frame) {
    final double dt = frame.dt;
    if (frame.touches.contains(StageTouch.wave)) {
      _bigNext = true;
      // It comes now: what is left of the wave there goes back first.
      if (_wavePhase > _runUp) _wavePhase = math.max(_wavePhase, .86);
    }
    if (_big.comes(dt)) _bigNext = true;
    _wavePhase += dt / _waveLength;
    if (_wavePhase >= 1) {
      _wavePhase -= 1;
      _waveReach = _bigNext && !calm
          ? _bigReach
          : _reach * (.8 + .3 * _random.nextDouble());
      if (_waveReach == _bigReach) frame.events.add(StageLifeEvent.bigWave);
      _bigNext = false;
    }
    _otherPhase = (_otherPhase + dt / _otherLength) % 1;
    final double small = calm ? .5 : 1;
    final double up = _swash(_wavePhase);
    final double wave = up * _waveReach * small;
    frame.tide = up * _waveReach;
    // The sand keeps the wave's shine while it dries.
    _wet = math.max(_wet - dt / _dries, math.min(1, up * _waveReach));
    final Map<String, double> n = frame.numbers;
    n['plageVague'] = wave;
    n['plageVagueB'] = _swash(_otherPhase) * small;
    n['plageMouille'] = soften(_wet);
  }

  /// The end of a staring contest, once.
  GullCue _verdict(StageLifeFrame frame) {
    final GullCue cue = frame.gull;
    if (cue == GullCue.yields || cue == GullCue.wins) frame.gull = GullCue.none;
    return cue;
  }

  void _gullLife(StageLifeFrame frame) {
    _gullAge += frame.dt;
    switch (_gull) {
      case _Gull.sits:
        if (frame.touches.contains(StageTouch.seagull)) {
          frame.sounds.add(StageSound.gull);
          if (calm) {
            _lookAge = _fidgetAge = 0;
          } else {
            frame.sounds.add(StageSound.flap);
            _turnTo(_Gull.leaves);
          }
          return _show(frame);
        }
        switch (_verdict(frame)) {
          case GullCue.yields when !calm:
            frame.sounds.add(StageSound.flap);
            _turnTo(_Gull.leaves);
          case GullCue.wins:
            frame.sounds.add(StageSound.gull);
            _lookAge = _fidgetAge = 0;
          case GullCue.yields || GullCue.held || GullCue.none:
            break;
        }
      case _Gull.leaves:
        if (_gullAge >= _offLength) {
          _awayFor = _awayMin + (_awayMax - _awayMin) * _random.nextDouble();
          _turnTo(_Gull.away);
        }
      case _Gull.away:
        if (_gullAge >= _awayFor) _turnTo(_Gull.lands);
      case _Gull.lands:
        if (_gullAge >= _backLength) {
          _fidgetAge = 0;
          _turnTo(_Gull.sits);
        }
    }
    _show(frame);
  }

  void _show(StageLifeFrame frame) {
    _sit(frame);
    _fly(frame);
  }

  void _turnTo(_Gull next) {
    _gull = next;
    _gullAge = 0;
  }

  void _sit(StageLifeFrame frame) {
    if (_looks.comes(frame.dt) && frame.gull != GullCue.held) {
      _lookAge = 0;
      if (_random.nextDouble() < .3) _fidgetAge = 0;
    }
    _lookAge = math.min(_lookLength, _lookAge + frame.dt);
    _fidgetAge = math.min(_fidgetLength, _fidgetAge + frame.dt);
    final Map<String, double> n = frame.numbers;
    n['plageMouette'] = _gull == _Gull.sits ? 1 : 0;
    n['plageMouetteTete'] = soften(1.6 * bump(_lookAge, _lookLength));
    n['plageMouetteCorps'] =
        .25 +
        .2 * math.sin(frame.t * 1.9) +
        .5 * bump(_fidgetAge, _fidgetLength);
  }

  /// Off to the left over the sea, and back from the right.
  void _fly(StageLifeFrame frame) {
    final Map<String, double> n = frame.numbers;
    final bool leaves = _gull == _Gull.leaves;
    if (!leaves && _gull != _Gull.lands) {
      n['plageVol'] = 0;
      return;
    }
    final double k = _gullAge / (leaves ? _offLength : _backLength);
    final double eased = leaves ? .35 * k + .65 * k * k : 1 - (1 - k) * (1 - k);
    final (double x, double y) = leaves
        ? along(_post, (560, 640), (330, 470), (-120, 330), eased)
        : along((930, 380), (800, 470), (700, 640), _post, eased);
    // It beats hard to leave the post and to stop on it, and glides between.
    final double effort = leaves ? 1 - soften(k / .75) : soften((k - .45) / .4);
    _beat += frame.dt * (1.4 + 2.6 * effort);
    n['plageVol'] = 1;
    n['plageVolSens'] = 1;
    n['plageVolX'] = x;
    n['plageVolY'] = y;
    n['plageVolTaille'] = leaves ? 1 - .35 * eased : .72 + .28 * eased;
    n['plageVolPente'] = leaves
        ? .3 * (1 - soften(k / .6))
        : -.16 * (1 - soften(k / .5)) + .3 * soften((k - .6) / .4);
    n['plageAiles'] =
        (.5 - .5 * math.cos(2 * math.pi * _beat)) * (.3 + .7 * effort);
  }
}
