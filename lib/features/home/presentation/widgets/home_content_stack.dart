import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/design/components/components.dart';
import '../../../../core/design/design.dart';
import '../../../../core/design/rive/ui_kit.dart';
import '../../../../core/models/avatar_scene.dart';
import '../../../../core/models/performance/performance.dart';
import '../../../../core/models/talking_phase.dart';
import '../../../../core/services/app_lifecycle_service.dart';
import '../../../../core/services/llm/llm_service_interface.dart';
import '../../../../core/services/audio/ambient_bed_service.dart';
import '../../../../core/services/audio/foley_service.dart';
import '../../../sound/sound.dart';
import '../../../../core/services/motion/parallax_source.dart';
import '../../../../core/services/quality/quality_tier_service.dart';
import '../../../../core/services/world/world_state_service.dart';
import '../../../../core/services/presence/composer_activity_service.dart';
import '../../../../core/services/speech/speech_input_service.dart';
import '../../../avatar/avatar.dart';
import '../../../chat/chat.dart';
import '../../../talking/talking.dart';
import './stage/stage_caption.dart';
import './stage/stage_caption_bubble.dart';
import './stage/stage_composer.dart';
import './stage/stage_scrim.dart';
import './stage/stage_semantics.dart';
import './stage/stage_setup_notice.dart';
import './stage/stage_tool_chip.dart';
import './stage/stage_voice_notice.dart';
import './stage/stage_top_bar.dart';

/// Home's "Stage": the drawn Rive file (place and character in one), and the
/// chrome drawn over it:
///
/// - top and bottom scrims, so the chrome stays legible on bright scenes;
/// - the History / More chips on top ([StageTopBar]);
/// - the [StatusGlow] behind the composer, shaped by the talking phase;
/// - at the bottom, above the keyboard or the system bar: the running-tool
///   chip, the live caption and the [StageComposer];
/// - the speech bubble beside the avatar's mouth ([StageCaptionBubble]),
///   which carries the live caption whenever it can.
///
/// [speech] and [composerActivity] go to the composer; [onStartDemo] to the
/// More menu. The drawn stage has no depth planes, weather or NPC: it does
/// not feed [parallax], [world] or [npc].
///
/// [quality] gates the stage per tier (the Rive file,
/// the bubble and the mouth anchor's cadence follow its tier), starts
/// the benchmark when the first scene shows and lets the drift watch sample
/// while the stage is on screen with the app resumed.
class HomeContentStack extends StatefulWidget {
  const HomeContentStack({
    super.key,
    required this.speech,
    this.composerActivity,
    this.parallax,
    this.world,
    this.facePerformer,
    this.camera,
    this.npc,
    this.foley,
    this.beds,
    this.lifecycle,
    this.quality,
    this.voiceEngine,
    this.llm,
    this.onStageShown,
    required this.onStartDemo,
  });

  final SpeechInputService speech;
  final ComposerActivityService? composerActivity;
  final ParallaxSource? parallax;

  /// The world the scene shows: its rain and time of day (null: dry, night).
  final WorldStateService? world;

  /// Drives the avatar's face and speech (null: static mood faces).
  final FacePerformer? facePerformer;

  /// Frames the Rive stage, chrome excluded (null: always the whole stage).
  final CameraDirector? camera;

  /// The scene NPC's behaviour (null: it rests): hears the scene, the
  /// talking phase, reduce motion and the pokes from here.
  final NpcDirector? npc;

  /// Foley and haptics: the avatar's `foley` events and every tap on a prop
  /// or the avatar (null: silent).
  final FoleyService? foley;

  /// The Phonon voice's install, for the first-run notice above the tool
  /// chip (null: no notice).
  final TtsEngineStatusService? voiceEngine;

  /// The LLM configurations: with none, a notice above the composer asks
  /// to connect one (null: no notice).
  final LlmServiceInterface? llm;

  /// The ambient beds: hear the scene from here (null: silent).
  final AmbientBedService? beds;

  /// Carries a scene pick from the More menu to the chat (null: no scene
  /// picker in the menu).
  final AppLifecycleService? lifecycle;

  /// The quality tier in force (null: ultra, nothing reported).
  final QualityTierService? quality;

  /// Called when the stage has rendered its first scene.
  final VoidCallback? onStageShown;

  final VoidCallback onStartDemo;

  /// The glow's width, relative to the composer pill (the art fills about
  /// 85% of its box).
  static const double glowWidthFactor = 1.3;

