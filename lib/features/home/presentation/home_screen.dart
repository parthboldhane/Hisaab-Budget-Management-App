import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/design/hisaab_spacing.dart';
import '../../../core/domain/ledger_models.dart';
import '../../../core/domain/money_formatter.dart';
import '../../../core/domain/repository_contracts.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/loading_state.dart';
import '../../../core/widgets/page_heading.dart';
import '../../shared/presentation/finance_providers.dart';
import '../../shared/presentation/presentation_utils.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(homeSnapshotProvider(monthPeriodKey(_month)));
    final settings = ref.watch(localSettingsProvider);
    return ListView(
      padding: const EdgeInsets.all(HisaabSpacing.page),
      children: <Widget>[
        const PageHeading(
          title: 'Home',
          description:
              'A clear view of your money, based on your local records.',
        ),
        const SizedBox(height: HisaabSpacing.md),
        Row(
          children: <Widget>[
            IconButton(
              tooltip: 'Previous month',
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1),
              ),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Center(
                child: Text(
                  DateFormat.yMMMM('en_IN').format(_month),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month + 1),
              ),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
            IconButton(
              tooltip: 'Choose month',
              onPressed: _chooseMonth,
              icon: const Icon(Icons.calendar_month_outlined),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.sm),
        snapshot.when(
          loading: () => const LoadingState(label: 'Loading your overview'),
          error: (error, stack) => ErrorState(
            message: 'Your overview could not be loaded. $error',
            onRetry: () =>
                ref.invalidate(homeSnapshotProvider(monthPeriodKey(_month))),
          ),
          data: (data) => _homeContent(
            context,
            data,
            hideBalances: settings.asData?.value['hide_balances'] == true,
          ),
        ),
      ],
    );
  }

  Widget _homeContent(
    BuildContext context,
    HomeSnapshot data, {
    required bool hideBalances,
  }) {
    final currency = data.dashboard.currencyCode;
    final available = data.dashboard.accountBalances
        .where((account) => account.currencyCode == currency)
        .fold<int>(0, (total, account) => total + account.balanceMinor);
    final accountless = data.dashboard.accountBalances.isEmpty;
    final totalBudget = data.budgets
        .where((item) => item.budget.mode == BudgetMode.fixedAmount)
        .fold<int>(0, (sum, item) => sum + item.limitMinor);
    final monthExpense = data.dashboard.expenseMinor;
    final today = DateTime.now();
    final daysElapsed = _month.year == today.year && _month.month == today.month
        ? today.day
        : DateTime(_month.year, _month.month + 1, 0).day;
    final dailyPace = daysElapsed == 0 ? 0 : monthExpense ~/ daysElapsed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (data.dashboard.openCandidateCount > 0) ...<Widget>[
          Semantics(
            button: true,
            label:
                '${data.dashboard.openCandidateCount} transactions awaiting review',
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: const Text('Transactions awaiting review'),
                subtitle: Text(
                  '${data.dashboard.openCandidateCount} item(s) need your decision.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.go('/transactions'),
              ),
            ),
          ),
          const SizedBox(height: HisaabSpacing.md),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(HisaabSpacing.lg),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[
                Theme.of(context).colorScheme.primary,
                Theme.of(context).colorScheme.secondary,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(HisaabSpacing.radius),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.18),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                  const SizedBox(width: HisaabSpacing.sm),
                  Text(
                    'Available balance',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HisaabSpacing.xs),
              Text(
                accountless
                    ? 'Set up an account'
                    : _money(available, currency, hideBalances),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontSize: 34,
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              if (accountless) ...<Widget>[
                const SizedBox(height: HisaabSpacing.sm),
                Text(
                  'Create a local account to calculate your available balance.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => context.go('/profile'),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Set up account'),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: HisaabSpacing.md),
        _SummaryRow(
          income: data.dashboard.incomeMinor,
          expense: data.dashboard.expenseMinor,
          net: data.dashboard.netMinor,
          currencyCode: currency,
          hideBalances: hideBalances,
        ),
        const SizedBox(height: HisaabSpacing.md),
        Wrap(
          spacing: HisaabSpacing.sm,
          runSpacing: HisaabSpacing.sm,
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: () => context.push('/transactions/new?kind=expense'),
              icon: const Icon(Icons.remove_rounded),
              label: const Text('Add expense'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.push('/transactions/new?kind=income'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add income'),
            ),
            FilledButton.icon(
              key: const Key('home-add-budget'),
              onPressed: () => context.go('/budgets'),
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: const Text('Add budget'),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.section),
        SurfaceGroup(
          title: 'Monthly spending',
          trailing: IconButton(
            tooltip: 'Open budgets',
            onPressed: () => context.go('/budgets'),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Today ${_money(data.todayExpenseMinor, currency, hideBalances)}'
                    '  ·  Daily pace ${_money(dailyPace, currency, hideBalances)}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: HisaabSpacing.sm),
                  if (data.budgets.isEmpty) ...<Widget>[
                    const Text('No active budgets for this month.'),
                    const SizedBox(height: HisaabSpacing.sm),
                    FilledButton.icon(
                      key: const Key('home-set-budget'),
                      onPressed: () => context.go('/budgets'),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Set your monthly budget'),
                    ),
                  ] else ...<Widget>[
                    Text(
                      'Fixed category limits total ${_money(totalBudget, currency, hideBalances)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    for (final item in data.budgets)
                      _BudgetProgressRow(
                        snapshot: item,
                        hideBalances: hideBalances,
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Accounts',
          trailing: TextButton(
            onPressed: () => context.go('/profile'),
            child: const Text('Manage'),
          ),
          children: <Widget>[
            if (data.dashboard.accountBalances.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text('No accounts yet. Add one to begin recording.'),
              )
            else
              for (final account in data.dashboard.accountBalances)
                ListTile(
                  minTileHeight: HisaabSpacing.minTouchTarget,
                  leading: const Icon(Icons.account_balance_outlined),
                  title: Text(account.name),
                  subtitle: Text(account.currencyCode),
                  trailing: Text(
                    _money(
                      account.balanceMinor,
                      account.currencyCode,
                      hideBalances,
                    ),
                  ),
                ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Savings goals',
          trailing: TextButton(
            onPressed: () => context.go('/budgets'),
            child: const Text('View'),
          ),
          children: <Widget>[
            if (data.savingsGoals.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text('No active savings goals.'),
              )
            else
              _GoalProgressRow(
                goal: data.savingsGoals.first,
                hideBalances: hideBalances,
              ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Recent transactions',
          trailing: TextButton(
            onPressed: () => context.go('/transactions'),
            child: const Text('All'),
          ),
          children: <Widget>[
            if (data.recentTransactions.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text('No confirmed transactions in this month.'),
              )
            else
              for (final transaction in data.recentTransactions)
                ListTile(
                  minTileHeight: HisaabSpacing.minTouchTarget,
                  leading: Icon(
                    transaction.kind == LedgerKind.transfer
                        ? Icons.swap_horiz_rounded
                        : transaction.kind == LedgerKind.income
                        ? Icons.add_circle_outline
                        : Icons.remove_circle_outline,
                  ),
                  title: Text(
                    transaction.description?.isNotEmpty == true
                        ? transaction.description!
                        : _kindLabel(transaction.kind),
                  ),
                  subtitle: Text(
                    '${transaction.localDateKey} · ${_sourceLabel(transaction.source)} · '
                    '${_statusLabel(transaction.status)}',
                  ),
                  trailing: Text(
                    _money(
                      transaction.amountMinor,
                      transaction.currencyCode,
                      hideBalances,
                    ),
                  ),
                  onTap: () => context.push('/transactions/${transaction.id}'),
                ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.xxl),
      ],
    );
  }

  Future<void> _chooseMonth() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _month,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Choose a date in the month to view',
    );
    if (selected == null || !mounted) return;
    setState(() => _month = DateTime(selected.year, selected.month));
  }

  String _kindLabel(LedgerKind kind) => switch (kind) {
    LedgerKind.income => 'Income',
    LedgerKind.expense => 'Expense',
    LedgerKind.transfer => 'Transfer',
  };

  String _money(int amountMinor, String currencyCode, bool hidden) => hidden
      ? '••••••'
      : formatMoneyMinor(amountMinor, currencyCode: currencyCode);

  String _sourceLabel(TransactionSource source) => switch (source) {
    TransactionSource.manualEntry => 'Manual',
    TransactionSource.notification => 'Notification',
    TransactionSource.sms => 'SMS',
    TransactionSource.import => 'Import',
  };

  String _statusLabel(TransactionStatus status) => switch (status) {
    TransactionStatus.successful => 'Successful',
    TransactionStatus.pending => 'Pending',
    TransactionStatus.failed => 'Failed',
    TransactionStatus.refunded => 'Refunded',
    TransactionStatus.reversed => 'Reversed',
  };
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.income,
    required this.expense,
    required this.net,
    required this.currencyCode,
    required this.hideBalances,
  });

  final int income;
  final int expense;
  final int net;
  final String currencyCode;
  final bool hideBalances;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _SummaryValue(
            label: 'Income',
            amount: income,
            currencyCode: currencyCode,
            hideBalances: hideBalances,
          ),
        ),
        const SizedBox(width: HisaabSpacing.sm),
        Expanded(
          child: _SummaryValue(
            label: 'Expenses',
            amount: expense,
            currencyCode: currencyCode,
            hideBalances: hideBalances,
          ),
        ),
        const SizedBox(width: HisaabSpacing.sm),
        Expanded(
          child: _SummaryValue(
            label: 'Net saved',
            amount: net,
            currencyCode: currencyCode,
            hideBalances: hideBalances,
          ),
        ),
      ],
    );
  }
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({
    required this.label,
    required this.amount,
    required this.currencyCode,
    required this.hideBalances,
  });

  final String label;
  final int amount;
  final String currencyCode;
  final bool hideBalances;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 76),
    padding: const EdgeInsets.all(HisaabSpacing.sm),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(HisaabSpacing.radius),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            hideBalances
                ? '••••••'
                : formatMoneyMinor(amount, currencyCode: currencyCode),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      ],
    ),
  );
}

