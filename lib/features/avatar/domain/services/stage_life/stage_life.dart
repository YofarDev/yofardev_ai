import 'dart:math' as math;

import '../../../../../core/models/avatar_config.dart';
import '../../../../../core/models/avatar_gesture.dart';
import 'avatar_life.dart';
import 'beach_life.dart';
import 'cafe_life.dart';
import 'costume_life.dart';
import 'covering_life.dart';
import 'fire_life.dart';
import 'forest_life.dart';
import 'greenhouse_life.dart';
import 'library_life.dart';
import 'living_room_life.dart';
import 'owl_life.dart';
import 'ship_life.dart';
import 'stage_life_frame.dart';
import 'train_life.dart';
import 'workshop_life.dart';

/// What the performance asks of the avatar this frame (all -1..1, but
/// [viseme] and [speaking]). It takes over from the idle life while
/// [speaking] is true or a head target holds.
class StageActing {
  const StageActing({
    this.speaking = false,
    this.held = false,
    this.yaw = 0,
    this.pitch = 0,
    this.roll = 0,
    this.gazeX = 0,
    this.gazeY = 0,
    this.brow = 0,
    this.viseme = 0,
    this.blinkSerial = 0,
  });

  /// The avatar talks (its mouth belongs to the speech).
  final bool speaking;

  /// The director holds the head somewhere (thinking, a tool, the caret).
  final bool held;

  /// To the avatar's left on screen is negative, up is positive.
  final double yaw;
  final double pitch;
  final double roll;
  final double gazeX;
  final double gazeY;
  final double brow;

  /// `Viseme.index`.
  final int viseme;

  /// Goes up by one for each blink the speech asks for.
  final int blinkSerial;
}

// Cross-fade of a place, and how close to its end it counts as done.
const double _fadeSpeed = 6, _fadeDone = .005;
// Light of the hut and of the rooftop (the campfire's comes from the fire, the
// other places' from their own life).
const int _hutLit = 0xFFFFC1A6, _hutShade = 0xFF6B9FF8, _hutRim = 0xFFFFB060;
const int _roofLit = 0xFFFFD0B4, _roofShade = 0xFF7F9BE0;
const int _roofRim = 0xFFFFB46A;
const double _hutRimStrength = .76, _roofRimStrength = .75;
// How fast the acting takes over and gives back.
const double _speakSpeed = 6, _headSpeed = 5, _fingerSpeed = 8;
const double _idleWhileActing = .15;
// The blink the speech asks for.
const double _blinkClose = .07, _blinkOpen = .12;
const Set<StageSound> _campfireSounds = <StageSound>{
  StageSound.owl,
  StageSound.embers0,
  StageSound.embers1,
};
// Reduced motion.
const double _stillWind = .15, _stillIdle = .3, _stillGesture = .4;
const double _stillFireSpeed = 1.5;
// How fast an interrupted gesture leaves.
const double _releaseSpeed = 8;

/// What a gesture adds on top of the head and the face.
class _Offset {
  double lookX = 0, lookY = 0, roll = 0, brow = 0, gazeX = 0, gazeY = 0;

  void clear() => lookX = lookY = roll = brow = gazeX = gazeY = 0;

  void add(_Offset other) {
    lookX += other.lookX;
    lookY += other.lookY;
    roll += other.roll;
    brow += other.brow;
    gazeX += other.gazeX;
    gazeY += other.gazeY;
  }

  void fade(double k) {
    lookX *= k;
    lookY *= k;
    roll *= k;
    brow *= k;
    gazeX *= k;
    gazeY *= k;
  }
}

/// The whole stage's life: the fire, the owl, the places drawn over them, the
/// avatar's idle life, the place on screen, what the performance asks and the
/// costume. One [step] per frame gives every value to write.
class StageLife {
  StageLife({int? seed}) : this._(math.Random(seed));

  StageLife._(math.Random seeds)
    : _campfire = <StageLifePart>[
        // The order matters: the owl reacts to the fire, the avatar to both.
        FireLife(seeds.nextInt(1 << 30)),
        OwlLife(seeds.nextInt(1 << 30)),
      ],
      _avatar = AvatarLife(seeds.nextInt(1 << 30)),
      _room = LivingRoomLife(seeds.nextInt(1 << 30)),
      _train = TrainLife(seeds.nextInt(1 << 30)),
      _costume = CostumeLife(seeds.nextInt(1 << 30)),
      _later = <CoveringLife>[
        LibraryLife(seeds.nextInt(1 << 30)),
        CafeLife(seeds.nextInt(1 << 30)),
        BeachLife(seeds.nextInt(1 << 30)),
        ForestLife(seeds.nextInt(1 << 30)),
        ShipLife(seeds.nextInt(1 << 30)),
        WorkshopLife(seeds.nextInt(1 << 30)),
        GreenhouseLife(seeds.nextInt(1 << 30)),
      ];

