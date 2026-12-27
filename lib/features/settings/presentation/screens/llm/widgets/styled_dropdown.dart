import 'package:material_ui/material_ui.dart';
import '../../../../../../core/models/llm_config.dart';
import '../../../../../../core/design/design.dart';
import '../../../../../../core/l10n/generated/app_localizations.dart';

/// Custom styled dropdown for LLM configuration selection
class StyledDropdown extends StatelessWidget {
  const StyledDropdown({
    super.key,
    required this.currentValue,
    required this.availableConfigs,
    required this.onChanged,
  });

  final String? currentValue;
  final List<LlmConfig> availableConfigs;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? safeValue =
        currentValue != null &&
            availableConfigs.any((LlmConfig c) => c.id == currentValue)
        ? currentValue
        : null;
    return Container(
      decoration: BoxDecoration(
        color: context.tokens.glassSurface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.tokens.glassBorder.withValues(alpha: 0.5),
          width: 1,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: safeValue,
          isExpanded: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          dropdownColor: context.colors.surface,
          borderRadius: BorderRadius.circular(16),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: context.colors.primary,
            size: 24,
          ),
          items: <DropdownMenuItem<String?>>[
            DropdownMenuItem<String?>(
              value: null,
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.autorenew_rounded,
                    size: 18,
                    color: context.colors.onSurface.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    l10n.useDefaultLlm,
                    style: TextStyle(
                      color: context.colors.onSurface.withValues(alpha: 0.7),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            ...availableConfigs.map((LlmConfig config) {
              final bool isSelected = config.id == currentValue;
              return DropdownMenuItem<String>(
                value: config.id,
                child: Container(
                  decoration: isSelected
                      ? BoxDecoration(
                          gradient: LinearGradient(
                            colors: <Color>[
                              context.colors.primary.withValues(alpha: 0.1),
                              context.colors.secondary.withValues(alpha: 0.05),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(8),
                        )
                      : null,
                  padding: isSelected
                      ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
                      : null,
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? context.colors.primary
                              : context.colors.onSurface.withValues(alpha: 0.3),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          config.label,
                          style: TextStyle(
                            color: isSelected
                                ? context.colors.primary
                                : context.colors.onSurface.withValues(
                                    alpha: 0.9,
                                  ),
                            fontSize: 14,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
          onChanged: onChanged,
          selectedItemBuilder: (BuildContext context) {
            return <DropdownMenuItem<String?>>[
              DropdownMenuItem<String?>(
                value: null,
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.autorenew_rounded,
                      size: 18,
                      color: context.colors.onSurface.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      l10n.useDefaultLlm,
                      style: TextStyle(
                        color: context.colors.onSurface.withValues(alpha: 0.7),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              ...availableConfigs.map((LlmConfig config) {
                return DropdownMenuItem<String>(
                  value: config.id,
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: context.colors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          config.label,
                          style: TextStyle(
                            color: context.colors.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ];
          },
        ),
      ),
    );
  }
}
