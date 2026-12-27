import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/bloc/latest_request_wins.dart';
import '../../../../core/models/app_lifecycle_event.dart';
import '../../../../core/models/avatar_config.dart';
import '../../../../core/models/avatar_gesture.dart';
import '../../../../core/models/avatar_mood.dart';
import '../../../../core/models/avatar_scene.dart';
import '../../../../core/models/performance/avatar_prop.dart';
import '../../../../core/models/sound_effects.dart';
import '../../../../core/models/failure.dart';
import '../../../../core/models/result.dart';
import '../../domain/repositories/avatar_repository.dart';
import '../../../../core/res/app_constants.dart';
import '../../../../core/services/app_lifecycle_service.dart';
import '../../../../core/services/audio/audio_player_service.dart';
import '../../../../core/services/audio/foley_service.dart';
import '../../../../features/avatar/domain/services/avatar_animation_service.dart';
import '../../../../features/avatar/domain/services/prop_reaction_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/models/chat.dart';
import '../../domain/models/avatar_animation.dart';
import '../../domain/models/performance_intent.dart';
import '../../domain/services/head_target_mapper.dart';
import '../../domain/services/journey_planner.dart';
import '../../domain/services/performance_director.dart';
import '../../domain/services/stage_place.dart';
import 'avatar_state.dart';