  final List<StageLifePart> _campfire;
  final AvatarLife _avatar;
  final LivingRoomLife _room;
  final TrainLife _train;
  final CostumeLife _costume;

  /// The places whose pictures are loaded when they are wanted.
  final List<CoveringLife> _later;

  /// The places drawn over the campfire, the hut and the rooftop, each over the
  /// ones before it, and how much of each shows (0..1).
  late final List<CoveringLife> _covers = <CoveringLife>[
    _room,
    _train,
    ..._later,
  ];
  late final List<double> _shown = List<double>.filled(_covers.length, 0);

  final StageLifeFrame _frame = StageLifeFrame();

  /// Reduced motion: no wind in the hair, small idle head moves, a steady
  /// fire.
  bool reduceMotion = false;

  // ---- place
  StagePlace _place = StagePlace.campfire;
  StagePlace? _settled = StagePlace.campfire;
  double _w1 = 0, _w2 = 0;

  // ---- the fire's light, smoothed under reduced motion
  bool _lightKnown = false;
  double _fire = 0, _ground = 0, _rim = 0, _red = 0, _green = 0, _blue = 0;

  // ---- acting
  double _speakWeight = 0, _headWeight = 0;
  // Last asked head, kept while the weight fades out.
  double _yaw = 0, _pitch = 0, _roll = 0, _gazeX = 0, _gazeY = 0;
  int? _blinkSerial;
  double _blinkAge = _blinkClose + _blinkOpen;

  // ---- gestures
  AvatarGesture? _gesture;
  double _gestureAge = 0;
  int _ended = 0;
  bool _done = false;
  final _Offset _playing = _Offset();
  final _Offset _leaving = _Offset();
  final _Offset _total = _Offset();

  /// Advances by [dt] seconds towards [place] and returns the frame to write.
  StageLifeFrame step(
    double dt, {
    required StagePlace place,
    StageActing acting = const StageActing(),
  }) {
    final double step = dt.clamp(0, .1).toDouble();
    _frame.begin(step);
    if (reduceMotion) {
      _frame.wind = _stillWind;
      _frame.numbers['vent'] = _stillWind;
    }
    for (final StageLifePart life in _campfire) {
      life.advance(_frame);
      // Nor does the avatar react to a fire and an owl that are not there.
      if (_away) {
        _frame.events.clear();
        _frame.glow = 1;
      }
    }
    for (int i = 0; i < _covers.length; i++) {
      final CoveringLife cover = _covers[i];
      if (place != cover.place && _shown[i] == 0) continue;
      if (_shown[i] == 0) cover.arrive();
      cover
        ..calm = reduceMotion
        ..advance(_frame);
    }
    _avatar.advance(_frame);
    _frame.end();
    _steadyFire(step);
    _act(step, acting);
    _gesturing(step);
    _show(step, place);
    _costume
      ..calm = reduceMotion
      ..advance(_frame, speaking: acting.speaking, gesturing: _gesture != null);
    if (_costume.hidesSalute) _frame.wave = false;
    return _frame;
  }

  /// The user touched [touch] (ignored in a place that does not have it).
  void touch(StageTouch touch) {
    if (_touchable.contains(touch)) _frame.touches.add(touch);
  }

  /// A finger wipes the window at ([x], [y]), in the place's own px (ignored in
  /// a place without a window to wipe).
  void wipe(double x, double y) {
    if (!_touchable.contains(StageTouch.window)) return;
    _frame.rubs.add((x, y));
    _frame.touches.add(StageTouch.window);
  }

  /// The life of the place on screen, or null for the ones drawn first.
  CoveringLife? get _here =>
      _covers.where((CoveringLife cover) => cover.place == _place).firstOrNull;

  Set<StageTouch> get _touchable =>
      _here?.touches ??
      (_place == StagePlace.campfire
          ? const <StageTouch>{StageTouch.fire, StageTouch.owl}
          : const <StageTouch>{});

