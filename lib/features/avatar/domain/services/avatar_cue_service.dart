import 'dart:async';

import '../../../../core/models/app_lifecycle_event.dart';
import '../../../../core/models/avatar_config.dart';
import '../../../../core/services/app_lifecycle_service.dart';
import '../../../../core/models/avatar_cue.dart';
import '../../../../core/models/avatar_gesture.dart';
import '../../../../core/models/avatar_mood.dart';
import '../../../../core/models/avatar_scene.dart';
import '../../../../core/models/chat.dart';
import '../../../../core/models/performance/performance.dart';
import '../../../../core/services/presence/composer_activity_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../talking/talking.dart';
import '../models/avatar_animation.dart';
import '../models/performance_intent.dart';
import 'avatar_animation_service.dart';
import 'idle_ladder.dart';
import 'performance_director.dart';
import 'stage_place.dart';

/// Delivers avatar cues to the animation pipeline at the right moment.
///
/// Two sources feed the same guard:
/// - `CuesReachedEvent`s from TTS playback (cues fire the moment their
///   sentence's audio starts);
/// - the chat streaming channel used when TTS is disabled (cues fire as
///   soon as their sentence chunk finishes streaming).
///
/// Gesture cues are forwarded to the [PerformanceDirector] (source: llm),
/// which owns arbitration: one gesture at a time, a bounded queue and the
/// cooldown. The animation is triggered from the director's
/// `pendingGesture` changes.
///
/// Scene events are never throttled, but only play in a place that has them
/// ([StagePlace]). One that does not fit where the avatar is may be meant for
/// the place this reply takes him to, and the move often comes later than
/// the sentence: it waits for the arrival, at most [arrivalWait], and a stop
/// drops it.
///
/// Presence: the composer's typing reports go to the director, and the
/// optional [IdleLadder] is bridged both ways: the director's `activity`
/// (typing, speech, tools, taps) resets the ladder, and the ladder's stages
/// become the director's idle stage. The ladder stays owned by the
/// composition root, which starts it.
///
/// Body language: the current chat's persona ([personas],
/// announced by the chat like the mood) becomes the director's
/// [BodyLanguageProfile] (applied at the next sentence) and the ladder's
/// threshold scale. Every caption counts as a sentence for the profile's
/// deterministic gesture swaps, an LLM-cued one included.
class AvatarCueService {
  AvatarCueService({
    required TtsPlaybackService playbackService,
    required AvatarAnimationService animationService,
    required Stream<List<AvatarCue>> streamingCues,
    required PerformanceDirector director,
    Stream<AvatarMood> moods = const Stream<AvatarMood>.empty(),
    Stream<ChatPersona> personas = const Stream<ChatPersona>.empty(),
    Stream<String?> toolActivity = const Stream<String?>.empty(),
    Stream<ComposerActivity> composer = const Stream<ComposerActivity>.empty(),
    IdleLadder? idleLadder,
    StagePlace? place,
    Stream<void> interruptions = const Stream<void>.empty(),
    DateTime Function() now = DateTime.now,
    AppLifecycleService? lifecycle,
  }) : _lifecycle = lifecycle,
       _animationService = animationService,
       _director = director,
       _idleLadder = idleLadder,
       _place = place,
       _now = now {
    if (lifecycle != null) {
      _subscriptions.add(
        lifecycle.chatChangedEvents.listen((String id) => _chatId = id),
      );
    }
    _subscriptions.add(playbackService.events.listen(_onPlaybackEvent));
    _subscriptions.add(streamingCues.listen(_onCues));
    _subscriptions.add(director.intents.listen(_onIntent));
    _subscriptions.add(moods.listen(director.setMood));
    _subscriptions.add(
      personas.listen((ChatPersona persona) {
        final BodyLanguageProfile profile = BodyLanguageProfile.of(persona);
        director.setProfile(profile);
        _syncLadderPace();
      }),
    );
    _subscriptions.add(toolActivity.listen(director.setActiveTool));
    _subscriptions.add(composer.listen(director.setComposer));
    if (place != null) {
      _subscriptions.add(place.arrivals.listen(_onArrival));
    }
    _subscriptions.add(interruptions.listen((_) => _waitingEvents.clear()));
    if (idleLadder != null) {
      _subscriptions.add(
        director.activity.listen((_) => idleLadder.onActivity()),
      );
      _subscriptions.add(idleLadder.stages.listen(director.setIdleStage));
    }
  }

  String? _chatId;
  final AppLifecycleService? _lifecycle;
  final AvatarAnimationService _animationService;
  final PerformanceDirector _director;
  final IdleLadder? _idleLadder;

  /// Null in tests with no stage: every scene event then plays at once.
  final StagePlace? _place;
  final DateTime Function() _now;

  /// Longest a scene event waits for the place it is meant for.
  static const Duration arrivalWait = Duration(seconds: 10);

  /// Scene events the place does not have, with the time they were due and
  /// the destination scene they were queued for (null when untargeted).
  final List<({SceneEvent event, DateTime due, AvatarScene? target})>
  _waitingEvents = <({SceneEvent event, DateTime due, AvatarScene? target})>[];

  /// Most recent scene requested by a cue, used to tag events in the same
  /// sentence batch or before that scene finishes arriving.
  AvatarScene? _pendingTargetScene;