  /// The glow's largest box (wide windows), at most 1.5× the artboard.
  static const Size glowMaxSize = Size(720, 240);

  @override
  State<HomeContentStack> createState() => _HomeContentStackState();
}

class _HomeContentStackState extends State<HomeContentStack>
    with WidgetsBindingObserver {
  /// The composer's mode, for the caption (which hides while it listens or
  /// thinks) without rebuilding the rest of the stage.
  final ValueNotifier<ComposerOrbState> _composerMode =
      ValueNotifier<ComposerOrbState>(ComposerOrbState.idle);

  /// The avatar's mouth (artboard px), for the speech bubble.
  final MouthAnchorSource _mouth = MouthAnchorSource();

  /// What the camera frames, for the speech bubble.
  final StageCameraView _cameraView = StageCameraView();

  /// Whether the bubble carries the caption (the classic one then hides).
  final ValueNotifier<bool> _bubbleShown = ValueNotifier<bool>(false);

  /// The composer's laid-out height (it grows to four lines), for the
  /// bubble's safe area.
  final ValueNotifier<double> _composerHeight = ValueNotifier<double>(
    StageComposer.height,
  );

  bool _resumed =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _onScreen = true;

  /// The stage on screen, for the screen-reader actions.
  final GlobalKey<RiveStageViewState> _stage = GlobalKey<RiveStageViewState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _followTier(null);
  }

  @override
  void didUpdateWidget(HomeContentStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.quality != oldWidget.quality) {
      oldWidget.quality?.setStageActive(false);
      _followTier(oldWidget.quality);
      _syncStageActive();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Covered by another route, the stage's tickers are muted.
    _onScreen = TickerMode.valuesOf(context).enabled;
    _syncStageActive();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _syncStageActive();
  }

  /// The drift watch samples only while the stage is seen.
  void _syncStageActive() =>
      widget.quality?.setStageActive(_resumed && _onScreen);

  void _followTier(QualityTierService? old) {
    old?.tier.removeListener(_onTier);
    widget.quality?.tier.addListener(_onTier);
    _onTier();
  }

  /// The mouth anchor's reading cadence follows the tier.
  void _onTier() =>
      _mouth.tier = widget.quality?.tier.value ?? QualityTier.ultra;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.quality?.tier.removeListener(_onTier);
    widget.quality?.setStageActive(false);
    _composerMode.dispose();
    _mouth.dispose();
    _cameraView.dispose();
    _bubbleShown.dispose();
    _composerHeight.dispose();
    super.dispose();
  }

  /// A prop's screen-reader action: what a tap on it runs. The stage is not
  /// touched, so the prop's own move comes from its scene event, or straight
  /// from the stage for a prop without one.
  void _onPropAction(String propId) {
    final AvatarCubit cubit = context.read<AvatarCubit>();
    switch (propId) {
      case 'fire':
        cubit.onSceneDragEvent(SceneEvent.flare);
      case 'owl':
        cubit.onSceneDragEvent(SceneEvent.owlHoot);
      default:
        _stage.currentState?.touchProp(propId);
    }
    tapProp(cubit, propId, foley: widget.foley);
  }

  void _onComposerMode(ComposerOrbState mode) => _composerMode.value = mode;

  @override
  Widget build(BuildContext context) {
    // No MediaQuery read here: the keyboard and the safe area only move the
    // chrome (the slots below), never the Rive views.
    // Screen-reader order: the top chips, the stage, then
    // the bottom chrome (tool chip, caption, composer).
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Semantics(
          sortKey: const OrdinalSortKey(1),
          container: true,
          child: StageSemantics(
            composerMode: _composerMode,
            onProp: _onPropAction,
            child: _CameraStage(
              camera: widget.camera,
              view: _cameraView,
              child: _StageFeeds(
                beds: widget.beds,
                child: _RiveStage(
                  stageKey: _stage,
                  facePerformer: widget.facePerformer,
                  foley: widget.foley,
                  beds: widget.beds,
                  mouthAnchor: _mouth,
                  tier: widget.quality?.tier,
                  onStageShown: () {
                    widget.quality?.notifyStageShown();
                    widget.onStageShown?.call();
                  },
                ),
              ),
            ),
          ),
        ),
        const StageScrim.top(),
        _TopBarSlot(
          onStartDemo: widget.onStartDemo,
          onTouch: widget.composerActivity?.touch,
          lifecycle: widget.lifecycle,
        ),
        _BottomChrome(
          composerMode: _composerMode,
          onComposerMode: _onComposerMode,
          speech: widget.speech,
          composerActivity: widget.composerActivity,
          mouthAnchor: _mouth.anchor,
          cameraView: widget.camera == null ? null : _cameraView,
          bubbleShown: _bubbleShown,
          composerHeight: _composerHeight,
          tier: widget.quality?.tier,
          foley: widget.foley,
          voiceEngine: widget.voiceEngine,
          llm: widget.llm,
        ),
        // Low tier: the mouth is read once per sentence.
        BlocListener<CaptionCubit, CaptionState>(
          listenWhen: (CaptionState previous, CaptionState current) =>
              previous.seq != current.seq,
          listener: (BuildContext context, CaptionState state) =>
              _mouth.requestReading(),
          child: const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// What a tap on [propId] in the scene on screen runs, from the stage's
/// touch or its screen-reader action: the tap's haptic and the prop's
/// reaction ([AvatarCubit.onPropTapped]).
@visibleForTesting
void tapProp(AvatarCubit cubit, String propId, {FoleyService? foley}) {
  foley?.propTap();
  cubit.onPropTapped(cubit.state.scene, propId);
}

/// Puts [child] (the Rive stage, never the chrome) behind the [camera]'s
/// [StageCamera], and feeds the director what only the widget tree knows:
/// the user's reduce-motion setting and the talking phase. Without a
/// [camera] it is [child] itself.
class _CameraStage extends StatefulWidget {
  const _CameraStage({
    required this.camera,
    required this.view,
    required this.child,
  });

  final CameraDirector? camera;

  /// Published with what the camera frames (the speech bubble reads it).
  final StageCameraView view;
  final Widget child;

  @override
  State<_CameraStage> createState() => _CameraStageState();
}

class _CameraStageState extends State<_CameraStage> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.camera?.setReduceMotion(MediaQuery.disableAnimationsOf(context));
  }

  @override
  void didUpdateWidget(_CameraStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.camera != oldWidget.camera) {
      widget.camera?.setReduceMotion(MediaQuery.disableAnimationsOf(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final CameraDirector? camera = widget.camera;
    if (camera == null) {
      return widget.child;
    }
    return MultiBlocListener(
      listeners: <BlocListener<dynamic, dynamic>>[
        BlocListener<TalkingCubit, TalkingState>(
          listenWhen: (TalkingState previous, TalkingState current) =>
              previous.phase != current.phase,
          listener: (BuildContext context, TalkingState state) =>
              camera.setPhase(state.phase),
        ),
        // A journey holds the camera wide.
        BlocListener<AvatarCubit, AvatarState>(
          listenWhen: (AvatarState previous, AvatarState current) =>
              (previous.journey == null) != (current.journey == null),
          listener: (BuildContext context, AvatarState state) =>
              camera.setJourney(state.journey != null),
        ),
      ],
      child: StageCamera(
        shot: camera.shot,
        view: widget.view,
        child: widget.child,
      ),
    );
  }
}

/// Keeps the ambient [beds] on the scene on screen (a change of place
/// cross-fades them). Without [beds] it is [child] itself.
class _StageFeeds extends StatefulWidget {
  const _StageFeeds({required this.beds, required this.child});

  final AmbientBedService? beds;
  final Widget child;

  @override
  State<_StageFeeds> createState() => _StageFeedsState();
}

class _StageFeedsState extends State<_StageFeeds> {
  @override
  void initState() {
    super.initState();
    _syncScene();
  }

  void _syncScene() =>
      widget.beds?.setScene(context.read<AvatarCubit>().state.scene);

  @override
  void didUpdateWidget(_StageFeeds oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.beds != oldWidget.beds) {
      _syncScene();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AmbientBedService? beds = widget.beds;
    if (beds == null) {
      return widget.child;
    }
    return BlocListener<AvatarCubit, AvatarState>(
      listenWhen: (AvatarState previous, AvatarState current) =>
          previous.scene != current.scene,
      listener: (BuildContext context, AvatarState state) =>
          beds.setScene(state.scene),
      child: widget.child,
    );
  }
}

class _RiveStage extends StatelessWidget {
  const _RiveStage({
    required this.stageKey,
    this.facePerformer,
    this.foley,
    this.beds,
    this.mouthAnchor,
    this.tier,
    this.onStageShown,
  });

  final GlobalKey<RiveStageViewState> stageKey;

  /// Hears the character's mouth each frame (the speech bubble's anchor).
  final MouthAnchorSource? mouthAnchor;

  /// The quality tier in force (null: ultra).
  final ValueListenable<QualityTier>? tier;

  /// A place is on screen (the tier benchmark may start).
  final VoidCallback? onStageShown;

  final FacePerformer? facePerformer;

  /// Plays the stage's sounds; every tap is a haptic.
  final FoleyService? foley;

  /// Told when the train is in its tunnel.
  final AmbientBedService? beds;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AvatarCubit, AvatarState>(
      builder: (BuildContext context, AvatarState avatarState) {
        // Only the phase is read here (the mouth comes from the performer):
        // a mouth change must not rebuild the stage view.
        return BlocBuilder<TalkingCubit, TalkingState>(
          buildWhen: (TalkingState previous, TalkingState current) =>
              previous.phase != current.phase,
          builder: (BuildContext context, TalkingState talkingState) {
            return RiveStageView(
              key: stageKey,
              avatarState: avatarState,
              phase: talkingState.phase,
              facePerformer: facePerformer,
              mouthAnchor: mouthAnchor,
              tier: tier,
              onSceneShown: (AvatarScene scene) {
                context.read<AvatarCubit>().onSceneShown(scene);
                onStageShown?.call();
              },
              onPropTapped: (String propId) =>
                  tapProp(context.read<AvatarCubit>(), propId, foley: foley),
              onAvatarTapped: (String zone) {
                foley?.propTap();
                context.read<AvatarCubit>().onAvatarTapped(zone);
              },
              onSound: foley == null
                  ? null
                  : (String kind) => foley!.play(kind, haptic: false),
              onTunnel: beds?.setTunnel,
              onPresenceDone: (String presence) {
                context.read<AvatarCubit>().onPresenceDone(presence);
              },
              onGestureDone: () {
                context.read<AvatarCubit>().onGestureDone();
              },
            );
          },
        );
      },
    );
  }
}

/// The History / More chips, below the top safe area.
class _TopBarSlot extends StatelessWidget {
  const _TopBarSlot({required this.onStartDemo, this.onTouch, this.lifecycle});

  final VoidCallback onStartDemo;
  final VoidCallback? onTouch;
  final AppLifecycleService? lifecycle;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: MediaQuery.paddingOf(context).top + AppSpace.sm,
      left: AppSpace.lg,
      right: AppSpace.sm,
      child: Semantics(
        sortKey: const OrdinalSortKey(0),
        container: true,
        child: StageTopBar(
          onStartDemo: onStartDemo,
          onTouch: onTouch,
          lifecycle: lifecycle,
        ),
      ),
    );
  }
}

