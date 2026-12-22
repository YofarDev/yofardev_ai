import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/failure_localization.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/models/failure.dart';
import '../../domain/models/{{FEATURE_SNAKE}}.dart';
import '../bloc/{{FEATURE_SNAKE}}_cubit.dart';
import '../bloc/{{FEATURE_SNAKE}}_state.dart';

/// Single-widget screen — it renders one load lifecycle and has no distinct
/// sub-responsibility, so there is no separate View widget to forward to.
class {{FEATURE_PASCAL}}Screen extends StatelessWidget {
  const {{FEATURE_PASCAL}}Screen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);

    void reload() => context.read<{{FEATURE_PASCAL}}Cubit>().loadData();

    Widget retry(Failure failure) => Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(liveRegion: true, child: Text(localizeFailure(l10n, failure))),
        FilledButton.icon(onPressed: reload, icon: const Icon(Icons.refresh), label: Text(l10n.commonRetry)),
      ],
    );

    Widget loading() => CircularProgressIndicator(semanticsLabel: l10n.commonLoading);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.{{L10N_TITLE_KEY}})),
      body: SafeArea(child: Center(child: SingleChildScrollView(
        child: BlocBuilder<{{FEATURE_PASCAL}}Cubit, {{FEATURE_PASCAL}}State>(
          builder: (BuildContext context, {{FEATURE_PASCAL}}State state) => state.when(
            initial: loading,
            loading: loading,
            failure: retry,
            loaded: ({{FEATURE_PASCAL}} data, bool refreshing, Failure? refreshFailure) => Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(l10n.{{L10N_DATA_KEY}}(data.name)),
                if (refreshing)
                  LinearProgressIndicator(semanticsLabel: l10n.commonLoading)
                else if (refreshFailure != null)
                  retry(refreshFailure)
                else
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
                    onPressed: reload,
                    icon: const Icon(Icons.refresh),
                  ),
              ],
            ),
          ),
        ),
      ))),
    );
  }
}