class AvatarCubit extends Cubit<AvatarState>
    with LatestRequestWins<AvatarState> {
  /// Whether places are separate files joined by a journey (the old stage);
  /// off, [AvatarState.scene] is always a drawn one.
  final bool thresholdJourneys;

  AvatarCubit(
    this._avatarRepository,
    this._animationService,
    this._audioPlayerService,
    this._appLifecycleService,
    this._propReactions, {
    PerformanceDirector? director,
    bool Function()? reduceMotion,
    FoleyService? foley,
    StagePlace? place,
    this.thresholdJourneys = true,
  }) : _director = director,
       _reduceMotion = reduceMotion ?? _motionOn,
       _foley = foley,
       _place = place,
       super(
         const AvatarState(avatar: Avatar(), avatarConfig: AvatarConfig()),
       ) {
    _reportPlace(state);
    // Subscribe to animation events from the service
    _animationSubscription = _animationService.animations.listen(
      _handleAnimationEvent,
      onError: (Object error) {
        AppLogger.error(
          'Animation stream error',
          tag: 'AvatarCubit',
          error: error,
        );
      },
    );

    // Subscribe to app lifecycle events
    _lifecycleSubscription = _appLifecycleService.newChatEntryEvents.listen(
      _handleNewChatEntryEvent,
      onError: (Object error) {
        AppLogger.error(
          'Lifecycle stream error',
          tag: 'AvatarCubit',
          error: error,
        );
      },
    );

    _chatChangedSubscription = _appLifecycleService.chatChangedEvents.listen(
      _handleChatChangedEvent,
      onError: (Object error) {
        AppLogger.error(
          'Chat changed stream error',
          tag: 'AvatarCubit',
          error: error,
        );
      },
    );

    // Reply moods ride the same animation handler as the other cues.
    _moodSubscription = _appLifecycleService.moodEvents.listen(
      (AvatarMood mood) => _handleAnimationEvent(AvatarAnimation.mood(mood)),
      onError: (Object error) {
        AppLogger.error('Mood stream error', tag: 'AvatarCubit', error: error);
      },
    );

    // The director's gaze becomes the head target the Rive view chases.
    _intentSubscription = _director?.intents.listen(
      _handleIntent,
      onError: (Object error) {
        AppLogger.error(
          'Intent stream error',
          tag: 'AvatarCubit',
          error: error,
        );
      },
    );
  }

  final AvatarRepository _avatarRepository;
  final AvatarAnimationService _animationService;
  final AudioPlayerService _audioPlayerService;
  final AppLifecycleService _appLifecycleService;
  final PropReactionService _propReactions;

  /// Receives `gesture_done` so its gesture queue advances without waiting
  /// for the safety timeout. Optional for tests that do not exercise it.
  final PerformanceDirector? _director;

  /// The system's reduce-motion switch, read when a journey starts (M11
  /// ruling 18: on, a scene change is a cross-fade cut).
  final bool Function() _reduceMotion;

  /// The journey's app-timed foley (the book's riffles and cover land, see
  /// [_foleyLater]). Optional: without it a journey is silent.
  final FoleyService? _foley;

  /// Told where the avatar is, so that a reply's scene events wait for the
  /// place they are meant for.
  final StagePlace? _place;

  static bool _motionOn() => false;

  /// True when the latest gesture sent to the Rive view came from a prop or
  /// avatar tap, or a journey's jacket beat, rather than from the director.
  bool _propGesturePlaying = false;

  /// True from the moment a director gesture is sent to the Rive view until
  /// its `gesture_done` (or [_directorGestureWait] runs out).
  bool _directorGesturePlaying = false;
  Completer<void>? _directorGestureDone;

  /// How long a prop-owned gesture waits for a director gesture still
  /// playing (the director's own safety timeout is 4 s).
  static const Duration _directorGestureWait = Duration(seconds: 4);
  StreamSubscription<AvatarAnimation>? _animationSubscription;
  StreamSubscription<NewChatEntryPayload>? _lifecycleSubscription;
  StreamSubscription<String>? _chatChangedSubscription;
  StreamSubscription<AvatarMood>? _moodSubscription;
  StreamSubscription<PerformanceIntent>? _intentSubscription;

  void _handleIntent(PerformanceIntent intent) {
    if (_journeyLead) {
      // The journey's gaze lead holds the head; the prop still follows.
      if (intent.prop != state.prop ||
          intent.tabletWeather != state.tabletWeather ||
          intent.tabletTemp != state.tabletTemp) {
        _emitIfOpen(
          state.copyWith(
            prop: intent.prop,
            tabletWeather: intent.tabletWeather,
            tabletTemp: intent.tabletTemp,
          ),
        );
      }
      return;
    }
    final HeadTarget target = headTargetFor(
      intent.gaze,
      activeTool: intent.activeTool,
      prop: intent.prop,
      idle: intent.idleStage > 0,
    );
    if (target != state.headTarget ||
        intent.prop != state.prop ||
        intent.tabletWeather != state.tabletWeather ||
        intent.tabletTemp != state.tabletTemp) {
      _emitIfOpen(
        state.copyWith(
          headTarget: target,
          prop: intent.prop,
          tabletWeather: intent.tabletWeather,
          tabletTemp: intent.tabletTemp,
        ),
      );
    }
  }

  /// Handle animation events from the service.
  void _handleAnimationEvent(AvatarAnimation event) {
    AppLogger.debug(
      'AvatarCubit: received animation event: $event',
      tag: 'AvatarCubit',
    );
    event.when(
      clothes: (bool goingDown) => onClothesAnimationChanged(goingDown),
      background: (BackgroundTransition transition) =>
          onBackgroundTransitionChanged(transition),
      updateConfig: (String chatId, AvatarConfig avatarConfig) {
        AppLogger.debug(
          'AvatarCubit: updateConfig event - chatId=$chatId, config=$avatarConfig',
          tag: 'AvatarCubit',
        );
        updateAvatarConfig(chatId, avatarConfig);
      },
      gesture: (AvatarGesture gesture) {
        // The Rive view fires the trigger from a BlocListener keyed on seq,
        // so repeating the same gesture still plays.
        _propGesturePlaying = false;
        _directorGesturePlaying = true;
        _emitIfOpen(
          state.copyWith(
            gestureEvent: (gesture: gesture, seq: state.gestureEvent.seq + 1),
          ),
        );
      },
      sceneEvent: (SceneEvent sceneEvent) {
        void fire() {
          _emitIfOpen(
            state.copyWith(
              sceneEvent: (
                sceneEvent: sceneEvent,
                seq: state.sceneEvent.seq + 1,
              ),
            ),
          );
        }

        // A scene and its first event may share a sentence. Let the new
        // drawing finish loading and fading in before it receives the event.
        if (!thresholdJourneys && _pendingTransitions > 0) {
          _enqueueTransition((_) async => fire());
        } else {
          fire();
        }
      },
      mood: (AvatarMood mood) {
        _emitIfOpen(state.copyWith(mood: mood));
      },
      presence: (AvatarSpecials presence) {
        _emitIfOpen(state.copyWith(presence: presence));
      },
    );
  }

  /// Handle new chat entry events from app lifecycle service.
  void _handleNewChatEntryEvent(NewChatEntryPayload payload) {
    onNewAvatarConfig(payload.chatId, payload.newAvatarConfig);
  }

  /// Handle chat changed events from app lifecycle service.
  void _handleChatChangedEvent(String chatId) {
    loadAvatar(chatId);
  }

  @override
  void onChange(Change<AvatarState> change) {
    super.onChange(change);
    _reportPlace(change.nextState);
  }

  void _reportPlace(AvatarState now) =>
      _place?.show(now.journey == null ? now.scene : null);

  void _emitIfOpen(AvatarState newState) {
    if (isClosed) return;
    emit(newState);
  }

  void setValuesBasedOnScreenWidth({required double screenWidth}) {
    if (!screenWidth.isFinite || screenWidth <= 0) return;
    final double scaleFactor = screenWidth / AppConstants.avatarWidth;
    _emitIfOpen(
      state.copyWith(
        status: AvatarStatus.ready,
        baseOriginalWidth: AppConstants.avatarWidth,
        baseOriginalHeight: AppConstants.avatarHeight,
        scaleFactor: scaleFactor,
      ),
    );
  }

  void onScreenSizeChanged(double screenWidth) {
    if (!screenWidth.isFinite || screenWidth <= 0) return;
    if (!state.baseOriginalWidth.isFinite || state.baseOriginalWidth <= 0) {
      setValuesBasedOnScreenWidth(screenWidth: screenWidth);
      return;
    }
    final double scaleFactor = screenWidth / state.baseOriginalWidth;
    if (!scaleFactor.isFinite || scaleFactor <= 0) {
      setValuesBasedOnScreenWidth(screenWidth: screenWidth);
      return;
    }
    _emitIfOpen(state.copyWith(scaleFactor: scaleFactor));
  }

  /// The chat on stage: the last one loaded. A change asked for another chat
  /// is that chat's own business and is not played here.
  String? _chatId;

  void loadAvatar(String chatId) {
    _chatId = chatId;
    // Latest request wins: a rapid chat switch must not let the older
    // getChat result overwrite the newer chat's avatar/scene (the mixin
    // drops stale and post-close results).
    runLatest<Result<Chat>>(
      () => _avatarRepository.getChat(chatId),
      onStart: () {
        // Another chat: a walk or a journey under way (or waiting its turn)
        // belongs to the chat it started in.
        _stopTransitions();
        _emitIfOpen(state.copyWith(status: AvatarStatus.loading));
      },
      onResult: (Result<Chat> result) {
        result.when(
          err: (Failure failure) {
            // New chats legitimately miss a saved avatar, but a corrupt or
            // failing read must not stay silent either.
            AppLogger.warning(
              'Avatar load failed for chat $chatId: $failure',
              tag: 'AvatarCubit',
            );
            // This is expected for new chats - no custom avatar saved yet
            // Only set status to ready if dimensions are initialized
            if (state.baseOriginalHeight > 0) {
              _emitIfOpen(state.copyWith(status: AvatarStatus.ready));
            }
          },
          ok: (Chat chat) {
            // Only set status to ready if dimensions are initialized
            if (state.baseOriginalHeight > 0) {
              _emitIfOpen(
                state.copyWith(
                  avatar: chat.avatar,
                  status: AvatarStatus.ready,
                  scene: _staged(chat.avatar.background),
                ),
              );
            } else {
              _emitIfOpen(
                state.copyWith(
                  avatar: chat.avatar,
                  scene: _staged(chat.avatar.background),
                ),
              );
            }
          },
        );
      },
    );
  }

  void onAnimationStatusChanged(bool leaving) {
    _emitIfOpen(
      state.copyWith(
        statusAnimation: leaving
            ? AvatarStatusAnimation.leaving
            : AvatarStatusAnimation.coming,
        avatar: state.avatar.copyWith(
          specials: leaving
              ? AvatarSpecials.outOfScreen
              : AvatarSpecials.onScreen,
        ),
        presence: leaving
            ? AvatarSpecials.outOfScreen
            : AvatarSpecials.onScreen,
        previousSpecialsState: leaving
            ? AvatarSpecials.outOfScreen
            : AvatarSpecials.onScreen,
      ),
    );
  }

  void onClothesAnimationChanged(bool goingDown) {
    _emitIfOpen(
      state.copyWith(
        statusAnimation: goingDown
            ? AvatarStatusAnimation.dropping
            : AvatarStatusAnimation.rising,
        avatar: state.avatar.copyWith(
          specials: goingDown
              ? AvatarSpecials.outOfScreen
              : AvatarSpecials.onScreen,
        ),
        presence: goingDown
            ? AvatarSpecials.outOfScreen
            : AvatarSpecials.onScreen,
        previousSpecialsState: goingDown
            ? AvatarSpecials.outOfScreen
            : AvatarSpecials.onScreen,
      ),
    );
  }

  /// Upper bound for one walk leg (Rive: 80 frames at 60 fps, ~1.3 s) when
  /// the Rive file never reports `presence_done` — not loaded yet, app in
  /// the background. The change is applied anyway once it elapses.
  static const Duration presenceLegTimeout = Duration(seconds: 3);

  Completer<void>? _presenceDone;
  AvatarSpecials? _awaitedPresence;

  /// Presence transitions run one after another, so two quick config
  /// changes never interleave their walks (or lose either change).
  Future<void> _presenceChain = Future<void>.value();
  int _pendingTransitions = 0;

  /// Bumped by a chat load: the transitions asked for before it stop at their
  /// next beat, or never start.
  int _transitionEpoch = 0;

  void _enqueueTransition(
    Future<void> Function(bool Function() gone) transition,
  ) {
    final int epoch = _transitionEpoch;
    bool gone() => isClosed || epoch != _transitionEpoch;
    Future<void> run() async {
      if (!gone()) await transition(gone);
    }

    // Idle: start now, so the walk-off state is emitted synchronously.
    final Future<void> next = _pendingTransitions == 0
        ? run()
        : _presenceChain.then((_) => run());
    _pendingTransitions++;
    _presenceChain = next.whenComplete(() => _pendingTransitions--);
  }

  void onNewAvatarConfig(String chatId, AvatarConfig avatarConfig) {
    AppLogger.debug(
      'onNewAvatarConfig called with specials: ${avatarConfig.specials}',
      tag: 'AvatarCubit',
    );

    final String? shown = _chatId;
    if (shown != null && chatId != shown) {
      AppLogger.debug(
        'AvatarCubit: config of chat $chatId ignored, $shown is on stage',
        tag: 'AvatarCubit',
      );
      return;
    }

    final AvatarSpecials? specials = avatarConfig.specials;
    if (specials == AvatarSpecials.leaveAndComeBack &&
        avatarConfig.background != null) {
      // M7: a scene change is a journey (the destination is read when it
      // starts, after any journey already under way).
      _enqueueTransition(
        (bool Function() gone) => _journey(avatarConfig, gone),
      );
      return;
    }
    if (thresholdJourneys &&
        (specials == AvatarSpecials.leaveAndComeBack ||
            specials == AvatarSpecials.outOfScreen)) {
      // leaveAndComeBack: scene change. outOfScreen: clothes change. Either
      // way the avatar walks off, the change lands while it is hidden, and
      // it walks back.
      _enqueueTransition(
        (bool Function() gone) => _walkOffAndBack(
          avatarConfig,
          gone,
          clothesChange: specials == AvatarSpecials.outOfScreen,
        ),
      );
      return;
    }
    // Without journeys nobody walks off: the avatar stays on screen.
    final AvatarConfig landing = !thresholdJourneys && specials != null
        ? avatarConfig.copyWith(specials: AvatarSpecials.onScreen)
        : avatarConfig;
    if (_pendingTransitions == 0) {
      // Nothing walking: apply right away.
      _applyExternalConfig(landing);
      return;
    }
    // Land after the walk in progress so it is not undone by it.
    _enqueueTransition((_) async => _applyExternalConfig(landing));
  }

  /// Drives the Rive `presence` property: walks out (`outOfScreen`), waits
  /// for `presence_done`, applies [avatarConfig], then walks back in
  /// (`onScreen`) and waits again so the next transition starts clean. Stops
  /// where it is once [gone].
  Future<void> _walkOffAndBack(
    AvatarConfig avatarConfig,
    bool Function() gone, {
    required bool clothesChange,
  }) async {
    if (clothesChange) {
      unawaited(
        _audioPlayerService.playAsset('sound_effects/whoosh.wav', volume: 0.3),
      );
    }
    _emitIfOpen(
      state.copyWith(
        statusAnimation: clothesChange
            ? AvatarStatusAnimation.dropping
            : AvatarStatusAnimation.leaving,
        presence: AvatarSpecials.outOfScreen,
        previousSpecialsState: AvatarSpecials.outOfScreen,
      ),
    );
    await _waitForPresence(AvatarSpecials.outOfScreen);
    if (gone()) return;

    _emitIfOpen(
      state.copyWith(
        statusAnimation: clothesChange
            ? AvatarStatusAnimation.rising
            : AvatarStatusAnimation.coming,
      ),
    );
    final AvatarCostume before = state.avatar.costume;
    // Transition values are never persisted: the avatar ends on screen.
    _applyExternalConfig(
      avatarConfig.copyWith(specials: AvatarSpecials.onScreen),
    );
    final AvatarCostume worn = state.avatar.costume;
    await _waitForPresence(AvatarSpecials.onScreen);
    if (gone()) return;
    _playSignatureIfPutOn(before, worn);
  }

  /// M10 ruling 6: a costume just put on ([before] → [worn], [worn] not
  /// none) plays its signature move once, back on screen after the outfit
  /// switch. Only a walk-off clothes change gets here: a chat load, the
  /// new-chat sequence (no walk) and a journey never play it. Requested of
  /// the director like an LLM gesture (it waits for a gesture playing and
  /// the cooldown; a prop still out for a running tool drops it); without a
  /// director (tests, the lab) nothing plays. Skipped when the costume
  /// changed again meanwhile (a chat switch).
  void _playSignatureIfPutOn(AvatarCostume before, AvatarCostume worn) {
    if (worn == AvatarCostume.none ||
        worn == before ||
        state.avatar.costume != worn ||
        state.journey != null) {
      return;
    }
    AppLogger.debug(
      'AvatarCubit: ${worn.name} put on, signature move',
      tag: 'AvatarCubit',
    );
    _director?.requestGesture(AvatarGesture.signature);
  }

  // ---------------------------------------------------------------- journeys

  /// The head looks toward the threshold while it opens (M7 ruling 8).
  static const HeadTarget journeyLead = HeadTarget(0.6, 0.05);

  bool _journeyLead = false;
  int _journeySerial = 0;
  Completer<void>? _sceneShown;
  AvatarScene? _awaitedScene;

  /// Walks the avatar from the current scene to [avatarConfig]'s through the
  /// pair's threshold (M7 rulings 5–10): pull back, open, walk out, close,
  /// cut to the preloaded scene, open, walk in, close, vanish. The walks wait
  /// for `presence_done` and the cut for [onSceneShown], each at most
  /// [JourneyTiming.waitTimeout]. The same scene: no journey, the config
  /// lands as it is.
  ///
  /// The book (M8 rulings 5–6) adds two jacket beats: `grab` after `open`
  /// (the jacket hangs on the ribbon from the book's appear; the `grab`
  /// gesture reaches for it and, at its contact, the jacket moves to the
  /// hand: [AvatarState.jacket] true and [AvatarState.journeyJacket] 0 in one
  /// state) and `hang` after `enter` (the reverse). The jacket leaves with
  /// the book at the end.
  Future<void> _journey(AvatarConfig avatarConfig, bool Function() gone) async {
    final AvatarScene from = state.scene;
    final AvatarScene to = _staged(avatarConfig.background ?? from);
    final AvatarConfig landing = avatarConfig.copyWith(
      specials: AvatarSpecials.onScreen,
    );
    if (!thresholdJourneys) {
      if (to == from) {
        _applyExternalConfig(landing);
      } else {
        await _drawnJourney(landing, from, to, gone);
      }
      return;
    }
    if (to == from) {
      final bool clothes =
          avatarConfig.hat != null ||
          avatarConfig.top != null ||
          avatarConfig.glasses != null ||
          avatarConfig.costume != null ||
          avatarConfig.topTint != null ||
          avatarConfig.hatTint != null;
      if (clothes) {
        // No journey, but the clothes still change out of sight.
        await _walkOffAndBack(avatarConfig, gone, clothesChange: true);
      } else {
        _applyExternalConfig(landing);
      }
      return;
    }
    final JourneyFamily family = JourneyPlanner.familyFor(from, to);
    if (_reduceMotion()) {
      await _reducedJourney(landing, from, to, family, gone);
      return;
    }
    JourneyState journey = JourneyState(
      from: from,
      to: to,
      family: family,
      phase: JourneyPhase.pullBack,
      serial: ++_journeySerial,
    );
    _emitIfOpen(state.copyWith(journey: journey, preloadScene: to));
    await Future<void>.delayed(JourneyTiming.pullBack);
    if (gone()) return;

    journey = _beat(journey, JourneyPhase.open);
    _journeyLead = true;
    _emitIfOpen(
      state.copyWith(
        journey: journey,
        headTarget: journeyLead,
        // the jacket hangs on the ribbon from the book's appear
        journeyJacket: journey.hasJacket ? 1 : 0,
      ),
    );
    // the book's cover swings, then the pages riffle (v15 staging); the other
    // thresholds stage nothing, so they sound nothing
    if (journey.family == JourneyFamily.book) {
      unawaited(_foleyLater(const Duration(milliseconds: 850), 'paper', gone));
    }
    await Future<void>.delayed(JourneyTiming.open);
    if (gone()) return;

    if (journey.hasJacket) {
      final JourneyState? beat = await _jacketBeat(
        journey,
        JourneyPhase.grab,
        JourneyTiming.grab,
        toHand: true,
        gone: gone,
      );
      if (beat == null) {
        return;
      }
      journey = beat;
    }

    journey = _beat(journey, JourneyPhase.exit);
    _emitIfOpen(
      state.copyWith(
        journey: journey,
        statusAnimation: AvatarStatusAnimation.leaving,
        presence: AvatarSpecials.outOfScreen,
        previousSpecialsState: AvatarSpecials.outOfScreen,
      ),
    );
    await _waitForPresence(AvatarSpecials.outOfScreen);
    if (gone()) return;
    _releaseLead();

    journey = _beat(journey, JourneyPhase.close);
    _emitIfOpen(state.copyWith(journey: journey));
    // the book's cover lands on the far page
    if (journey.family == JourneyFamily.book) {
      unawaited(_foleyLater(const Duration(milliseconds: 580), 'click', gone));
    }
    await Future<void>.delayed(JourneyTiming.closeOf(family));
    if (gone()) return;

    journey = _beat(journey, JourneyPhase.cut);
    final Future<void> shown = _waitForScene(to);
    _emitIfOpen(state.copyWith(journey: journey));
    // The scene switches with the avatar still off screen.
    _applyExternalConfig(landing, presence: AvatarSpecials.outOfScreen);
    await shown;
    if (gone()) return;

    journey = _beat(journey, JourneyPhase.arriveOpen);
    _emitIfOpen(state.copyWith(journey: journey));
    // the arrival book stages its own swing and riffle
    if (journey.family == JourneyFamily.book) {
      unawaited(_foleyLater(const Duration(milliseconds: 470), 'paper', gone));
    }
    await Future<void>.delayed(JourneyTiming.arriveOpenOf(family));
    if (gone()) return;

    journey = _beat(journey, JourneyPhase.enter);
    _emitIfOpen(
      state.copyWith(
        journey: journey,
        statusAnimation: AvatarStatusAnimation.coming,
        presence: AvatarSpecials.onScreen,
        previousSpecialsState: AvatarSpecials.onScreen,
      ),
    );
    await _waitForPresence(AvatarSpecials.onScreen);
    if (gone()) return;

    if (journey.hasJacket) {
      final JourneyState? beat = await _jacketBeat(
        journey,
        JourneyPhase.hang,
        JourneyTiming.hang,
        toHand: false,
        gone: gone,
      );
      if (beat == null) {
        return;
      }
      journey = beat;
    }

    journey = _beat(journey, JourneyPhase.arriveClose);
    _emitIfOpen(state.copyWith(journey: journey));
    await Future<void>.delayed(JourneyTiming.close);
    if (gone()) return;

    journey = _beat(journey, JourneyPhase.vanish);
    _emitIfOpen(state.copyWith(journey: journey));
    await Future<void>.delayed(JourneyTiming.vanishOf(family));
    if (gone()) return;
    _emitIfOpen(
      state.copyWith(
        journey: null,
        preloadScene: null,
        jacket: false,
        journeyJacket: 0,
      ),
    );
  }

  /// The change of place between two drawings of the same file: no jacket,
  /// no door and no fade, the stage mixes them itself. The journey only holds
  /// until the new place is shown.
  Future<void> _drawnJourney(
    AvatarConfig landing,
    AvatarScene from,
    AvatarScene to,
    bool Function() gone,
  ) async {
    final JourneyState journey = JourneyState(
      from: from,
      to: to,
      family: JourneyPlanner.familyFor(from, to),
      phase: JourneyPhase.cut,
      serial: ++_journeySerial,
      reduced: true,
    );
    final Future<void> shown = _waitForScene(to);
    _emitIfOpen(state.copyWith(journey: journey));
    _applyExternalConfig(landing);
    await shown;
    if (gone()) return;
    _emitIfOpen(state.copyWith(journey: null));
  }

  /// The journey under reduce motion (M11 ruling 18): a cross-fade cut. The
  /// stage fades out ([JourneyPhase.close], [JourneyTiming.reducedFade]; the
  /// destination decodes meanwhile), the scene changes behind it with the
  /// avatar on screen and the chat saves it ([JourneyPhase.cut], which waits
  /// for the new file on screen like a full journey), then it fades back in
  /// ([JourneyPhase.vanish]). No threshold, no walk, no jacket beats.
  Future<void> _reducedJourney(
    AvatarConfig landing,
    AvatarScene from,
    AvatarScene to,
    JourneyFamily family,
    bool Function() gone,
  ) async {
    JourneyState journey = JourneyState(
      from: from,
      to: to,
      family: family,
      phase: JourneyPhase.close,
      serial: ++_journeySerial,
      reduced: true,
    );
    _emitIfOpen(state.copyWith(journey: journey, preloadScene: to));
    await Future<void>.delayed(JourneyTiming.reducedFade);
    if (gone()) return;

    journey = _beat(journey, JourneyPhase.cut);
    final Future<void> shown = _waitForScene(to);
    _emitIfOpen(state.copyWith(journey: journey));
    _applyExternalConfig(landing);
    await shown;
    if (gone()) return;

    journey = _beat(journey, JourneyPhase.vanish);
    _emitIfOpen(state.copyWith(journey: journey));
    await Future<void>.delayed(JourneyTiming.reducedFade);
    if (gone()) return;
    _emitIfOpen(state.copyWith(journey: null, preloadScene: null));
  }

  /// One jacket beat ([phase]: [JourneyPhase.grab] or [JourneyPhase.hang]),
  /// started once any director gesture still playing is done: plays the
  /// `grab` gesture, swaps the jacket at [JourneyTiming.grabContact] (to the
  /// hand when [toHand], else to the peg: both values in one state, so the
  /// two views flip in the same frame) and waits out [length]. Returns the
  /// journey in the new phase, or null when it was stopped meanwhile.
  Future<JourneyState?> _jacketBeat(
    JourneyState current,
    JourneyPhase phase,
    Duration length, {
    required bool toHand,
    required bool Function() gone,
  }) async {
    // A director gesture still playing owns the next gesture_done: let it
    // finish first, so the grab's own gesture_done (which is swallowed) is
    // not mistaken for it and the director's queue is not released early.
    await _waitForDirectorGesture();
    if (gone()) return null;
    final JourneyState journey = _beat(current, phase);
    // The journey's own gesture: its gesture_done must not release the
    // director's queue.
    _propGesturePlaying = true;
    _emitIfOpen(
      state.copyWith(
        journey: journey,
        gestureEvent: (
          gesture: AvatarGesture.grab,
          seq: state.gestureEvent.seq + 1,
        ),
      ),
    );
    await Future<void>.delayed(JourneyTiming.grabContact);
    if (gone()) return null;
    _emitIfOpen(state.copyWith(jacket: toHand, journeyJacket: toHand ? 0 : 1));
    await Future<void>.delayed(length - JourneyTiming.grabContact);
    return gone() ? null : journey;
  }

  /// Completes once the director gesture playing now (if any) is done, or
  /// after [_directorGestureWait] (the Rive `gesture_done` may never come).
  Future<void> _waitForDirectorGesture() async {
    if (!_directorGesturePlaying) {
      return;
    }
    final Completer<void> completer = Completer<void>();
    _directorGestureDone = completer;
    await completer.future.timeout(
      _directorGestureWait,
      onTimeout: () {
        AppLogger.debug(
          'journey: director gesture_done not received; continuing',
          tag: 'AvatarCubit',
        );
      },
    );
    if (identical(_directorGestureDone, completer)) {
      _directorGestureDone = null;
    }
    _directorGesturePlaying = false;
  }

  /// Stops the walks and journeys asked for so far (a chat switch): the
  /// threshold, the clip and the preload go, the head returns to the director,
  /// the avatar is on screen; the change is never applied to the chat shown
  /// next.
  void _stopTransitions() {
    _transitionEpoch++;
    if (_pendingTransitions == 0 &&
        state.presence == AvatarSpecials.onScreen &&
        state.journey == null &&
        !_journeyLead &&
        !state.jacket) {
      return;
    }
    // What they wait for will not come: free the next transition now.
    _release(_presenceDone);
    _release(_sceneShown);
    _releaseLead();
    _emitIfOpen(
      state.copyWith(
        journey: null,
        preloadScene: null,
        presence: AvatarSpecials.onScreen,
        // no jacket left in the hand (nor on a peg) with no journey
        jacket: false,
        journeyJacket: 0,
      ),
    );
  }

  void _release(Completer<void>? waiting) {
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  JourneyState _beat(JourneyState journey, JourneyPhase phase) {
    AppLogger.debug('journey: $phase', tag: 'AvatarCubit');
    return journey.next(phase);
  }

  /// One app-timed journey foley (the book's riffles and cover land, v15):
  /// [kind] plays [delay] after its beat's emit, unless the journey was
  /// stopped meanwhile ([gone] — a chat switch's epoch bump, or the cubit
  /// closing). The sound-effects setting gates [FoleyService]; a world event
  /// never haptic.
  Future<void> _foleyLater(
    Duration delay,
    String kind,
    bool Function() gone,
  ) async {
    await Future<void>.delayed(delay);
    if (!gone() && !isClosed) {
      _foley?.play(kind, haptic: false);
    }
  }

  /// Ends the gaze lead: the head goes back to the director's gaze.
  void _releaseLead() {
    _journeyLead = false;
    final PerformanceDirector? director = _director;
    if (director != null) {
      _handleIntent(director.current);
    } else {
      _emitIfOpen(state.copyWith(headTarget: HeadTarget.zero));
    }
  }

  Future<void> _waitForScene(AvatarScene scene) {
    final Completer<void> completer = Completer<void>();
    _sceneShown = completer;
    _awaitedScene = scene;
    return completer.future
        .timeout(
          JourneyTiming.waitTimeout,
          onTimeout: () {
            AppLogger.debug(
              'journey: ${scene.name} not shown in time; arriving anyway',
              tag: 'AvatarCubit',
            );
          },
        )
        .whenComplete(() {
          if (identical(_sceneShown, completer)) {
            _sceneShown = null;
            _awaitedScene = null;
          }
        });
  }

  /// Called by the stage once [scene]'s file is on screen (the journey's cut
  /// waits for it before the avatar arrives).
  void onSceneShown(AvatarScene scene) {
    if (_awaitedScene != scene) return;
    _release(_sceneShown);
  }

  Future<void> _waitForPresence(AvatarSpecials presence) {
    final Completer<void> completer = Completer<void>();
    _presenceDone = completer;
    _awaitedPresence = presence;
    return completer.future
        .timeout(
          presenceLegTimeout,
          onTimeout: () {
            AppLogger.debug(
              'presence_done(${presence.name}) not received; continuing',
              tag: 'AvatarCubit',
            );
          },
        )
        .whenComplete(() {
          if (identical(_presenceDone, completer)) {
            _presenceDone = null;
            _awaitedPresence = null;
          }
        });
  }

  /// Called by the Rive view when the avatar file emits `gesture_done`.
  ///
  /// A `gesture_done` that belongs to a prop-reaction gesture (which never
  /// went through the director) is not forwarded: it would release the
  /// director's queue while one of its own gestures is still playing.
  void onGestureDone() {
    if (_propGesturePlaying) {
      _propGesturePlaying = false;
      return;
    }
    _directorGesturePlaying = false;
    _release(_directorGestureDone);
    _director?.onGestureDone();
  }

  /// Called by the Rive view when the avatar file emits `presence_done`.
  void onPresenceDone(String presence) {
    if (_awaitedPresence?.name != presence) return;
    _release(_presenceDone);
  }

  /// External avatar config is persisted by ChatCubit (the requester); only
  /// avatar-driven mutations persist here — this path, fed by the
  /// `avatarChangeRequested` / `newChatEntry` chains, updates state and
  /// animates only, so one change never lands in storage twice.
  void _applyExternalConfig(
    AvatarConfig avatarConfig, {
    AvatarSpecials presence = AvatarSpecials.onScreen,
  }) {
    final Avatar avatar = avatarConfig.applyTo(state.avatar);
    _emitIfOpen(
      state.copyWith(
        avatar: avatar,
        scene: _staged(avatar.background),
        // The avatar is on screen once a config lands (a journey's cut keeps
        // it off screen: its walk in is the next beat); walk-off
        // transitions are driven by _walkOffAndBack and _journey.
        presence: presence,
        previousSpecialsState:
            avatarConfig.specials ?? state.previousSpecialsState,
      ),
    );
  }

  /// The place on screen for a stored [scene]: the drawn one when only
  /// those exist ([thresholdJourneys] off).
  AvatarScene _staged(AvatarScene scene) =>
      thresholdJourneys ? scene : scene.onStage;

  /// A tap on a scene prop triggers its local reaction only: no LLM call
  /// and nothing written to chat history. Ignored while a journey runs (a
  /// screen reader's prop action can arrive then; M11 review).
  void onPropTapped(AvatarScene scene, String propId) {
    if (state.journey != null) {
      AppLogger.debug(
        'AvatarCubit: prop $propId ignored during a journey',
        tag: 'AvatarCubit',
      );
      return;
    }
    _director?.onUserActivity();
    final PropReaction? reaction = _propReactions.reactionForProp(
      scene,
      propId,
    );
    if (reaction == null) {
      AppLogger.debug(
        'AvatarCubit: no reaction for prop $propId in ${scene.name}',
        tag: 'AvatarCubit',
      );
      return;
    }
    _applyReaction(reaction);
  }

  /// A drag started on a scene's handle: presence for the idle ladder, even
  /// when the drag fires no scene event (the sand, the misted window).
  void onSceneDragStarted() {
    _director?.onUserActivity();
  }

  /// A scene drag's action (M9 ruling 8: the lamp's cord, the hut's rope,
  /// the campfire's stir): played like any scene event (the scene, the
  /// NPC and the camera hear it), unless a journey runs or [event] is not
  /// one of the scene's.
  void onSceneDragEvent(SceneEvent event) {
    final List<SceneEvent> events = thresholdJourneys
        ? state.scene.allowedEvents
        : state.scene.drawnEvents;
    if (state.journey != null || !events.contains(event)) {
      AppLogger.debug(
        'AvatarCubit: drag event ${event.name} ignored in ${state.scene.name}',
        tag: 'AvatarCubit',
      );
      return;
    }
    _director?.onUserActivity();
    _animationService.trigger(AvatarAnimation.sceneEvent(event));
  }

  /// A tap on the avatar itself (zone: head or body per contract). Ignored
  /// while a journey runs, like the props: its gesture would be taken for the
  /// jacket's.
  void onAvatarTapped(String zone) {
    if (state.journey != null) {
      AppLogger.debug(
        'AvatarCubit: tap on $zone ignored during a journey',
        tag: 'AvatarCubit',
      );
      return;
    }
    _director?.onUserActivity();
    final PropReaction? reaction = _propReactions.reactionForZone(zone);
    if (reaction == null) {
      AppLogger.debug(
        'AvatarCubit: no reaction for zone $zone',
        tag: 'AvatarCubit',
      );
      return;
    }
    _applyReaction(reaction);
  }

  void _applyReaction(PropReaction reaction) {
    AvatarState next = state;
    final AvatarMood? reactionMood = reaction.mood;
    if (reactionMood != null) {
      next = next.copyWith(mood: reactionMood);
      // the mood enum only carries accents (contract v5): the face itself
      // follows the director's emotion
      _director?.setMood(reactionMood);
    }
    final AvatarGesture? reactionGesture = reaction.gesture;
    if (reactionGesture != null && state.prop != AvatarProp.none) {
      // The hands hold the prop: the mood and the sound still play.
      AppLogger.debug(
        'AvatarCubit: prop out, skipped ${reactionGesture.name}',
        tag: 'AvatarCubit',
      );
    } else if (reactionGesture != null) {
      final AvatarGesture gesture = reactionGesture;
      _propGesturePlaying = true;
      next = next.copyWith(
        gestureEvent: (gesture: gesture, seq: next.gestureEvent.seq + 1),
      );
    }
    if (next != state) {
      _emitIfOpen(next);
    }
    final SoundEffects? sound = reaction.soundEffect;
    if (sound != null) {
      unawaited(
        _audioPlayerService.playAsset(sound.asset, volume: sound.volume),
      );
    }
  }

  void toggleGlasses() {
    final AvatarGlasses glasses = state.avatar.glasses == AvatarGlasses.glasses
        ? AvatarGlasses.sunglasses
        : AvatarGlasses.glasses;
    emit(state.copyWith(avatar: state.avatar.copyWith(glasses: glasses)));
  }

  void onBackgroundTransitionChanged(BackgroundTransition transition) {
    _emitIfOpen(state.copyWith(backgroundTransition: transition));
  }

  /// External avatar config is persisted by ChatCubit (the requester); only
  /// avatar-driven mutations persist here. This entry only updates state and
  /// triggers the animations based on specials.
  void updateAvatarConfig(String chatId, AvatarConfig avatarConfig) {
    onNewAvatarConfig(chatId, avatarConfig);
  }

  @override
  Future<void> close() async {
    await _animationSubscription?.cancel();
    await _lifecycleSubscription?.cancel();
    await _chatChangedSubscription?.cancel();
    await _moodSubscription?.cancel();
    await _intentSubscription?.cancel();
    return super.close();
  }
}