/// Everything that rides on the keyboard: the bottom scrim, the glow and
/// the column (tool chip, caption, composer), lifted by
/// `max(keyboard, bottom safe area) + md`.
class _BottomChrome extends StatelessWidget {
  const _BottomChrome({
    required this.composerMode,
    required this.onComposerMode,
    required this.speech,
    required this.mouthAnchor,
    required this.bubbleShown,
    required this.composerHeight,
    this.cameraView,
    this.composerActivity,
    this.tier,
    this.foley,
    this.voiceEngine,
    this.llm,
  });

  /// The composer's mic haptic goes through it (null: none).
  final FoleyService? foley;

  /// The Phonon voice's install (null: no first-run notice).
  final TtsEngineStatusService? voiceEngine;

  /// The LLM configurations (null: no setup notice).
  final LlmServiceInterface? llm;

  final ValueNotifier<ComposerOrbState> composerMode;
  final ValueChanged<ComposerOrbState> onComposerMode;
  final SpeechInputService speech;
  final ComposerActivityService? composerActivity;

  /// The avatar's mouth (artboard px) and the camera, for the bubble.
  final ValueListenable<Offset?> mouthAnchor;
  final StageCameraView? cameraView;

  /// Whether the bubble carries the caption.
  final ValueNotifier<bool> bubbleShown;

