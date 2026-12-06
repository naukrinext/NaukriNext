/// Formatting utilities for Naukri Next (INR Lakhs/Crores, YOE, Notice Period, In-Hand Tax Estimator).
class NaukriFormatters {
  const NaukriFormatters._();

  static String formatSalaryRange({
    required num minAmount,
    required num maxAmount,
    String currency = 'INR',
    bool hideSalary = false,
  }) {
    if (hideSalary || (minAmount <= 0 && maxAmount <= 0)) {
      return 'Not Disclosed';
    }
    if (currency == 'INR') {
      final minLpa = minAmount / 100000;
      final maxLpa = maxAmount / 100000;
      String fmt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
      if (minAmount <= 0) return 'Up to ₹ ${fmt(maxLpa)} Lacs P.A.';
      if (maxAmount <= minAmount) return '₹ ${fmt(minLpa)} Lacs P.A.';
      return '₹ ${fmt(minLpa)}-${fmt(maxLpa)} Lacs P.A.';
    }
    final minK = (minAmount / 1000).round();
    final maxK = (maxAmount / 1000).round();
    return '$currency ${minK}k-${maxK}k / yr';
  }

  static String formatSingleCtcInr(num amount, {String currency = 'INR'}) {
    if (currency != 'INR') {
      if (amount <= 0) return '$currency 0';
      if (amount >= 1000) return '$currency ${(amount / 1000).toStringAsFixed(0)}k';
      return '$currency ${amount.toInt()}';
    }
    if (amount <= 0) return '₹ 0';
    if (amount >= 10000000) {
      return '₹ ${(amount / 10000000).toStringAsFixed(2)} Cr';
    }
    if (amount >= 100000) {
      final lpa = amount / 100000;
      return '₹ ${lpa == lpa.roundToDouble() ? lpa.toInt() : lpa.toStringAsFixed(1)} Lacs';
    }
    return '₹ ${amount.toInt()}';
  }

  static String formatExperienceMonths(int minMonths, [int? maxMonths]) {
    if (maxMonths == null) {
      if (minMonths <= 0) return 'Fresher';
      final yrs = minMonths ~/ 12;
      final rem = minMonths % 12;
      if (yrs == 0) return '$rem mos';
      if (rem == 0) return '$yrs Yrs';
      return '$yrs Yrs $rem mos';
    }
    final minY = (minMonths / 12).floor();
    final maxY = (maxMonths / 12).ceil();
    if (minY == 0 && maxY <= 1) return '0-1 Yrs (Fresher)';
    return '$minY-$maxY Yrs';
  }

  static String formatNoticePeriod(int days, {bool serving = false}) {
    if (serving) return 'Serving Notice ($days d)';
    if (days <= 0) return 'Immediate Joiner';
    if (days <= 15) return '15 Days or less';
    if (days <= 30) return '1 Month';
    if (days <= 60) return '2 Months';
    return '3 Months';
  }

  static String formatRelativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inMinutes < 2) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return '1 day ago';
    if (diff.inDays < 30) return '${diff.inDays} days ago';
    final months = (diff.inDays / 30).floor();
    return '$months mo ago';
  }

  /// Estimates monthly net in-hand pay from annual Fixed CTC under FY26 India New vs Old tax regime.
  static Map<String, num> estimateMonthlyInHand({
    required num fixedCtc,
    required num variableCtc,
    String taxRegime = 'new',
  }) {
    final stdDeduction = taxRegime == 'new' ? 75000 : 50000;
    final pfAnnual = (fixedCtc * 0.048).clamp(21600, 96000);
    final taxable = (fixedCtc - stdDeduction - pfAnnual).clamp(0, double.infinity);

    num tax = 0;
    if (taxRegime == 'new') {
      if (taxable > 1200000) {
        if (taxable > 400000) tax += (taxable.clamp(400000, 800000) - 400000) * 0.05;
        if (taxable > 800000) tax += (taxable.clamp(800000, 1200000) - 800000) * 0.10;
        if (taxable > 1200000) tax += (taxable.clamp(1200000, 1600000) - 1200000) * 0.15;
        if (taxable > 1600000) tax += (taxable.clamp(1600000, 2000000) - 1600000) * 0.20;
        if (taxable > 2000000) tax += (taxable.clamp(2000000, 2400000) - 2000000) * 0.25;
        if (taxable > 2400000) tax += (taxable - 2400000) * 0.30;
      }
    } else {
      final oldTaxable = (taxable - 150000).clamp(0, double.infinity);
      if (oldTaxable > 500000) {
        if (oldTaxable > 250000) tax += (oldTaxable.clamp(250000, 500000) - 250000) * 0.05;
        if (oldTaxable > 500000) tax += (oldTaxable.clamp(500000, 1000000) - 500000) * 0.20;
        if (oldTaxable > 1000000) tax += (oldTaxable - 1000000) * 0.30;
      }
    }
    final cessTax = tax * 1.04;
    final monthlyGross = fixedCtc / 12;
    final monthlyInHand = ((fixedCtc - pfAnnual - cessTax) / 12).clamp(0, double.infinity);

    return {
      'monthly_gross': monthlyGross.round(),
      'monthly_in_hand': monthlyInHand.round(),
      'annual_tax': cessTax.round(),
      'annual_pf': pfAnnual.round(),
      'total_ctc': (fixedCtc + variableCtc).round(),
    };
  }
}
