import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show ValueListenable, kIsWeb, kReleaseMode;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rive/rive.dart';

import '../../../../../core/models/avatar_scene.dart';
import '../../../../../core/models/performance/performance.dart';
import '../../../../../core/models/talking_phase.dart';
import '../../../../../core/utils/logger.dart';
import '../../../domain/models/face_frame.dart';
import '../../../domain/models/head_pose.dart';
import '../../../domain/services/face_performer.dart';
import '../../../domain/services/head_motion_solver.dart';
import '../../../domain/services/stage_life/place_looks.dart';
import '../../../domain/services/stage_life/stage_life.dart';
import '../../../domain/services/stage_life/stage_life_frame.dart';
import '../../bloc/avatar_state.dart';
import '../../rive/ghibli_stage_contract.dart';
import '../../rive/mouth_anchor_source.dart';
import '../../rive/stage_pictures.dart';
import '../stage_camera.dart';
import 'avatar_zone_hit_gate.dart';
import 'mouth_anchor_reader.dart';

/// The home stage: the place and the avatar in one Rive file
/// (`stage.riv`), written every frame from a [StageLife].
///
/// Each tick steps the [FacePerformer], the [HeadMotionSolver] and the life,
/// then writes what moved. Nothing rebuilds per frame, and the ticker never
/// stops while the app is resumed (a paused file stops painting).
class RiveStageView extends StatefulWidget {
  const RiveStageView({
    super.key,
    required this.avatarState,
    this.phase = TalkingPhase.idle,
    this.facePerformer,
    this.headSolver,
    this.faceOverride,
    this.mouthAnchor,
    this.tier,
    this.onSceneShown,
    this.onPropTapped,
    this.onAvatarTapped,
    this.onGestureDone,
    this.onPresenceDone,
    this.onSound,
    this.onTunnel,
    this.life,
    this.riveFactory,
  });

  static const Fit fit = Fit.cover;
  static const Size artboard = Size(832, 1248);

  /// The lips, from the mouth node, in the node's space.
  static const Offset mouthOffset = Offset(1, -28);

  /// What can be touched at the campfire, in the place's own artboard px
  /// (before [_backScale] and `cadre`).
  static const Rect fireZone = Rect.fromLTRB(590, 580, 790, 990);
  static const Rect owlZone = Rect.fromLTRB(605, 225, 775, 450);

  /// What can be touched in the living room, in artboard px (this place does
  /// not move sideways).
  static const Rect lampZone = Rect.fromLTRB(62, 535, 216, 795);
  static const Rect catZone = Rect.fromLTRB(577, 655, 756, 778);

  /// The same for the places without a rule of their own.
  static const Map<StagePlace, Map<StageTouch, Rect>> zones =
      <StagePlace, Map<StageTouch, Rect>>{
        StagePlace.livingRoom: <StageTouch, Rect>{
          StageTouch.lamp: lampZone,
          StageTouch.cat: catZone,
        },
        StagePlace.library: <StageTouch, Rect>{
          StageTouch.clock: Rect.fromLTRB(113, 268, 300, 830),
          StageTouch.lamp: Rect.fromLTRB(608, 515, 765, 815),
          StageTouch.storm: Rect.fromLTRB(300, 70, 530, 520),
        },
        StagePlace.cafe: <StageTouch, Rect>{
          StageTouch.espresso: Rect.fromLTRB(600, 470, 832, 840),
          StageTouch.window: Rect.fromLTRB(273, 137, 551, 530),
        },
        StagePlace.beach: <StageTouch, Rect>{
          StageTouch.seagull: Rect.fromLTRB(625, 720, 725, 840),
          StageTouch.wave: Rect.fromLTRB(0, 690, 832, 900),
        },
        StagePlace.forestCabin: <StageTouch, Rect>{
          StageTouch.squirrel: Rect.fromLTRB(520, 58, 654, 190),
          StageTouch.branch: Rect.fromLTRB(230, 30, 560, 310),
        },
        StagePlace.deepSpace: <StageTouch, Rect>{
          StageTouch.lamp: Rect.fromLTRB(150, 120, 225, 350),
          // the horizon first, then the sky above it
          StageTouch.sun: Rect.fromLTRB(170, 430, 645, 560),
          StageTouch.planet: Rect.fromLTRB(226, 130, 645, 430),
        },
        StagePlace.greenhouse: <StageTouch, Rect>{
          StageTouch.lamp: Rect.fromLTRB(560, 170, 745, 430),
          StageTouch.plant: Rect.fromLTRB(127, 535, 260, 710),
          StageTouch.water: Rect.fromLTRB(615, 760, 832, 900),
        },
        // in the place's own px: it slides
        StagePlace.mountainHut: <StageTouch, Rect>{
          StageTouch.kettle: Rect.fromLTRB(715, 600, 832, 752),
          StageTouch.fire: Rect.fromLTRB(725, 752, 832, 890),
          StageTouch.gust: Rect.fromLTRB(262, 228, 570, 545),
        },
      };

