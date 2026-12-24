import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';

enum UsageRange { today, week, month, allTime }

class UsageBreakdownEntry {
  const UsageBreakdownEntry({
    required this.label,
    required this.subtitle,
    required this.promptTokens,
    required this.completionTokens,
    required this.reasoningTokens,
    required this.costUsd,
    required this.requestCount,
  });

  final String label;
  final String subtitle;
  final int promptTokens;
  final int completionTokens;
  final int reasoningTokens;
  final double costUsd;
  final int requestCount;

  int get totalTokens => promptTokens + completionTokens + reasoningTokens;
}

class UsageSummary {
  const UsageSummary({
    required this.totalPromptTokens,
    required this.totalCompletionTokens,
    required this.totalReasoningTokens,
    required this.totalCostUsd,
    required this.requestCount,
    required this.byModel,
    required this.byProvider,
  });

  final int totalPromptTokens;
  final int totalCompletionTokens;
  final int totalReasoningTokens;
  final double totalCostUsd;
  final int requestCount;
  final List<UsageBreakdownEntry> byModel;
  final List<UsageBreakdownEntry> byProvider;

  int get totalTokens =>
      totalPromptTokens + totalCompletionTokens + totalReasoningTokens;

  static UsageSummary aggregate(List<db.UsageLog> logs, UsageRange range) {
    final now = DateTime.now();
    final cutoffMs = switch (range) {
      UsageRange.today =>
        DateTime(now.year, now.month, now.day).millisecondsSinceEpoch,
      UsageRange.week =>
        now.subtract(const Duration(days: 7)).millisecondsSinceEpoch,
      UsageRange.month =>
        now.subtract(const Duration(days: 30)).millisecondsSinceEpoch,
      UsageRange.allTime => 0,
    };

    var prompt = 0;
    var completion = 0;
    var reasoning = 0;
    var cost = 0.0;
    var count = 0;

    final modelAcc = <String, _MutableAcc>{};
    final providerAcc = <String, _MutableAcc>{};

    for (final log in logs) {
      if (log.timestamp < cutoffMs) continue;
      count++;
      prompt += log.promptTokens;
      completion += log.completionTokens;
      reasoning += log.reasoningTokens;
      cost += log.estimatedCostUsd;

      final modelKey = '${log.providerName}::${log.modelId}';
      modelAcc
          .putIfAbsent(
            modelKey,
            () => _MutableAcc(label: log.modelId, subtitle: log.providerName),
          )
          .add(log);

      providerAcc
          .putIfAbsent(
            log.providerId,
            () => _MutableAcc(label: log.providerName, subtitle: ''),
          )
          .add(log);
    }

    List<UsageBreakdownEntry> toSortedList(Map<String, _MutableAcc> map) {
      final list = map.values
          .map(
            (a) => UsageBreakdownEntry(
              label: a.label,
              subtitle: a.subtitle,
              promptTokens: a.prompt,
              completionTokens: a.completion,
              reasoningTokens: a.reasoning,
              costUsd: a.cost,
              requestCount: a.count,
            ),
          )
          .toList()
        ..sort((a, b) {
          final costCmp = b.costUsd.compareTo(a.costUsd);
          if (costCmp != 0) return costCmp;
          return b.totalTokens.compareTo(a.totalTokens);
        });
      return list;
    }

    return UsageSummary(
      totalPromptTokens: prompt,
      totalCompletionTokens: completion,
      totalReasoningTokens: reasoning,
      totalCostUsd: cost,
      requestCount: count,
      byModel: toSortedList(modelAcc),
      byProvider: toSortedList(providerAcc),
    );
  }
}

class _MutableAcc {
  _MutableAcc({required this.label, required this.subtitle});
  final String label;
  final String subtitle;
  int prompt = 0;
  int completion = 0;
  int reasoning = 0;
  double cost = 0;
  int count = 0;

  void add(db.UsageLog log) {
    prompt += log.promptTokens;
    completion += log.completionTokens;
    reasoning += log.reasoningTokens;
    cost += log.estimatedCostUsd;
    count++;
  }
}

final usageLogsStreamProvider = StreamProvider<List<db.UsageLog>>((ref) {
  return ref.watch(appDatabaseProvider).watchUsageLogs();
});