  /// Written with the composer's height as laid out.
  final ValueNotifier<double> composerHeight;

  /// The quality tier in force, for the bubble's placement.
  final ValueListenable<QualityTier>? tier;

  /// The height the running-tool chip may take above the composer.
  static const double toolChipReserve = AppPill.hitHeight + AppSpace.sm;

  @override
  Widget build(BuildContext context) {
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final double bottom =
        math.max(keyboard, MediaQuery.paddingOf(context).bottom) + AppSpace.md;
    // The bubble stays between the top chips and the tool chip / composer
    // (whose measured height the bubble adds), off the side insets.
    final EdgeInsets padding = MediaQuery.paddingOf(context);
    final EdgeInsets bubbleReserved = EdgeInsets.fromLTRB(
      padding.left + AppSpace.lg,
      padding.top + AppSpace.sm + AppIconButton.hitSize + AppSpace.sm,
      padding.right + AppSpace.lg,
      // the tool chip wraps to two lines under large text
      bottom +
          toolChipReserve *
              math.max(1.0, MediaQuery.textScalerOf(context).scale(1)),
    );
    final Widget chrome = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Lifted with the keyboard, so it stays behind the caption.
        Positioned.fill(bottom: keyboard, child: const StageScrim.bottom()),
        _GlowLayer(bottom: bottom),
        Positioned(
          left: AppSpace.lg,
          right: AppSpace.lg,
          bottom: bottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              StageSetupNotice(llm: llm),
              StageVoiceNotice(engine: voiceEngine),
              const StageToolChip(),
              StageCaption(
                composerMode: composerMode,
                bubbleShown: bubbleShown,
              ),
              _HeightReporter(
                height: composerHeight,
                child: _Composer(
                  speech: speech,
                  activity: composerActivity,
                  onModeChanged: onComposerMode,
                  foley: foley,
                ),
              ),
            ],
          ),
        ),
        Positioned.fill(
          child: StageCaptionBubble(
            composerMode: composerMode,
            anchor: mouthAnchor,
            shown: bubbleShown,
            camera: cameraView,
            reserved: bubbleReserved,
            composerHeight: composerHeight,
            tier: tier,
          ),
        ),
      ],
    );
    // After the top chips and the stage for a screen reader.
    return Semantics(
      sortKey: const OrdinalSortKey(2),
      container: true,
      child: chrome,
    );
  }
}