  /// What the avatar stands in front of: a touch on both is for the avatar.
  static const Set<StageTouch> behindAvatar = <StageTouch>{
    StageTouch.wave,
    StageTouch.storm,
  };

  /// What a scene event sets off, as a touch would.
  static const Map<SceneEvent, StageTouch> eventTouches =
      <SceneEvent, StageTouch>{
        SceneEvent.flare: StageTouch.fire,
        SceneEvent.owlHoot: StageTouch.owl,
        SceneEvent.lightning: StageTouch.storm,
        SceneEvent.clockChime: StageTouch.clock,
        SceneEvent.espresso: StageTouch.espresso,
        SceneEvent.bigWave: StageTouch.wave,
        SceneEvent.seagulls: StageTouch.seagull,
        SceneEvent.gust: StageTouch.branch,
        SceneEvent.lanternFlicker: StageTouch.lamp,
        SceneEvent.meteor: StageTouch.planet,
        SceneEvent.alienShip: StageTouch.shuttle,
        SceneEvent.warp: StageTouch.warp,
      };

  /// The train's curtains, in artboard px: tied on each side of the window, or
  /// drawn across it.
  static const Rect leftCurtainZone = Rect.fromLTRB(100, 120, 225, 755);
  static const Rect rightCurtainZone = Rect.fromLTRB(590, 120, 715, 755);
  static const Rect closedCurtainZone = Rect.fromLTRB(100, 120, 715, 755);

  /// The avatar's tap zones, in artboard px.
  static const Rect headZone = Rect.fromLTRB(323, 535, 521, 802);
  static const Rect bodyZone = Rect.fromLTRB(200, 802, 640, 1248);

  /// The file paints the place this much larger, about the centre.
  static const double _backScale = 1.05;

  /// How far a narrow stage slides a place to show what is at its right: a
  /// part of what the screen cuts there, and at most so many artboard px. The
  /// other places do not move.
  static const Map<StagePlace, (double part, double most)> _slides =
      <StagePlace, (double, double)>{
        StagePlace.campfire: (.62, 80),
        // its hearth
        StagePlace.mountainHut: (1.08, 150),
      };

  /// The sideways move of [place] (artboard px) for a stage [size] big.
  static double cadreFor(Size size, [StagePlace place = StagePlace.campfire]) {
    final (double, double)? slide = _slides[place];
    if (size.isEmpty || slide == null) {
      return 0;
    }
    final double visible = size.width / _coverScale(size);
    final double cut = math.max(0, (artboard.width - visible) / 2);
    return -math.min(slide.$2, cut * slide.$1);
  }

  static double _coverScale(Size size) =>
      math.max(size.width / artboard.width, size.height / artboard.height);

  /// [local] (in a stage [size] big) in artboard px.
  static Offset toArtboard(Offset local, Size size) =>
      (local - size.center(Offset.zero)) / _coverScale(size) +
      artboard.center(Offset.zero);

  /// [local] in the place's own artboard px, for [cadre].
  static Offset toPlace(Offset local, Size size, double cadre) {
    final Offset centre = artboard.center(Offset.zero);
    final Offset p = toArtboard(local, size) - Offset(cadre, 0);
    return centre + (p - centre) / _backScale;
  }

  final AvatarState avatarState;
  final TalkingPhase phase;
  final FacePerformer? facePerformer;

  /// Tests inject their own.
  final HeadMotionSolver? headSolver;