  /// The lamp of the place on screen, or the living room's.
  LampLife get _lamp => switch (_here) {
    final LampLife here => here,
    _ => _room,
  };

  /// Whether that lamp is lit.
  bool get lampOn => _lamp.lampOn;

  /// Lights the lamp or puts it out, as a touch would; from a place without
  /// one, the living room will be found that way.
  void setLamp({required bool on}) {
    if (_here is! LampLife) {
      _room.lampOn = on;
    } else if (_lamp.lampOn != on) {
      touch(StageTouch.lamp);
    }
  }

  /// Whether the train's curtains are open.
  bool get curtainOpen => _train.curtainOpen;

  /// Whether the train is in its tunnel (its sound is closed in).
  bool get inTunnel => _place == StagePlace.trainCompartment && _train.inTunnel;

  /// Sends the train into the tunnel now, not when its time comes (tests and
  /// debug builds: no touch does it). Ignored in another place and under
  /// reduced motion.
  void startTunnel() {
    if (_place == StagePlace.trainCompartment && !reduceMotion) {
      _train.startTunnel();
    }
  }

  /// The user drags on the stage: the avatar looks there (-1..1 each way,
  /// down is positive). `lookAt(0, 0)` lets go.
  void lookAt(double x, double y) {
    _frame.fingerX = x.clamp(-1, 1).toDouble();
    _frame.fingerY = y.clamp(-1, 1).toDouble();
  }

  /// Puts [costume] on the avatar, [now] or with a short fade to dark. One that
  /// is not drawn is the everyday clothes.
  void dress(AvatarCostume costume, {bool now = false}) =>
      _costume.wear(costume, now: now);

  /// The costume on screen.
  AvatarCostume get worn => _costume.worn;

  /// Plays [gesture]; [gestureDone] is true on the frame it ends.
  void play(AvatarGesture gesture) {
    if (_gesture != null) {
      _ended++;
      _leaving.add(_playing);
      _playing.clear();
    }
    // The salute is drawn with the hoodie's arm: in armour or under a cape, the
    // hello is a nod and the costume's own move.
    final bool covered = gesture == AvatarGesture.wave && _costume.hidesSalute;
    if (covered) _costume.greet();
    _gesture = covered ? AvatarGesture.nod : gesture;
    _gestureAge = 0;
  }

  /// True for one frame when the gesture asked for by [play] is over.
  bool get gestureDone => _done;

  /// The place whose picture is fully on screen, or null while two mix.
  StagePlace? get settledPlace => _settled;

  /// The place the avatar is in or on its way to.
  StagePlace get place => _place;

  /// Every place that shows, whole or in part.
  Set<StagePlace> get onScreen => <StagePlace>{
    _place,
    for (int i = 0; i < _covers.length; i++)
      if (_shown[i] > 0) _covers[i].place,
  };

  /// The view model numbers of the places that do not move sideways.
  Iterable<String> get coveringNumbers =>
      _covers.map((CoveringLife cover) => cover.opacity);

  bool get _away => _settled != null && _settled != StagePlace.campfire;

  /// Shows [place] at once, without a cross-fade (the first frame).
  void jumpTo(StagePlace place) {
    _place = place;
    _settled = place;
    _w1 = _hutWeight(place);
    _w2 = _roofWeight(place);
    for (int i = 0; i < _covers.length; i++) {
      _shown[i] = place == _covers[i].place ? 1 : 0;
    }
  }

  // The rooftop is drawn over the hut, the hut over the campfire.
  static double _hutWeight(StagePlace place) =>
      place == StagePlace.mountainHut || place == StagePlace.rooftop ? 1 : 0;
  static double _roofWeight(StagePlace place) =>
      place == StagePlace.rooftop ? 1 : 0;

  void _steadyFire(double dt) {
    final Map<String, double> n = _frame.numbers;
    final int lit = _frame.colors['cLit']!;
    if (!reduceMotion || !_lightKnown) {
      _lightKnown = true;
      _fire = n['fire']!;
      _ground = n['feu_sol']!;
      _rim = n['rimA']!;
      _red = ((lit >> 16) & 255).toDouble();
      _green = ((lit >> 8) & 255).toDouble();
      _blue = (lit & 255).toDouble();
      return;
    }
    double towards(double from, double to) =>
        glide(from, to, _stillFireSpeed, dt);
    n['fire'] = _fire = towards(_fire, n['fire']!);
    n['feu_sol'] = _ground = towards(_ground, n['feu_sol']!);
    n['rimA'] = _rim = towards(_rim, n['rimA']!);
    _red = towards(_red, ((lit >> 16) & 255).toDouble());
    _green = towards(_green, ((lit >> 8) & 255).toDouble());
    _blue = towards(_blue, (lit & 255).toDouble());
    _frame.colors['cLit'] =
        0xFF000000 |
        (_red.round() << 16) |
        (_green.round() << 8) |
        _blue.round();
  }

