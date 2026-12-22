import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/route_constants.dart';
import 'presentation/screens/{{FEATURE_SNAKE}}_screen.dart';

/// Routes of the {{FEATURE_SNAKE}} feature, a standalone page with no data:
/// nothing to register, no repository or cubit. Only `app_router.dart` imports
/// this file. Add a register function here when the page gains real data.
List<RouteBase> {{FEATURE_CAMEL}}Routes(GetIt getIt) => <RouteBase>[
  GoRoute(
    path: RouteConstants.{{FEATURE_CAMEL}},
    name: '{{FEATURE_PASCAL}}',
    builder: (BuildContext context, GoRouterState state) =>
        const {{FEATURE_PASCAL}}Screen(),
  ),
];