  /// A face written instead of the performer's (the UI lab).
  final FaceFrame? faceOverride;

  /// Hears the lips' position (artboard px).
  final MouthAnchorSource? mouthAnchor;

  /// Low steps the life at 30 fps.
  final ValueListenable<QualityTier>? tier;

  /// The scene's place is fully on screen (also after a failed load).
  final ValueChanged<AvatarScene>? onSceneShown;

  /// The name of the [StageTouch].
  final ValueChanged<String>? onPropTapped;

  /// `head` or `body`.
  final ValueChanged<String>? onAvatarTapped;
  final VoidCallback? onGestureDone;
  final ValueChanged<String>? onPresenceDone;

  /// The [StageSound.kind].
  final ValueChanged<String>? onSound;

  /// The train goes into its tunnel (true) or is out of it.
  final ValueChanged<bool>? onTunnel;

  /// Tests: a seeded life.
  final StageLife? life;

  /// Tests: [Factory.flutter] (the Rive renderer needs a real GPU).
  final Factory? riveFactory;

  @override
  State<RiveStageView> createState() => RiveStageViewState();
}

class RiveStageViewState extends State<RiveStageView>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const String _tag = 'RiveStageView';

  /// Smallest change worth writing.
  static const double _writeEpsilon = 0.0005;
  static const double _maxDt = 0.1;
  static const double _lowStep = 1 / 30;

  /// The solver's full range turns the drawn head this far at most.
  static const double _headRange = 0.8;
  static const double _browRange = 0.9;
  static const double _rubStride = 28;
  static const Set<String> _rubs = <String>{'fire', 'window'};

  late final HeadMotionSolver _solver = widget.headSolver ?? HeadMotionSolver();
  late final StageLife _life = widget.life ?? StageLife();
  late final Ticker _ticker;

  final StagePictures _pictures = StagePictures();
  StagePlace? _asked;
  bool _askedAlone = false;

  File? _file;
  _StageController? _controller;
  ViewModelInstance? _vm;
  MouthAnchorReader? _mouth;
  String? _error;

  final Map<String, _Number?> _numbers = <String, _Number?>{};
  final Map<String, _Colour?> _colours = <String, _Colour?>{};
  final Map<String, ViewModelInstanceTrigger?> _triggers =
      <String, ViewModelInstanceTrigger?>{};
  ViewModelInstanceBoolean? _wave;
  bool _waveWritten = false;

  Duration _lastElapsed = Duration.zero;
  double _pending = 0;
  Size _size = Size.zero;
  double _cadre = 0;

  /// How much of the two places that slide shows.
  double _campfire = 1;
  double _hut = 0;
  int _gestureSeq = 0;
  int _sceneSeq = 0;
  AvatarScene? _shown;
  bool _tunnel = false;

  Offset? _down;

  /// What the finger rubs (the fire, the café's window) and where it was last.
  String? _rubbed;
  Offset _rubbedAt = Offset.zero;

  /// The number [name] as the file holds it now (tests).
  @visibleForTesting
  double? numberValue(String name) => _vm?.number(name)?.value;

  @visibleForTesting
  bool? get waveValue => _wave?.value;

  @visibleForTesting
  bool get loaded => _vm != null;

  /// Whether the file has every name the life has asked for so far (tests).
  @visibleForTesting
  List<String> get missing => <String>[
    for (final MapEntry<String, _Number?> e in _numbers.entries)
      if (e.value == null) e.key,
    for (final MapEntry<String, _Colour?> e in _colours.entries)
      if (e.value == null) e.key,
    for (final MapEntry<String, ViewModelInstanceTrigger?> e
        in _triggers.entries)
      if (e.value == null) e.key,
    if (_vm != null && _wave == null) GhibliStageContract.wave,
  ];

  StagePlace get _place => switch (widget.avatarState.scene.onStage) {
    AvatarScene.mountainHut => StagePlace.mountainHut,
    AvatarScene.livingRoom => StagePlace.livingRoom,
    AvatarScene.trainCompartment => StagePlace.trainCompartment,
    AvatarScene.library => StagePlace.library,
    AvatarScene.cafe => StagePlace.cafe,
    AvatarScene.beach => StagePlace.beach,
    AvatarScene.forestCabin => StagePlace.forestCabin,
    AvatarScene.deepSpace => StagePlace.deepSpace,
    AvatarScene.greenhouse => StagePlace.greenhouse,
    AvatarScene.campfire => StagePlace.campfire,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
    _aim();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool still = MediaQuery.disableAnimationsOf(context);
    _solver.reduceMotion = still;
    _life.reduceMotion = still;
    widget.facePerformer?.reduceMotion = still;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool resumed = state == AppLifecycleState.resumed;
    _ticker.muted = !resumed;
    _controller?.active = resumed;
  }

  @override
  void didUpdateWidget(RiveStageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final AvatarState state = widget.avatarState;
    final AvatarState old = oldWidget.avatarState;
    if (widget.mouthAnchor != oldWidget.mouthAnchor) {
      oldWidget.mouthAnchor?.clear();
      _reportMouth();
    }
    if (state.headTarget != old.headTarget) {
      _aim();
    }
    if (state.presence != old.presence && widget.onPresenceDone != null) {
      // No walk-off in a drawn place: the avatar stays, the cue is answered.
      final String presence = state.presence.name;
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) {
          widget.onPresenceDone?.call(presence);
        }
      });
    }
    if (_vm == null) {
      if (_error != null && state.scene != old.scene) {
        _announce(state.scene);
      }
      return;
    }
    if (state.avatar.costume != old.avatar.costume) {
      _life.dress(state.avatar.costume);
    }
    if (state.gestureEvent.seq != _gestureSeq) {
      _gestureSeq = state.gestureEvent.seq;
      _life.play(state.gestureEvent.gesture);
    }
    if (state.sceneEvent.seq != _sceneSeq) {
      _sceneSeq = state.sceneEvent.seq;
      switch (state.sceneEvent.sceneEvent) {
        case SceneEvent.lightsOn:
          _life.setLamp(on: true);
        case SceneEvent.lightsOff:
          _life.setLamp(on: false);
        case SceneEvent.gust when _place == StagePlace.mountainHut:
          _life.touch(StageTouch.gust);
        case final SceneEvent event:
          final StageTouch? touch = RiveStageView.eventTouches[event];
          if (touch != null) {
            _life.touch(touch);
          }
      }
    }
  }

  void _aim() => _solver.setTarget(
    widget.avatarState.headTarget.yaw,
    widget.avatarState.headTarget.pitch,
    reading: widget.avatarState.headTarget.reading,
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _controller?.onAdvanced = null;
    widget.mouthAnchor?.clear();
    _mouth?.dispose();
    _vm?.dispose();
    _controller?.dispose();
    _pictures.dispose();
    _file?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    File? file;
    try {
      file = await File.asset(
        GhibliStageContract.assetPath,
        riveFactory: widget.riveFactory ?? Factory.rive,
        assetLoader: _pictures.keep,
      );
      if (file == null) {
        _fail('could not be decoded');
        return;
      }
      final StagePlace first = _place;
      if (mounted) {
        await _pictures.want(<StagePlace>{first});
      }
      if (!mounted) {
        _pictures.dispose();
        file.dispose();
        return;
      }
      final _StageController controller = _StageController(
        file,
        artboardSelector: ArtboardSelector.byName(GhibliStageContract.artboard),
        stateMachineSelector: StateMachineSelector.byName(
          GhibliStageContract.stateMachine,
        ),
      );
      _file = file;
      _controller = controller;
      final ViewModelInstance vm = controller.dataBind(DataBind.auto());
      _wave = vm.boolean(GhibliStageContract.wave);
      // The web has no anchor: the classic caption.
      _mouth = kIsWeb
          ? null
          : MouthAnchorReader(
              controller.artboard,
              name: GhibliStageContract.mouthNode,
              local: RiveStageView.mouthOffset,
            );
      // What the state holds at load is not played.
      _gestureSeq = widget.avatarState.gestureEvent.seq;
      _sceneSeq = widget.avatarState.sceneEvent.seq;
      setState(() => _vm = vm);
      _life.jumpTo(first);
      _life.dress(widget.avatarState.avatar.costume, now: true);
      _step(0);
      // From the first advance on: before it the world transforms are not
      // computed yet.
      controller.onAdvanced = _onAdvanced;
      _ticker.start();
    } on Object catch (e) {
      // A renamed artboard is an Error, not an Exception.
      if (_file == null) {
        file?.dispose();
      }
      AppLogger.error('Failed to load stage.riv', tag: _tag, error: e);
      _fail(e.toString());
    }
  }

  void _fail(String error) {
    if (!mounted) {
      return;
    }
    setState(() => _error = error);
    _announce(widget.avatarState.scene);
  }

  void _announce(AvatarScene scene) {
    _shown = scene;
    widget.onSceneShown?.call(scene);
  }

  void _onAdvanced() {
    final MouthAnchorSource? anchor = widget.mouthAnchor;
    if (anchor != null && anchor.takeReading()) {
      _reportMouth();
    }
  }

  void _reportMouth() => widget.mouthAnchor?.report(_mouth?.read());

  void _onTick(Duration elapsed) {
    final double dt = ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(
      0.0,
      _maxDt,
    );
    _lastElapsed = elapsed;
    _step(dt);
  }

  void _step(double dt) {
    final Duration span = Duration(microseconds: (dt * 1e6).round());
    final FacePerformer? performer = widget.facePerformer;
    final FaceFrame? live = performer?.step(span);
    final FaceFrame face = widget.faceOverride ?? live ?? FaceFrame.rest;
    _solver.followFace(face);
    final HeadPose pose = _solver.step(span);

    _pending += dt;
    final bool low = widget.tier?.value == QualityTier.low;
    // a little under a step, so two 60 Hz ticks make one
    if (low && dt > 0 && _pending < _lowStep - 0.002) {
      return;
    }
    final double lifeStep = _pending;
    _pending = 0;

    final bool speaking = widget.phase == TalkingPhase.speaking;
    final StageLifeFrame frame = _life.step(
      lifeStep,
      place: _nextPlace(),
      acting: StageActing(
        mood: widget.avatarState.mood,
        speaking: speaking,
        held: _headHeld,
        yaw: _turn(pose.yaw),
        pitch: _turn(pose.pitch + face.nodPitch),
        roll: face.roll.clamp(-1.0, 1.0),
        gazeX: pose.eyeLeadYaw.clamp(-1.0, 1.0),
        gazeY: pose.eyeLeadPitch.clamp(-1.0, 1.0),
        brow: _browBeat().clamp(-1.0, 1.0) * _browRange,
        viseme: (performer?.currentViseme ?? Viseme.sil).index,
        blinkSerial: face.blinkSerial,
      ),
    );
    _write(frame);
    _report(frame);
  }

  /// A place with its own looks keeps the head from the idle ladder.
  bool get _headHeld {
    final HeadTarget target = widget.avatarState.headTarget;
    if (target.idle && placeLooks.containsKey(_place)) return false;
    return target != HeadTarget.zero;
  }

  /// The brows without the mood's own, which [StageLife] draws.
  double _browBeat() {
    final FaceFrame? set = widget.faceOverride;
    if (set == null) {
      return widget.facePerformer?.browBeat ?? 0;
    }
    return _brows(set.au) - _brows(actionUnitsForMood(widget.avatarState.mood));
  }

  static double _brows(ActionUnits au) =>
      (au.browInnerUp + au.browOuterUp) / 2 - au.browLower;

  /// The place to go to: the wanted one, or while its pictures load, the one
  /// already there. Once arrived, the pictures of the others are freed.
  StagePlace _nextPlace() {
    final StagePlace wanted = _place;
    final bool alone = _life.settledPlace == wanted;
    if (wanted != _asked || alone != _askedAlone) {
      _asked = wanted;
      _askedAlone = alone;
      _pictures.want(<StagePlace>{wanted, if (!alone) ..._life.onScreen});
    }
    return _pictures.ready(wanted) ? wanted : _life.place;
  }

  static double _turn(double value) =>
      (value * _headRange).clamp(-_headRange, _headRange);

  void _write(StageLifeFrame frame) {
    final ViewModelInstance? vm = _vm;
    if (vm == null) {
      return;
    }
    // Where the campfire is hidden, so are its flame, its sparks and its owl.
    final bool campfire = frame.numbers['bgFeu'] != 0;
    frame.numbers.forEach((String name, double value) {
      if (campfire || !_ofCampfire(name)) {
        _setNumber(vm, name, value);
      }
    });
    // Each place covers the ones before it.
    _campfire = 1;
    _hut = 0;
    for (final String name in _life.coveringNumbers) {
      final double k = frame.numbers[name] ?? 0;
      _campfire *= 1 - k;
      _hut = name == 'bgRefuge' ? k : _hut * (1 - k);
    }
    _writeCadre(vm);
    frame.colors.forEach((String name, int argb) {
      final _Colour? colour = _colours.putIfAbsent(name, () {
        final ViewModelInstanceColor? property = vm.color(name);
        return property == null ? _missing(name) : _Colour(property);
      });
      if (colour != null && colour.last != argb) {
        colour.property.value = Color(argb);
        colour.last = argb;
      }
    });
    for (final String name in frame.triggers) {
      _triggers
          .putIfAbsent(name, () => vm.trigger(name) ?? _missing(name))
          ?.trigger();
    }
    if (frame.wave != _waveWritten) {
      _waveWritten = frame.wave;
      _wave?.value = frame.wave;
    }
  }

  void _writeCadre(ViewModelInstance vm) {
    _cadre =
        RiveStageView.cadreFor(_size) * _campfire +
        RiveStageView.cadreFor(_size, StagePlace.mountainHut) * _hut;
    _setNumber(vm, GhibliStageContract.cadre, _cadre);
  }

  void _setNumber(ViewModelInstance vm, String name, double value) {
    final _Number? number = _numbers.putIfAbsent(name, () {
      final ViewModelInstanceNumber? property = vm.number(name);
      return property == null ? _missing(name) : _Number(property);
    });
    if (number == null) {
      return;
    }
    final double? last = number.last;
    // 0 is written as it is: it stops what moves in a hidden place.
    if (last == null ||
        (value - last).abs() > _writeEpsilon ||
        (value == 0 && last != 0)) {
      number.property.value = value;
      number.last = value;
    }
  }

  /// Numbers only the campfire's drawing reads (not feuX and feuY, which move
  /// the avatar's shadow everywhere).
  static bool _ofCampfire(String name) =>
      name.startsWith('feu_') || name.startsWith('hibou_');

  /// Logged once: the handle stays null.
  Null _missing(String name) {
    AppLogger.warning('stage.riv has no $name', tag: _tag);
  }

  /// What the frame tells the app: sounds, the gesture's end, the place shown.
  void _report(StageLifeFrame frame) {
    for (final StageSound sound in frame.sounds) {
      widget.onSound?.call(sound.kind);
    }
    if (_life.inTunnel != _tunnel) {
      _tunnel = _life.inTunnel;
      widget.onTunnel?.call(_tunnel);
    }
    if (_life.gestureDone) {
      widget.onGestureDone?.call();
    }
    if (_life.settledPlace != _place) {
      _shown = null;
    } else if (_shown != widget.avatarState.scene) {
      _announce(widget.avatarState.scene);
    }
  }

  bool get _touchable =>
      _vm != null &&
      _life.settledPlace == _place &&
      widget.avatarState.journey == null;

  /// What the place on screen has under [local].
  String? _propAt(Offset local) {
    if (!_touchable) {
      return null;
    }
    switch (_place) {
      case StagePlace.campfire:
        final Offset p = RiveStageView.toPlace(local, _size, _cadre);
        if (RiveStageView.owlZone.contains(p)) {
          return 'owl';
        }
        return RiveStageView.fireZone.contains(p) ? 'fire' : null;
      case StagePlace.trainCompartment:
        final Offset p = RiveStageView.toArtboard(local, _size);
        if (!_life.curtainOpen) {
          // Drawn, they hang behind the avatar.
          return RiveStageView.closedCurtainZone.contains(p) &&
                  _zoneAt(local) == null
              ? 'curtain'
              : null;
        }
        return RiveStageView.leftCurtainZone.contains(p) ||
                RiveStageView.rightCurtainZone.contains(p)
            ? 'curtain'
            : null;
      case final StagePlace place:
        final Offset p = place == StagePlace.mountainHut
            ? RiveStageView.toPlace(local, _size, _cadre)
            : RiveStageView.toArtboard(local, _size);
        final StageTouch? touch = RiveStageView.zones[place]?.entries
            .where((MapEntry<StageTouch, Rect> zone) => zone.value.contains(p))
            .firstOrNull
            ?.key;
        return RiveStageView.behindAvatar.contains(touch) &&
                _zoneAt(local) != null
            ? null
            : touch?.name;
    }
  }

  String? _zoneAt(Offset local) {
    final Offset p = RiveStageView.toArtboard(local, _size);
    if (RiveStageView.headZone.contains(p)) {
      return 'head';
    }
    return RiveStageView.bodyZone.contains(p) ? 'body' : null;
  }

  bool _claims(Offset local, Size size) =>
      _propAt(local) != null || _zoneAt(local) != null;

  /// Sends the train into its tunnel now (debug builds and tests: in the app it
  /// comes by itself).
  @visibleForTesting
  void startTunnel() => _life.startTunnel();

  /// Moves [prop] as a tap on it would, without reporting a tap (a screen
  /// reader's action). Ignored where the place does not have it.
  void touchProp(String prop) => _touch(prop);

  void _touch(String prop) => _life.touch(StageTouch.values.byName(prop));

  void _onTapUp(TapUpDetails details) {
    final String? zone = _zoneAt(details.localPosition);
    final String? prop = _propAt(details.localPosition);
    if (prop != null) {
      _rub(prop, details.localPosition);
      widget.onPropTapped?.call(prop);
    } else if (zone != null) {
      widget.onAvatarTapped?.call(zone);
    }
  }

  void _onPanStart(DragStartDetails details) {
    final Offset? down = _down;
    final String? prop = down == null ? null : _propAt(down);
    _rubbed = _rubs.contains(prop) ? prop : null;
    if (down == null || _rubbed == null) {
      return;
    }
    _rubbedAt = down;
    _rub(prop!, down);
    widget.onPropTapped?.call(prop);
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final String? prop = _rubbed;
    if (prop == null) {
      return;
    }
    // A fast finger leaves no gap behind.
    final Offset gone = details.localPosition - _rubbedAt;
    final int steps = gone.distance ~/ _rubStride;
    for (int i = 0; i < steps; i++) {
      _rubbedAt += Offset.fromDirection(gone.direction, _rubStride);
      _rub(prop, _rubbedAt);
    }
  }

  /// Touches [prop] under [local]; the window is wiped there.
  void _rub(String prop, Offset local) {
    if (prop != StageTouch.window.name) {
      _touch(prop);
      return;
    }
    final Offset p = RiveStageView.toPlace(local, _size, _cadre);
    _life.wipe(p.dx, p.dy);
  }

  @override
  Widget build(BuildContext context) {
    final RiveWidgetController? controller = _controller;
    if (_error != null || controller == null || _vm == null) {
      return _error != null && !kReleaseMode
          ? ColoredBox(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Center(child: Text('stage.riv: $_error')),
            )
          : const SizedBox.expand();
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _size = constraints.biggest;
        // before this frame paints, not at the next tick
        _writeCadre(_vm!);
        return GestureDetector(
          excludeFromSemantics: true,
          onTapUp: _onTapUp,
          onPanDown: (DragDownDetails d) => _down = d.localPosition,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          child: AvatarZoneHitGate(
            claims: _claims,
            child: RiveWidget(
              controller: controller,
              fit: RiveStageView.fit,
              hitTestBehavior: RiveHitTestBehavior.none,
              renderResolution: RenderResolution.layout(
                scale: StageRenderScale.of(context),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Number {
  _Number(this.property);

  final ViewModelInstanceNumber property;
  double? last;
}

class _Colour {
  _Colour(this.property);

  final ViewModelInstanceColor property;
  int? last;
}

final class _StageController extends RiveWidgetController {
  _StageController(
    super.file, {
    super.artboardSelector,
    super.stateMachineSelector,
  });

  VoidCallback? onAdvanced;

  @override
  bool advance(double elapsedSeconds) {
    final bool more = super.advance(elapsedSeconds);
    onAdvanced?.call();
    return more;
  }
}