  /// Lays the acting over the idle life written in the frame.
  void _act(double dt, StageActing acting) {
    final bool takes = acting.speaking || acting.held;
    final bool finger = _frame.fingerX.abs() + _frame.fingerY.abs() > .001;
    _speakWeight = glide(
      _speakWeight,
      acting.speaking ? 1 : 0,
      _speakSpeed,
      dt,
    );
    _headWeight = glide(
      _headWeight,
      takes && !finger ? 1 : 0,
      finger ? _fingerSpeed : _headSpeed,
      dt,
    );
    if (takes) {
      _yaw = acting.yaw;
      _pitch = acting.pitch;
      _roll = acting.roll;
      _gazeX = acting.gazeX;
      _gazeY = acting.gazeY;
    }

    final Map<String, double> n = _frame.numbers;
    final double w = _headWeight;
    double mix(double idle, double asked) => idle + (asked - idle) * w;
    final double scale = reduceMotion ? _stillIdle : 1;
    final double idleX = n['lookX']! * scale;
    final double idleY = n['lookY']! * scale;
    // The rig's y is down positive, the acting's pitch is up positive.
    n['lookX'] = mix(idleX, _yaw) + _idleWhileActing * w * idleX;
    n['lookY'] = mix(idleY, -_pitch) + _idleWhileActing * w * idleY;
    n['roll'] = mix(n['roll']!, _roll);
    n['gazeX'] = mix(n['gazeX']!, _gazeX);
    n['gazeY'] = mix(n['gazeY']!, -_gazeY);
    n['brow'] = n['brow']! * (1 - .7 * _speakWeight) + acting.brow;
    if (acting.speaking) n['viseme'] = acting.viseme.toDouble();
    _actBlink(dt, acting.blinkSerial);
  }

  void _actBlink(double dt, int serial) {
    final int? seen = _blinkSerial;
    if (seen != null && serial > seen) _blinkAge = 0;
    _blinkSerial = serial;
    if (_blinkAge >= _blinkClose + _blinkOpen) return;
    _blinkAge += dt;
    final double closed = _blinkAge < _blinkClose
        ? _blinkAge / _blinkClose
        : math.max(0, 1 - (_blinkAge - _blinkClose) / _blinkOpen);
    _frame.numbers['blink'] = math.max(
      _frame.numbers['blink']!,
      -1 + 2 * closed,
    );
  }

  /// Runs the gesture and adds its offsets, then clamps the head and face.
  void _gesturing(double dt) {
    _leaving.fade(math.exp(-dt * _releaseSpeed));
    _playing.clear();
    _frame.wave = false;
    final AvatarGesture? gesture = _gesture;
    if (gesture != null) {
      _gestureAge += dt;
      if (_gestureAge >= _duration(gesture)) {
        _gesture = null;
        _ended++;
      } else {
        _shape(gesture, _gestureAge / _duration(gesture));
      }
    }
    _done = _ended > 0;
    if (_done) _ended--;

    _total
      ..clear()
      ..add(_playing)
      ..add(_leaving);
    if (reduceMotion) _total.fade(_stillGesture);
    _write('lookX', _total.lookX);
    _write('lookY', _total.lookY);
    _write('roll', _total.roll);
    _write('gazeX', _total.gazeX);
    _write('gazeY', _total.gazeY);
    _write('brow', _total.brow);
    if (reduceMotion) _frame.numbers['roll'] = 0;
  }

  void _write(String key, double offset) => _frame.numbers[key] =
      (_frame.numbers[key]! + offset).clamp(-1, 1).toDouble();

  /// 0 for the gestures this stage does not have.
  static double _duration(AvatarGesture gesture) => switch (gesture) {
    AvatarGesture.wave => 2.1,
    AvatarGesture.nod => .9,
    AvatarGesture.headshake => 1.1,
    AvatarGesture.think => 1.8,
    AvatarGesture.laugh => 1.3,
    _ => 0,
  };

