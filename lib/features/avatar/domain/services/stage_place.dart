import 'dart:async';

import '../../../../core/models/avatar_scene.dart';

/// The place on screen, for the services that are not widgets.
///
/// The avatar cubit reports it; [current] is null from the start of a move to
/// the moment the new place is shown.
class StagePlace {
  final StreamController<AvatarScene> _arrivals =
      StreamController<AvatarScene>.broadcast();

  AvatarScene? _current;
  AvatarScene? get current => _current;

  /// Each place, as it comes on screen.
  Stream<AvatarScene> get arrivals => _arrivals.stream;

  void show(AvatarScene? scene) {
    if (scene == _current || _arrivals.isClosed) return;
    _current = scene;
    if (scene != null) _arrivals.add(scene);
  }

  void dispose() {
    _arrivals.close();
  }
}
