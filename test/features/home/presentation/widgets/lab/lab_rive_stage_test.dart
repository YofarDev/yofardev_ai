import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yofardev_ai/core/design/theme/app_theme.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/talking_phase.dart';
import 'package:yofardev_ai/features/avatar/avatar.dart';
import 'package:yofardev_ai/features/home/presentation/widgets/lab/lab_stage_preview.dart';
import 'package:yofardev_ai/features/talking/talking.dart';

import '../../../../../helpers/rive_test_assets.dart';

void main() {
  setUp(serveFakeRiveAssets);

  testWidgets('the real lab stage is the drawn stage, with the lab\'s scene, '
      'phase and face', (WidgetTester tester) async {
    const FaceFrame face = FaceFrame.rest;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const LabRiveStage(
          scene: AvatarScene.rooftop,
          talkingState: TalkingState.generating(),
          face: face,
        ),
      ),
    );
    final RiveStageView view = tester.widget<RiveStageView>(
      find.byType(RiveStageView),
    );
    expect(view.avatarState.scene, AvatarScene.rooftop);
    expect(view.phase, TalkingPhase.generating);
    expect(view.faceOverride, same(face));
    await tester.pumpWidget(const SizedBox());
  });
}