/// Writes its child's laid-out height to [height] after the frame (a
/// listener may rebuild, which a layout must not), only when it changes.
class _HeightReporter extends SingleChildRenderObjectWidget {
  const _HeightReporter({required this.height, required super.child});

  final ValueNotifier<double> height;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReporter(height);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeightReporter renderObject,
  ) {
    renderObject.height = height;
  }
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.height);

  ValueNotifier<double> height;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final double h = size.height;
    if (h == _reported) {
      return;
    }
    _reported = h;
    final ValueNotifier<double> target = height;
    SchedulerBinding.instance.addPostFrameCallback((Duration _) {
      if (attached && _reported == h) {
        target.value = h;
      }
    });
  }
}

/// The [StatusGlow], centred on the composer pill and
/// [HomeContentStack.glowWidthFactor] times as wide.
class _GlowLayer extends StatelessWidget {
  const _GlowLayer({required this.bottom});

  /// Distance from the stage's bottom edge to the composer pill's.
  final double bottom;

  /// The artboard's aspect (480×200).
  static const double _aspect = 2.4;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double pillWidth = math.max(
          0,
          constraints.maxWidth - AppSpace.lg * 2,
        );
        // Capped on wide windows: the glow is a halo, not a backdrop.
        final double width = math.min(
          pillWidth * HomeContentStack.glowWidthFactor,
          HomeContentStack.glowMaxSize.width,
        );
        final double height = math.min(
          width / _aspect,
          HomeContentStack.glowMaxSize.height,
        );
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              left: (constraints.maxWidth - width) / 2,
              width: width,
              bottom: bottom + StageComposer.height / 2 - height / 2,
              height: height,
              child: BlocSelector<TalkingCubit, TalkingState, TalkingPhase>(
                selector: (TalkingState state) => state.phase,
                builder: (BuildContext context, TalkingPhase phase) =>
                    StatusGlow(phase: phase),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The composer once the chat is loaded; until then, its height in empty
/// space, so the caption above doesn't jump.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.speech,
    required this.onModeChanged,
    this.activity,
    this.foley,
  });

  final FoleyService? foley;

  final SpeechInputService speech;
  final ComposerActivityService? activity;
  final ValueChanged<ComposerOrbState> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final bool initializing = context.select<ChatCubit, bool>(
      (ChatCubit cubit) => cubit.state.initializing,
    );
    if (initializing) {
      return const SizedBox(height: StageComposer.height);
    }
    final FoleyService? foley = this.foley;
    return StageComposer(
      speech: speech,
      activity: activity,
      onModeChanged: onModeChanged,
      onHaptic: foley == null ? null : () => foley.haptic(DragHaptic.impact),
    );
  }
}