class _BudgetProgressRow extends StatelessWidget {
  const _BudgetProgressRow({
    required this.snapshot,
    required this.hideBalances,
  });

  final BudgetSnapshot snapshot;
  final bool hideBalances;

  @override
  Widget build(BuildContext context) {
    final ratio = snapshot.limitMinor == 0
        ? 0.0
        : (snapshot.actualMinor / snapshot.limitMinor).clamp(0.0, 1.0);
    final percent = snapshot.limitMinor == 0
        ? 0
        : snapshot.actualMinor * 100 ~/ snapshot.limitMinor;
    final label = snapshot.budget.mode == BudgetMode.fixedAmount
        ? 'Category budget'
        : '${snapshot.budget.allocationGroup?.name ?? 'Allocation'} plan';
    return Padding(
      padding: const EdgeInsets.only(top: HisaabSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(snapshot.budget.name ?? label)),
              Text(
                hideBalances
                    ? '•••••• / ••••••'
                    : '${formatMoneyMinor(snapshot.actualMinor, currencyCode: snapshot.budget.currencyCode)} / '
                          '${formatMoneyMinor(snapshot.limitMinor, currencyCode: snapshot.budget.currencyCode)}',
              ),
            ],
          ),
          const SizedBox(height: HisaabSpacing.xs),
          LinearProgressIndicator(
            value: ratio,
            semanticsLabel: '$label progress',
            semanticsValue: '$percent percent used',
          ),
          Text('$percent% used', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _GoalProgressRow extends StatelessWidget {
  const _GoalProgressRow({required this.goal, required this.hideBalances});

  final SavingsGoalRecord goal;
  final bool hideBalances;

  @override
  Widget build(BuildContext context) {
    final ratio = (goal.contributedMinor / goal.targetMinor).clamp(0.0, 1.0);
    return ListTile(
      leading: const Icon(Icons.savings_outlined),
      title: Text(goal.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            hideBalances
                ? '•••••• of ••••••'
                : '${formatMoneyMinor(goal.contributedMinor, currencyCode: goal.currencyCode)} of '
                      '${formatMoneyMinor(goal.targetMinor, currencyCode: goal.currencyCode)}',
          ),
          const SizedBox(height: HisaabSpacing.xs),
          LinearProgressIndicator(
            value: ratio,
            semanticsLabel: '${goal.name} savings progress',
            semanticsValue: '${(ratio * 100).round()} percent',
          ),
        ],
      ),
    );
  }
}