  /// The offsets of [gesture] at [u] (0..1), all starting and ending at 0.
  void _shape(AvatarGesture gesture, double u) {
    double ease(double a, double b) {
      final double t = ((u - a) / (b - a)).clamp(0, 1).toDouble();
      return t * t * (3 - 2 * t);
    }

    double bumps(int count) {
      final double s = math.sin(math.pi * count * u);
      return s * s;
    }

    switch (gesture) {
      case AvatarGesture.wave:
        _frame.wave = true;
      case AvatarGesture.nod:
        _playing.lookY = .35 * bumps(2);
      case AvatarGesture.headshake:
        _playing.lookX =
            .45 * math.sin(3 * math.pi * u) * (1 - .7 * u) * ease(0, .12);
      case AvatarGesture.think:
        final double k = ease(0, .25) * (1 - ease(.75, 1));
        _playing
          ..lookX = .3 * k
          ..lookY = -.35 * k
          ..gazeX = .4 * k
          ..gazeY = -.4 * k
          ..roll = .25 * k
          ..brow = .35 * k;
      case AvatarGesture.laugh:
        final double k = ease(0, .15) * (1 - ease(.75, 1));
        _playing
          ..lookY = -.3 * bumps(3) * (1 - .3 * u)
          ..roll = .25 * k
          ..brow = .4 * k;
      case _:
        break;
    }
  }

  /// Eases the cross-fade towards [place] and writes what depends on it.
  void _show(double dt, StagePlace place) {
    _place = place;
    final int count = _covers.length;
    final int over = _covers.indexWhere(
      (CoveringLife cover) => cover.place == place,
    );
    // On the way to a covering place, what it covers stays as it is.
    final double t1 = over < 0 ? _hutWeight(place) : _w1;
    final double t2 = over < 0 ? _roofWeight(place) : _w2;
    // On the way out, the next place is already there underneath: what a whole
    // place hides changes at once.
    bool hidden = false;
    bool there = true;
    double ease(double from, double to) {
      final double next = hidden ? to : glide(from, to, _fadeSpeed, dt);
      if ((next - to).abs() >= _fadeDone) there = false;
      return next;
    }

    for (int i = count - 1; i >= 0; i--) {
      final double from = _shown[i];
      _shown[i] = ease(from, i == over ? 1 : (i < over ? from : 0));
      hidden = hidden || from == 1;
    }
    _w1 = ease(_w1, t1);
    _w2 = ease(_w2, t2);
    if (reduceMotion || there) {
      jumpTo(place);
    } else {
      _settled = null;
    }

    final Map<String, double> n = _frame.numbers;
    final Map<String, int> c = _frame.colors;
    double strength = n['rimA']!;
    strength += (_hutRimStrength - strength) * _w1;
    strength += (_roofRimStrength - strength) * _w2;
    PlaceLight light = (
      lit: mixColor(mixColor(c['cLit']!, _hutLit, _w1), _roofLit, _w2),
      shade: mixColor(mixColor(c['cShade']!, _hutShade, _w1), _roofShade, _w2),
      rim: mixColor(mixColor(c['cRim']!, _hutRim, _w1), _roofRim, _w2),
      rimStrength: strength,
    );
    double open = 1, left = 0;
    for (int i = 0; i < count; i++) {
      final CoveringLife cover = _covers[i];
      final double k = _shown[i];
      light = mixLight(light, cover.light, k);
      left += (cover.leftLight - left) * k;
      open *= 1 - k;
      n[cover.opacity] = k;
    }
    c['cLit'] = light.lit;
    c['cShade'] = light.shade;
    c['cRim'] = light.rim;
    n['rimA'] = light.rimStrength;
    n['lumiereGauche'] = left;
    n['fire'] = n['fire']! * (1 - _w2) * open;
    // What is fully covered is not drawn.
    n['bgFeu'] = open == 0 ? 0 : 1;
    n['bgRefuge'] = _w2 > .99 ? 0 : _w1;
    n['bgToits'] = _w2;
    n['zoom'] = 1;
    n['camX'] = 416;
    n['camY'] = 624;
    n['light'] = 1;
    n['parallax'] = 0;
    n['nuit'] = 0;
    n['gust'] = 0;

    // Away from the campfire, nobody hears its fire and its owl.
    if (_away) {
      _frame.sounds.removeWhere(_campfireSounds.contains);
      _frame.triggers.clear();
    }
  }
}
