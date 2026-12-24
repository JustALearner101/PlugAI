import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/core/utils/token_estimator.dart';
import 'package:plugai/database/database_provider.dart';
import 'package:plugai/features/usage/data/usage_analytics.dart';

class UsageScreen extends ConsumerStatefulWidget {
  const UsageScreen({super.key});

  @override
  ConsumerState<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends ConsumerState<UsageScreen> {
  UsageRange _range = UsageRange.month;

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showPlugConfirmSheet(
      context,
      title: 'Clear Usage Statistics?',
      message:
          'This resets your local token & cost dashboard. Your conversations will not be deleted.',
      confirmLabel: 'Clear Logs',
      destructive: true,
    );
    if (confirmed == true) {
      await ref.read(appDatabaseProvider).clearUsageLogs();
      if (context.mounted) {
        PlugToast.show(context, 'Usage logs cleared', tone: PlugToastTone.success);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final logs = ref.watch(usageLogsStreamProvider).value ?? const [];
    final settings = ref.watch(appSettingsProvider);
    final summary = UsageSummary.aggregate(logs, _range);

    return Scaffold(
      appBar: PlugAppBar(
        title: 'Usage & Cost',
        actions: [
          if (logs.isNotEmpty)
            PlugCircleIconButton(
              icon: Icons.delete_sweep_outlined,
              tooltip: 'Reset usage logs',
              onTap: () => _confirmReset(context),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          PlugSegmentedControl<UsageRange>(
            value: _range,
            options: const [
              PlugSegmentOption(value: UsageRange.today, label: 'Today'),
              PlugSegmentOption(value: UsageRange.week, label: '7D'),
              PlugSegmentOption(value: UsageRange.month, label: '30D'),
              PlugSegmentOption(value: UsageRange.allTime, label: 'All'),
            ],
            onChanged: (r) => setState(() => _range = r),
          ),
          const SizedBox(height: 16),

          PlugSection(
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ESTIMATED SPEND',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            letterSpacing: 0.85,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      TokenEstimator.formatCostUsd(
                        summary.totalCostUsd,
                        idrRate: settings.usdToIdrRate,
                        showIdr: settings.showIdrCurrency,
                      ),
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.8,
                          ),
                    ),
                    const SizedBox(height: 16),
                    Divider(height: 1, color: c.borderSubtle),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _StatColumn(
                            label: 'Total Tokens',
                            value: TokenEstimator.formatTokenCount(
                              summary.totalTokens,
                            ),
                          ),
                        ),
                        Expanded(
                          child: _StatColumn(
                            label: 'Input / Output',
                            value:
                                '${TokenEstimator.formatTokenCount(summary.totalPromptTokens)} / ${TokenEstimator.formatTokenCount(summary.totalCompletionTokens)}',
                          ),
                        ),
                        Expanded(
                          child: _StatColumn(
                            label: 'Requests',
                            value: '${summary.requestCount}',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          if (summary.requestCount == 0)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text(
                  'No usage recorded in this period.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            )
          else ...[
            _BreakdownSection(
              title: 'By Model',
              entries: summary.byModel,
              maxTokens: summary.byModel.first.totalTokens,
              settings: settings,
            ),
            const SizedBox(height: 20),
            _BreakdownSection(
              title: 'By Provider',
              entries: summary.byProvider,
              maxTokens: summary.byProvider.first.totalTokens,
              settings: settings,
            ),
          ],
        ],
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 3),
        Text(
          value,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontFamily: 'monospace',
              ),
        ),
      ],
    );
  }
}

class _BreakdownSection extends StatelessWidget {
  const _BreakdownSection({
    required this.title,
    required this.entries,
    required this.maxTokens,
    required this.settings,
  });

  final String title;
  final List<UsageBreakdownEntry> entries;
  final int maxTokens;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PlugSection(
      title: title,
      children: entries.map((e) {
        final ratio =
            maxTokens > 0 ? (e.totalTokens / maxTokens).clamp(0.05, 1.0) : 0.0;
        return Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (e.subtitle.isNotEmpty)
                          Text(
                            e.subtitle,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        TokenEstimator.formatCostUsd(
                          e.costUsd,
                          idrRate: settings.usdToIdrRate,
                          showIdr: settings.showIdrCurrency,
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontFamily: 'monospace'),
                      ),
                      Text(
                        '${TokenEstimator.formatTokenCount(e.totalTokens)} tok · ${e.requestCount} req',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 9),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 4,
                  backgroundColor: c.surfaceElevated,
                  valueColor: AlwaysStoppedAnimation<Color>(c.accentWarm),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
