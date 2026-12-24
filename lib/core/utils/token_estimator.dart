/// Lightweight client-side token & cost estimation utilities.
/// Used for file preview budgets and fallback when local providers omit `usage`.
class TokenEstimator {
  TokenEstimator._();

  /// Rough GPT/BPE heuristic (~3.8 characters per token for English/code mix).
  static int estimateTokens(String text) {
    if (text.isEmpty) return 0;
    return (text.length / 3.8).ceil();
  }

  /// Calculates estimated cost in USD from token counts and per-1M token rates.
  static double calculateCostUsd({
    required int promptTokens,
    required int completionTokens,
    required double? inputPricePer1M,
    required double? outputPricePer1M,
  }) {
    final inRate = inputPricePer1M ?? 0.0;
    final outRate = outputPricePer1M ?? 0.0;
    if (inRate <= 0 && outRate <= 0) return 0.0;
    return (promptTokens / 1000000.0) * inRate +
        (completionTokens / 1000000.0) * outRate;
  }

  static String formatCostUsd(double usd, {double? idrRate, bool showIdr = false}) {
    if (usd <= 0) return showIdr ? 'Rp0' : r'$0.00';
    if (showIdr && idrRate != null && idrRate > 0) {
      final idr = usd * idrRate;
      if (idr < 1) return '<Rp1';
      if (idr < 1000) return 'Rp${idr.toStringAsFixed(0)}';
      return 'Rp${_groupThousands(idr.round())}';
    }
    if (usd < 0.0001) return r'<$0.0001';
    if (usd < 0.01) return '\$${usd.toStringAsFixed(4)}';
    return '\$${usd.toStringAsFixed(3)}';
  }

  static String formatTokenCount(int count, {bool approximate = false}) {
    final prefix = approximate ? '~' : '';
    if (count < 1000) return '$prefix$count';
    if (count < 1000000) {
      return '$prefix${(count / 1000).toStringAsFixed(1)}k';
    }
    return '$prefix${(count / 1000000).toStringAsFixed(2)}M';
  }

  static String _groupThousands(int value) {
    final s = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final reverseIndex = s.length - i;
      buf.write(s[i]);
      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buf.write('.');
      }
    }
    return buf.toString();
  }
}
