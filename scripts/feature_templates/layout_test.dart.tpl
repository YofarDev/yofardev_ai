// ftest:isolate
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:{{PROJECT_NAME}}/features/{{FEATURE_SNAKE}}/data/datasources/{{FEATURE_SNAKE}}_remote_datasource.dart';
import 'package:{{PROJECT_NAME}}/features/{{FEATURE_SNAKE}}/presentation/bloc/{{FEATURE_SNAKE}}_cubit.dart';
import 'package:{{PROJECT_NAME}}/features/{{FEATURE_SNAKE}}/presentation/screens/{{FEATURE_SNAKE}}_screen.dart';
import 'package:{{PROJECT_NAME}}/features/{{FEATURE_SNAKE}}/{{FEATURE_SNAKE}}_module.dart';
import '{{FLOW_TEST_DATA_IMPORT}}';

import '../../support/layout_matrix.dart';

/// Give it the longest realistic content: this is what overflows.
class _LongDataSource implements {{FEATURE_PASCAL}}RemoteDataSource {
  @override
  Future<{{DATA_SOURCE_RETURN_TYPE}}> getData() async => {{LAYOUT_TEST_DATA}};
}

/// The {{FEATURE_SNAKE}} screen on small phones, under the system bars, in a
/// long language, right to left and with text at 200 %. Run it with
/// `./scripts/flayout.sh`; options are in `test/support/layout_matrix.dart`.
void main() {
  testLayout('{{FEATURE_PASCAL}}Screen', () {
    final GetIt getIt = GetIt.asNewInstance();
    register{{FEATURE_PASCAL}}Feature(getIt, remoteDataSource: _LongDataSource());
    return BlocProvider<{{FEATURE_PASCAL}}Cubit>(
      create: (_) => getIt<{{FEATURE_PASCAL}}Cubit>()..loadData(),
      child: const {{FEATURE_PASCAL}}Screen(),
    );
  }, profiles: LayoutProfile.screens);
}
