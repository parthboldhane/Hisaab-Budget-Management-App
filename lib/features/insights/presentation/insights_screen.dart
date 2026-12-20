import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/hisaab_spacing.dart';
import '../../../core/domain/ledger_models.dart';
import '../../../core/domain/money_formatter.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/loading_state.dart';
import '../../../core/widgets/page_heading.dart';
import '../../shared/presentation/finance_providers.dart';
import '../../shared/presentation/presentation_utils.dart';

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  ReportPeriod _period = ReportPeriod.monthly;
  DateTime _anchor = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final range = _rangeFor(_anchor, _period);
    final previous = _previousRange(range);
    final query = ReportQuery(period: range, previousPeriod: previous);
    final snapshot = ref.watch(reportSnapshotProvider(query));
    return ListView(
      padding: const EdgeInsets.all(HisaabSpacing.page),
      children: <Widget>[
        const PageHeading(
          title: 'Insights',
          description: 'Reports are calculated from confirmed, successful ledger records.',
        ),
        const SizedBox(height: HisaabSpacing.md),
        SegmentedButton<ReportPeriod>(
          segments: const <ButtonSegment<ReportPeriod>>[
            ButtonSegment(value: ReportPeriod.daily, label: Text('Day')),
            ButtonSegment(value: ReportPeriod.weekly, label: Text('Week')),
            ButtonSegment(value: ReportPeriod.monthly, label: Text('Month')),
            ButtonSegment(value: ReportPeriod.yearly, label: Text('Year')),
          ],
          selected: <ReportPeriod>{_period},
          onSelectionChanged: (value) {
            if (value.isNotEmpty) setState(() => _period = value.first);
          },
        ),
        const SizedBox(height: HisaabSpacing.sm),
        Row(
          children: <Widget>[
            IconButton(
              tooltip: 'Previous period',
              onPressed: () => setState(() => _anchor = _shift(_anchor, -1)),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Center(
                child: Text(
                  _rangeLabel(range),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next period',
              onPressed: () => setState(() => _anchor = _shift(_anchor, 1)),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
            IconButton(
              tooltip: 'Choose report date',
              onPressed: _chooseDate,
              icon: const Icon(Icons.calendar_month_outlined),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        snapshot.when(
          loading: () => const LoadingState(label: 'Calculating report'),
          error: (error, stack) => ErrorState(
            message: 'Report could not be calculated. $error',
            onRetry: () => ref.invalidate(reportSnapshotProvider(query)),
          ),
          data: (data) => _reportContent(data),
        ),
      ],
    );
  }

  Widget _reportContent(ReportSnapshot snapshot) {
    final report = snapshot.report;
    if (report.incomeMinor == 0 &&
        report.expenseMinor == 0 &&
        report.dailyTrend.isEmpty) {
      return const EmptyState(
        icon: Icons.insights_outlined,
        title: 'No records for this period',
        message: 'Add confirmed income or expenses to see actual comparisons and trends. No sample values are used.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _ReportSummary(report: report, previous: snapshot.comparison),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Income and expenses',
          children: <Widget>[
            _MetricBar(
              label: 'Income',
              amount: report.incomeMinor,
              maxAmount: _max(report.incomeMinor, report.expenseMinor),
              currencyCode: report.currencyCode,
            ),
            _MetricBar(
              label: 'Expenses',
              amount: report.expenseMinor,
              maxAmount: _max(report.incomeMinor, report.expenseMinor),
              currencyCode: report.currencyCode,
            ),
            Padding(
              padding: const EdgeInsets.all(HisaabSpacing.md),
              child: Text(
                'Net saved: ${formatMoneyMinor(report.netMinor, currencyCode: report.currencyCode)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Category breakdown',
          children: <Widget>[
            if (report.categoryTotals.isEmpty)
              const Padding(
                padding: EdgeInsets.all(HisaabSpacing.md),
                child: Text('No categorized expense records in this period.'),
              )
            else
              for (final total in report.categoryTotals)
                _MetricBar(
                  label: total.categoryName,
                  amount: total.amountMinor,
                  maxAmount: report.categoryTotals.first.amountMinor,
                  currencyCode: report.currencyCode,
                ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Spending trend',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Semantics(
                label: _trendSummary(report),
                child: _TrendChart(dailyTrend: report.dailyTrend),
              ),
            ),
            if (report.dailyTrend.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      report.dailyTrend.first.localDateKey,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      report.dailyTrend.last.localDateKey,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(HisaabSpacing.md),
              child: Text(_trendSummary(report)),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Spending pattern',
          children: <Widget>[
            ListTile(
              title: const Text('Average daily spend'),
              trailing: Text(
                formatMoneyMinor(
                  report.averageDailySpendMinor,
                  currencyCode: report.currencyCode,
                ),
              ),
            ),
            ListTile(
              title: const Text('Highest-spending day'),
              subtitle: Text(
                report.highestSpendingDay?.localDateKey ?? 'No expenses',
              ),
              trailing: report.highestSpendingDay == null
                  ? null
                  : Text(
                      formatMoneyMinor(
                        report.highestSpendingDay!.amountMinor,
                        currencyCode: report.currencyCode,
                      ),
                    ),
            ),
            ListTile(
              title: const Text('Fixed expenses'),
              trailing: Text(
                formatMoneyMinor(
                  report.fixedExpenseMinor,
                  currencyCode: report.currencyCode,
                ),
              ),
            ),
            ListTile(
              title: const Text('Variable expenses'),
              trailing: Text(
                formatMoneyMinor(
                  report.variableExpenseMinor,
                  currencyCode: report.currencyCode,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Compared with previous period',
          children: <Widget>[
            _ComparisonRow(
              label: 'Income',
              current: report.incomeMinor,
              previous: snapshot.comparison.incomeMinor,
              currencyCode: report.currencyCode,
            ),
            _ComparisonRow(
              label: 'Expenses',
              current: report.expenseMinor,
              previous: snapshot.comparison.expenseMinor,
              currencyCode: report.currencyCode,
            ),
            Padding(
              padding: const EdgeInsets.all(HisaabSpacing.md),
              child: Text(_observation(report, snapshot.comparison)),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.xxl),
      ],
    );
  }

  PeriodRange _rangeFor(DateTime date, ReportPeriod period) {
    switch (period) {
      case ReportPeriod.daily:
        final day = DateTime(date.year, date.month, date.day);
        return PeriodRange(startDate: day, endDate: day);
      case ReportPeriod.weekly:
        final start = DateTime(
          date.year,
          date.month,
          date.day,
        ).subtract(Duration(days: date.weekday - DateTime.monday));
        return PeriodRange(
          startDate: start,
          endDate: start.add(const Duration(days: 6)),
        );
      case ReportPeriod.monthly:
        return PeriodRange(
          startDate: DateTime(date.year, date.month),
          endDate: DateTime(date.year, date.month + 1, 0),
        );
      case ReportPeriod.yearly:
        return PeriodRange(
          startDate: DateTime(date.year),
          endDate: DateTime(date.year, 12, 31),
        );
    }
  }

  PeriodRange _previousRange(PeriodRange current) {
    return previousPeriodRange(current, _period);
  }

  DateTime _shift(DateTime date, int direction) => switch (_period) {
    ReportPeriod.daily => date.add(Duration(days: direction)),
    ReportPeriod.weekly => date.add(Duration(days: 7 * direction)),
    ReportPeriod.monthly => DateTime(date.year, date.month + direction),
    ReportPeriod.yearly => DateTime(date.year + direction),
  };

  String _rangeLabel(PeriodRange range) {
    final formatter = DateFormat.yMMMd('en_IN');
    if (_period == ReportPeriod.monthly) {
      return DateFormat.yMMMM('en_IN').format(range.startDate);
    }
    if (_period == ReportPeriod.yearly) return range.startDate.year.toString();
    if (range.startDate == range.endDate) {
      return formatter.format(range.startDate);
    }
    return '${formatter.format(range.startDate)} – ${formatter.format(range.endDate)}';
  }

  Future<void> _chooseDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) setState(() => _anchor = date);
  }

  int _max(int first, int second) => first > second ? first : second;

  String _trendSummary(FinanceReport report) {
    if (report.dailyTrend.isEmpty) return 'No expense trend to summarize.';
    final highest = report.highestSpendingDay!;
    return 'Expenses occurred on ${report.dailyTrend.length} day(s). '
        'The highest day was ${highest.localDateKey} at '
        '${formatMoneyMinor(highest.amountMinor, currencyCode: report.currencyCode)}.';
  }

  String _observation(FinanceReport current, FinanceReport previous) {
    if (current.expenseMinor > previous.expenseMinor) {
      return 'Recorded expenses were higher than the previous period.';
    }
    if (current.expenseMinor < previous.expenseMinor) {
      return 'Recorded expenses were lower than the previous period.';
    }
    if (current.expenseMinor == 0) {
      return 'There are no recorded expenses in either comparison period.';
    }
    return 'Recorded expenses matched the previous period.';
  }
}

PeriodRange previousPeriodRange(PeriodRange current, ReportPeriod period) {
  final start = current.startDate;
  return switch (period) {
    ReportPeriod.daily => PeriodRange(
      startDate: start.subtract(const Duration(days: 1)),
      endDate: start.subtract(const Duration(days: 1)),
    ),
    ReportPeriod.weekly => PeriodRange(
      startDate: start.subtract(const Duration(days: 7)),
      endDate: current.endDate.subtract(const Duration(days: 7)),
    ),
    ReportPeriod.monthly => PeriodRange(
      startDate: DateTime(start.year, start.month - 1),
      endDate: DateTime(start.year, start.month, 0),
    ),
    ReportPeriod.yearly => PeriodRange(
      startDate: DateTime(start.year - 1),
      endDate: DateTime(start.year - 1, 12, 31),
    ),
  };
}

class _ReportSummary extends StatelessWidget {
  const _ReportSummary({required this.report, required this.previous});

  final FinanceReport report;
  final FinanceReport previous;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(HisaabSpacing.lg),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(HisaabSpacing.radius),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Period totals', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: HisaabSpacing.sm),
        Text(
          'Income ${formatMoneyMinor(report.incomeMinor, currencyCode: report.currencyCode)}',
        ),
        Text(
          'Expenses ${formatMoneyMinor(report.expenseMinor, currencyCode: report.currencyCode)}',
        ),
        Text(
          'Net saved ${formatMoneyMinor(report.netMinor, currencyCode: report.currencyCode)}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: HisaabSpacing.sm),
        Text(
          'Previous: income ${formatMoneyMinor(previous.incomeMinor, currencyCode: previous.currencyCode)}, '
          'expenses ${formatMoneyMinor(previous.expenseMinor, currencyCode: previous.currencyCode)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

class _MetricBar extends StatelessWidget {
  const _MetricBar({
    required this.label,
    required this.amount,
    required this.maxAmount,
    required this.currencyCode,
  });

  final String label;
  final int amount;
  final int maxAmount;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final ratio = maxAmount <= 0 ? 0.0 : (amount / maxAmount).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: HisaabSpacing.md,
        vertical: HisaabSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(label)),
              Text(formatMoneyMinor(amount, currencyCode: currencyCode)),
            ],
          ),
          const SizedBox(height: HisaabSpacing.xs),
          LinearProgressIndicator(
            value: ratio,
            semanticsLabel: '$label relative amount',
          ),
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.dailyTrend});

  final List<DailyTotal> dailyTrend;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 156,
      width: double.infinity,
      child: CustomPaint(
        painter: _TrendChartPainter(
          values: dailyTrend.map((day) => day.amountMinor).toList(),
          lineColor: colors.primary,
          pointColor: colors.secondary,
          gridColor: colors.outlineVariant,
        ),
      ),
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  const _TrendChartPainter({
    required this.values,
    required this.lineColor,
    required this.pointColor,
    required this.gridColor,
  });

  final List<int> values;
  final Color lineColor;
  final Color pointColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width <= 0 || size.height <= 0) return;
    final plot = Rect.fromLTRB(4, 6, size.width - 4, size.height - 8);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var index = 0; index < 4; index++) {
      final y = plot.top + plot.height * index / 3;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
    }

    final maxValue = values.reduce(
      (current, value) => value > current ? value : current,
    );
    final scale = maxValue <= 0 ? 1 : maxValue;
    final points = <Offset>[
      for (var index = 0; index < values.length; index++)
        Offset(
          values.length == 1
              ? plot.center.dx
              : plot.left + plot.width * index / (values.length - 1),
          plot.bottom - plot.height * values[index] / scale,
        ),
    ];
    if (points.length == 1) {
      final barHeight = (plot.height * values.single / scale).clamp(
        4.0,
        plot.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            points.single.dx - 5,
            plot.bottom - barHeight,
            10,
            barHeight,
          ),
          const Radius.circular(5),
        ),
        Paint()..color = lineColor,
      );
      return;
    }

    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      line.lineTo(point.dx, point.dy);
    }
    final area = Path()
      ..moveTo(points.first.dx, plot.bottom)
      ..lineTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      area.lineTo(point.dx, point.dy);
    }
    area
      ..lineTo(points.last.dx, plot.bottom)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            lineColor.withValues(alpha: 0.22),
            lineColor.withValues(alpha: 0.01),
          ],
        ).createShader(plot),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    final peakIndex = values.indexOf(maxValue);
    canvas.drawCircle(points[peakIndex], 4, Paint()..color = pointColor);
  }

  @override
  bool shouldRepaint(_TrendChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.pointColor != pointColor ||
      oldDelegate.gridColor != gridColor;
}

class _ComparisonRow extends StatelessWidget {
  const _ComparisonRow({
    required this.label,
    required this.current,
    required this.previous,
    required this.currencyCode,
  });

  final String label;
  final int current;
  final int previous;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final delta = current - previous;
    final direction = delta > 0
        ? 'increased'
        : delta < 0
        ? 'decreased'
        : 'unchanged';
    return ListTile(
      title: Text(label),
      subtitle: Text(
        'Previous ${formatMoneyMinor(previous, currencyCode: currencyCode)} · $direction',
      ),
      trailing: Text(formatMoneyMinor(current, currencyCode: currencyCode)),
    );
  }
}