  /// The ladder's pace follows the profile the director has applied, so a
  /// persona that changes mid-sentence changes both at the sentence's end.
  void _syncLadderPace() {
    _idleLadder?.thresholdScale = _director.profile.idle.ladderScale;
  }

  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];

  int _lastFiredSerial = 0;

  /// True when the sentence now playing carries an LLM gesture cue: the LLM
  /// outranks the auto-acting rules, so they skip that sentence.
  bool _sentenceHasGestureCue = false;

  void _onPlaybackEvent(PlaybackEvent event) {
    switch (event) {
      case CuesReachedEvent(:final List<AvatarCue> cues):
        _sentenceHasGestureCue = cues.any(
          (AvatarCue cue) => cue is AvatarCueGesture,
        );
        _onCues(cues);
      case SpeakingStartedEvent():
        _sentenceHasGestureCue = false;
        _director.setSpeaking(true);
        _syncLadderPace();
      case SpeakingStoppedEvent() || AnimationCompletedEvent():
        _director.setSpeaking(false);
        _syncLadderPace();
      case CaptionEvent(:final String text):
        // Auto-acting rules read each sentence as it starts playing, unless
        // the LLM already chose a gesture for it (it still takes an index).
        _director.onSentence(text, autoActing: !_sentenceHasGestureCue);
        _sentenceHasGestureCue = false;
      case MouthStateUpdatedEvent() ||
          SpeechTimelineEvent() ||
          SpeechPrerollEvent():
        break;
    }
  }

  void _onCues(List<AvatarCue> cues) {
    // A sentence has one start. Land its place and clothes together, before
    // any event, and save only what actually played (speech can be stopped).
    AvatarScene? scene;
    AvatarCostume? costume;
    AvatarMood? mood;
    String? chatId;
    for (final AvatarCueChange change in cues.whereType<AvatarCueChange>()) {
      chatId = change.chatId;
      if (_chatId != null && chatId != _chatId) return;
      scene = change.config.background ?? scene;
      costume = change.config.costume ?? costume;
      mood = change.config.mood ?? mood;
    }
    if (mood != null) {
      _director.setMood(mood);
      _animationService.trigger(AvatarAnimation.mood(mood));
    }
    if (chatId != null && (scene != null || costume != null)) {
      if (scene != null) {
        _pendingTargetScene = scene.onStage;
      }
      final AvatarConfig config = AvatarConfig(
        background: scene,
        costume: costume,
      );
      final AvatarConfig animated = scene == null
          ? config
          : config.copyWith(specials: AvatarSpecials.leaveAndComeBack);
      _animationService.emitUpdateConfig(chatId, animated);
      _lifecycle?.emitAvatarChangeRequested(
        AvatarChangeRequested(
          newConfig: config,
          configWithAnimation: animated,
          backgroundOnly: costume == null,
          playedForChat: chatId,
        ),
      );
    }
    for (final AvatarCue cue in cues) {
      cue.when(
        change: (_, _) {},
        gesture: (AvatarGesture gesture) {
          _director.requestGesture(gesture, source: GestureSource.llm);
        },
        sceneEvent: (SceneEvent event) => _onSceneEvent(event, target: scene),
      );
    }
  }

  void _onSceneEvent(SceneEvent event, {AvatarScene? target}) {
    final StagePlace? place = _place;
    if (place == null || _plays(place.current, event)) {
      _animationService.trigger(AvatarAnimation.sceneEvent(event));
    } else {
      final AvatarScene? destination =
          target?.onStage ??
          (_pendingTargetScene != null && _plays(_pendingTargetScene, event)
              ? _pendingTargetScene
              : null);
      _waitingEvents.add((event: event, due: _now(), target: destination));
    }
  }

  static bool _plays(AvatarScene? scene, SceneEvent event) =>
      scene != null && scene.onStage.drawnEvents.contains(event);

  void _onArrival(AvatarScene scene) {
    final DateTime now = _now();
    final AvatarScene arrived = scene.onStage;
    if (_pendingTargetScene == arrived) {
      _pendingTargetScene = null;
    }
    final List<({SceneEvent event, DateTime due, AvatarScene? target})> keep =
        <({SceneEvent event, DateTime due, AvatarScene? target})>[];
    for (final (:SceneEvent event, :DateTime due, :AvatarScene? target)
        in _waitingEvents) {
      if (now.difference(due) > arrivalWait) {
        continue;
      }
      if (target != null && target != arrived) {
        keep.add((event: event, due: due, target: target));
        continue;
      }
      if (_plays(arrived, event)) {
        _animationService.trigger(AvatarAnimation.sceneEvent(event));
      } else if (target == null) {
        // Untargeted events still get dropped if this arrival cannot play them.
        continue;
      }
    }
    _waitingEvents
      ..clear()
      ..addAll(keep);
  }

  /// Triggers the animation whenever the director starts a new gesture
  /// (the serial distinguishes a repeat of the same gesture).
  void _onIntent(PerformanceIntent intent) {
    if (intent.pendingGesture == null ||
        intent.gestureSerial <= _lastFiredSerial) {
      return;
    }
    _lastFiredSerial = intent.gestureSerial;
    _animationService.trigger(AvatarAnimation.gesture(intent.pendingGesture!));
    AppLogger.debug(
      'AvatarCueService: fired gesture ${intent.pendingGesture!.name} (serial $_lastFiredSerial)',
      tag: 'AvatarCueService',
    );
  }

  /// Cancels the subscriptions. The playback, animation and director
  /// services stay owned by the composition root.
  void dispose() {
    for (final StreamSubscription<dynamic> subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }
}
