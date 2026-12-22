// ftest:isolate
import 'package:{{PROJECT_NAME}}/features/{{FEATURE_SNAKE}}/presentation/screens/{{FEATURE_SNAKE}}_screen.dart';

import '../../support/layout_matrix.dart';

/// The {{FEATURE_SNAKE}} page on small phones, under the system bars, in a
/// long language, right to left and with text at 200 %. Run it with
/// `./scripts/flayout.sh`; options are in `test/support/layout_matrix.dart`.
void main() {
  testLayout(
    '{{FEATURE_PASCAL}}Screen',
    () => const {{FEATURE_PASCAL}}Screen(),
    profiles: LayoutProfile.screens,
  );
}
