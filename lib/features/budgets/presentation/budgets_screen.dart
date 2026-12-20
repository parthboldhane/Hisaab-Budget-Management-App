import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/data/backend_providers.dart';
import '../../../core/design/hisaab_spacing.dart';
import '../../../core/domain/backend_errors.dart';
import '../../../core/domain/ledger_models.dart';
import '../../../core/domain/money_formatter.dart';
import '../../../core/domain/repository_contracts.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/loading_state.dart';
import '../../../core/widgets/page_heading.dart';
import '../../shared/presentation/finance_providers.dart';
import '../../shared/presentation/presentation_utils.dart';

class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _lastBudgetAlertKey;

  String get _periodKey => monthPeriodKey(_month);

  @override
  Widget build(BuildContext context) {
    final budgetSnapshot = ref.watch(budgetSnapshotProvider(_periodKey));
    final goals = ref.watch(savingsGoalsProvider);
    final recurring = ref.watch(recurringPlansProvider);
    final categories = ref.watch(
      categoriesProvider((LedgerKind.expense, false)),
    );
    final settings = ref.watch(localSettingsProvider);
    final alertsEnabled =
        settings.asData?.value['budget_alerts_enabled'] == true;

    return ListView(
      padding: const EdgeInsets.all(HisaabSpacing.page),
      children: <Widget>[
        const PageHeading(
          title: 'Budgets',
          description: 'Plan spending and savings using actuals derived from your ledger.',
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
          ],
        ),
        const SizedBox(height: HisaabSpacing.sm),
        Wrap(
          spacing: HisaabSpacing.sm,
          runSpacing: HisaabSpacing.sm,
          children: <Widget>[
            OutlinedButton.icon(
              key: const Key('add-category-budget'),
              onPressed: _createFixedBudget,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add category budget'),
            ),
            OutlinedButton.icon(
              onPressed: _setupAllocation,
              icon: const Icon(Icons.pie_chart_outline_rounded),
              label: const Text('Allocation plan'),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.lg),
        budgetSnapshot.when(
          loading: () => const LoadingState(label: 'Loading budgets'),
          error: (error, stack) => ErrorState(
            message: 'Budgets could not be loaded. $error',
            onRetry: () => ref.invalidate(budgetSnapshotProvider(_periodKey)),
          ),
          data: (snapshot) {
            _maybeShowBudgetAlert(snapshot, alertsEnabled);
            return _budgetList(snapshot, categories, alertsEnabled);
          },
        ),
        const SizedBox(height: HisaabSpacing.section),
        _savingsSection(goals),
        const SizedBox(height: HisaabSpacing.section),
        _recurringSection(recurring),
        const SizedBox(height: HisaabSpacing.xxl),
      ],
    );
  }

  Widget _budgetList(
    BudgetSnapshotList snapshot,
    AsyncValue<List<CategoryRecord>> categories,
    bool alertsEnabled,
  ) {
    if (snapshot.items.isEmpty) {
      return const EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: 'No active plan for this month',
        message: 'Create a category limit or allocation plan. Actual spending will be derived from confirmed ledger transactions.',
      );
    }
    final names = <String, String>{
      for (final item in categories.asData?.value ?? <CategoryRecord>[])
        item.id: item.name,
    };
    final alerts = alertsEnabled
        ? snapshot.items
              .where((item) {
                final threshold = item.budget.alertThresholdMinor;
                return (threshold != null && item.actualMinor >= threshold) ||
                    (item.limitMinor > 0 &&
                        item.actualMinor >= item.limitMinor);
              })
              .toList(growable: false)
        : <BudgetSnapshot>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (alerts.isNotEmpty)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(HisaabSpacing.md),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.notifications_active_outlined),
                  const SizedBox(width: HisaabSpacing.sm),
                  Expanded(
                    child: Text(
                      '${alerts.length} budget alert${alerts.length == 1 ? '' : 's'}: spending reached a threshold or limit.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (alerts.isNotEmpty) const SizedBox(height: HisaabSpacing.sm),
        SurfaceGroup(
          title: 'Plans and category budgets',
          children: <Widget>[
            for (final item in snapshot.items)
              _BudgetRow(
                snapshot: item,
                categoryName: names[item.budget.categoryId],
                onEdit: item.budget.mode == BudgetMode.fixedAmount
                    ? () => _editFixedBudget(item.budget)
                    : null,
                onArchive: () => _archiveBudget(item.budget),
              ),
          ],
        ),
      ],
    );
  }

  Widget _savingsSection(AsyncValue<List<SavingsGoalRecord>> goals) {
    return SurfaceGroup(
      title: 'Savings goals',
      trailing: IconButton(
        key: const Key('create-savings-goal'),
        tooltip: 'Create savings goal',
        onPressed: _createSavingsGoal,
        icon: const Icon(Icons.add_rounded),
      ),
      children: <Widget>[
        goals.when(
          loading: () => const LoadingState(label: 'Loading savings goals'),
          error: (error, stack) => ErrorState(
            message: 'Savings goals could not be loaded. $error',
            onRetry: () => ref.invalidate(savingsGoalsProvider),
          ),
          data: (items) => items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text('No active savings goals yet.'),
                )
              : Column(
                  children: <Widget>[
                    for (final goal in items)
                      _SavingsGoalRow(
                        goal: goal,
                        onEdit: () => _editSavingsGoal(goal),
                        onContribute: () => _recordContribution(goal),
                        onArchive: () => _archiveGoal(goal),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _recurringSection(AsyncValue<List<RecurringPlanRecord>> recurring) {
    return SurfaceGroup(
      title: 'Recurring plans',
      trailing: IconButton(
        tooltip: 'Create recurring plan',
        onPressed: _createRecurringPlan,
        icon: const Icon(Icons.add_rounded),
      ),
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            'Plans are reminders only. They never mark a transaction as paid.',
          ),
        ),
        recurring.when(
          loading: () => const LoadingState(label: 'Loading recurring plans'),
          error: (error, stack) => ErrorState(
            message: 'Recurring plans could not be loaded. $error',
            onRetry: () => ref.invalidate(recurringPlansProvider),
          ),
          data: (items) => items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text('No recurring plans.'),
                )
              : Column(
                  children: <Widget>[
                    for (final plan in items)
                      _RecurringPlanRow(
                        plan: plan,
                        onEdit: () => _editRecurringPlan(plan),
                        onToggle: () => _toggleRecurringPlan(plan),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _createFixedBudget() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => _FixedBudgetDialog(periodKey: _periodKey),
    );
    if (created == true) _refresh();
  }

  Future<void> _editFixedBudget(BudgetRecord budget) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _FixedBudgetDialog(periodKey: _periodKey, budget: budget),
    );
    if (updated == true) _refresh();
  }

  Future<void> _setupAllocation() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _AllocationPlanDialog(periodKey: _periodKey),
    );
    if (saved == true) _refresh();
  }

  Future<void> _createSavingsGoal() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => const _SavingsGoalDialog(),
    );
    if (created == true) _refresh();
  }

  Future<void> _editSavingsGoal(SavingsGoalRecord goal) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (context) => _SavingsGoalDialog(goal: goal),
    );
    if (updated == true) _refresh();
  }

  Future<void> _recordContribution(SavingsGoalRecord goal) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => _ContributionDialog(goal: goal),
    );
    if (created == true) _refresh();
  }

  Future<void> _createRecurringPlan() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => const _RecurringPlanDialog(),
    );
    if (created == true) _refresh();
  }

  Future<void> _editRecurringPlan(RecurringPlanRecord plan) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (context) => _RecurringPlanDialog(plan: plan),
    );
    if (updated == true) _refresh();
  }

  Future<void> _archiveBudget(BudgetRecord budget) async {
    final confirmed = await confirmAction(
      context,
      title: 'Archive this budget?',
      message:
          'Its history remains available, but it will no longer be active.',
      confirmLabel: 'Archive',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.budgets.archiveBudget(budget.id);
      _refresh();
    } on BackendException catch (error) {
      if (mounted) showActionError(context, error);
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  Future<void> _archiveGoal(SavingsGoalRecord goal) async {
    final confirmed = await confirmAction(
      context,
      title: 'Archive this savings goal?',
      message: 'Your contribution history will be preserved.',
      confirmLabel: 'Archive',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.budgets.archiveSavingsGoal(goal.id);
      _refresh();
    } on BackendException catch (error) {
      if (mounted) showActionError(context, error);
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  Future<void> _toggleRecurringPlan(RecurringPlanRecord plan) async {
    final status = plan.status == RecurringStatus.active
        ? RecurringStatus.paused
        : RecurringStatus.active;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.budgets.setRecurringPlanStatus(plan.id, status);
      _refresh();
    } on BackendException catch (error) {
      if (mounted) showActionError(context, error);
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  Future<void> _maybeShowBudgetAlert(
    BudgetSnapshotList snapshot,
    bool alertsEnabled,
  ) async {
    if (!alertsEnabled) return;
    final alerts = snapshot.items
        .where((item) {
          final threshold = item.budget.alertThresholdMinor;
          return (threshold != null && item.actualMinor >= threshold) ||
              (item.limitMinor > 0 && item.actualMinor >= item.limitMinor);
        })
        .toList(growable: false);
    if (alerts.isEmpty) return;
    final key = '$_periodKey:${alerts.map((item) => item.budget.id).join(',')}';
    if (_lastBudgetAlertKey == key) return;
    _lastBudgetAlertKey = key;
    final services = await ref.read(hisaabServicesProvider.future);
    await services.notificationTracking.showBudgetAlert(
      title: 'HISAAB budget alert',
      body:
          '${alerts.length} budget${alerts.length == 1 ? '' : 's'} reached a threshold or limit.',
    );
  }

  void _refresh() {
    ref.read(financeRevisionProvider.notifier).refresh();
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({
    required this.snapshot,
    required this.onArchive,
    required this.onEdit,
    this.categoryName,
  });

  final BudgetSnapshot snapshot;
  final String? categoryName;
  final VoidCallback onArchive;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final limit = snapshot.limitMinor;
    final actual = snapshot.actualMinor;
    final ratio = limit == 0 ? 0.0 : (actual / limit).clamp(0.0, 1.0);
    final percent = limit == 0 ? 0 : actual * 100 ~/ limit;
    final name = snapshot.budget.mode == BudgetMode.fixedAmount
        ? categoryName ?? 'Category budget'
        : snapshot.budget.name ??
              '${snapshot.budget.allocationGroup?.name ?? 'Allocation'} plan';
    final remaining = limit - actual;
    return ListTile(
      minTileHeight: HisaabSpacing.minTouchTarget,
      title: Text(name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${formatMoneyMinor(actual, currencyCode: snapshot.budget.currencyCode)} spent of '
            '${formatMoneyMinor(limit, currencyCode: snapshot.budget.currencyCode)} · '
            '${remaining < 0 ? 'Over by ${formatMoneyMinor(remaining.abs(), currencyCode: snapshot.budget.currencyCode)}' : '${formatMoneyMinor(remaining, currencyCode: snapshot.budget.currencyCode)} remaining'}',
          ),
          const SizedBox(height: HisaabSpacing.xs),
          LinearProgressIndicator(
            value: ratio,
            semanticsLabel: '$name budget progress',
            semanticsValue: '${(ratio * 100).round()}',
          ),
          Text('$percent% used', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      trailing: Wrap(
        children: <Widget>[
          if (onEdit != null)
            IconButton(
              tooltip: 'Edit $name',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
          IconButton(
            tooltip: 'Archive $name',
            onPressed: onArchive,
            icon: const Icon(Icons.archive_outlined),
          ),
        ],
      ),
    );
  }
}

class _SavingsGoalRow extends StatelessWidget {
  const _SavingsGoalRow({
    required this.goal,
    required this.onEdit,
    required this.onContribute,
    required this.onArchive,
  });

  final SavingsGoalRecord goal;
  final VoidCallback onEdit;
  final VoidCallback onContribute;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final progress = (goal.contributedMinor / goal.targetMinor).clamp(0.0, 1.0);
    return ListTile(
      leading: const Icon(Icons.savings_outlined),
      title: Text(goal.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${formatMoneyMinor(goal.contributedMinor, currencyCode: goal.currencyCode)} of '
            '${formatMoneyMinor(goal.targetMinor, currencyCode: goal.currencyCode)}'
            '${goal.deadline == null ? '' : ' · Due ${DateFormat.yMMMd('en_IN').format(goal.deadline!.toLocal())}'}',
          ),
          const SizedBox(height: HisaabSpacing.xs),
          LinearProgressIndicator(
            value: progress,
            semanticsLabel: '${goal.name} savings progress',
            semanticsValue: '${(progress * 100).round()}',
          ),
        ],
      ),
      trailing: Wrap(
        children: <Widget>[
          IconButton(
            tooltip: 'Edit savings goal',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Record contribution',
            onPressed: onContribute,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
          IconButton(
            tooltip: 'Archive savings goal',
            onPressed: onArchive,
            icon: const Icon(Icons.archive_outlined),
          ),
        ],
      ),
    );
  }
}

class _RecurringPlanRow extends StatelessWidget {
  const _RecurringPlanRow({
    required this.plan,
    required this.onEdit,
    required this.onToggle,
  });

  final RecurringPlanRecord plan;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.event_repeat_outlined),
    title: Text(plan.name),
    subtitle: Text(
      '${plan.template.kind.name} · ${plan.cadence.name} · '
      '${formatMoneyMinor(plan.template.amountMinor, currencyCode: plan.template.currencyCode)}\n'
      'Next due ${DateFormat.yMMMd('en_IN').format(plan.nextDueAt.toLocal())} · '
      '${plan.status.name} · not marked as paid',
    ),
    isThreeLine: true,
    trailing: Wrap(
      children: <Widget>[
        IconButton(
          tooltip: 'Edit recurring plan',
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
        ),
        IconButton(
          tooltip: plan.status == RecurringStatus.active
              ? 'Pause plan'
              : 'Resume plan',
          onPressed: onToggle,
          icon: Icon(
            plan.status == RecurringStatus.active
                ? Icons.pause_circle_outline
                : Icons.play_circle_outline,
          ),
        ),
      ],
    ),
  );
}

class _FixedBudgetDialog extends ConsumerStatefulWidget {
  const _FixedBudgetDialog({required this.periodKey, this.budget});

  final String periodKey;
  final BudgetRecord? budget;

  @override
  ConsumerState<_FixedBudgetDialog> createState() => _FixedBudgetDialogState();
}

class _FixedBudgetDialogState extends ConsumerState<_FixedBudgetDialog> {
  late final TextEditingController _amount;
  late final TextEditingController _threshold;
  String? _categoryId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final budget = widget.budget;
    _amount = TextEditingController(
      text: budget?.limitMinor == null
          ? ''
          : amountInputFromMinor(budget!.limitMinor!),
    );
    _threshold = TextEditingController(
      text: budget?.alertThresholdMinor == null
          ? ''
          : amountInputFromMinor(budget!.alertThresholdMinor!),
    );
    _categoryId = budget?.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _threshold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(
      categoriesProvider((LedgerKind.expense, false)),
    );
    return AlertDialog(
      title: Text(
        widget.budget == null ? 'Category budget' : 'Edit category budget',
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            categories.when(
              loading: () => const LoadingState(label: 'Loading categories'),
              error: (error, stack) =>
                  ErrorState(message: 'Categories could not be loaded. $error'),
              data: (items) => DropdownButtonFormField<String>(
                key: const Key('budget-category-picker'),
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: 'Category'),
                items: items
                    .map(
                      (item) => DropdownMenuItem<String>(
                        value: item.id,
                        child: Text(item.name),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (value) => setState(() => _categoryId = value),
              ),
            ),
            TextField(
              key: const Key('budget-limit-field'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Monthly limit',
                prefixText: '₹ ',
              ),
            ),
            TextField(
              key: const Key('budget-threshold-field'),
              controller: _threshold,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Alert threshold amount (optional)',
                prefixText: '₹ ',
              ),
            ),
            if (_error != null) Text(_error!),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(widget.budget == null ? 'Save budget' : 'Update budget'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final amount = parseAmountMinor(_amount.text);
    final threshold = _threshold.text.trim().isEmpty
        ? null
        : parseAmountMinor(_threshold.text);
    if (_categoryId == null ||
        amount == null ||
        amount <= 0 ||
        (_threshold.text.trim().isNotEmpty &&
            (threshold == null || threshold <= 0))) {
      setState(
        () => _error = 'Choose a category and enter valid rupee amounts.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final input = BudgetInput(
        periodType: BudgetPeriod.monthly,
        periodKey: widget.periodKey,
        mode: BudgetMode.fixedAmount,
        currencyCode: widget.budget?.currencyCode ?? 'INR',
        categoryId: _categoryId,
        limitMinor: amount,
        alertThresholdMinor: threshold,
      );
      if (widget.budget == null) {
        await services.budgets.createFixedBudget(input);
      } else {
        await services.budgets.updateFixedBudget(widget.budget!.id, input);
      }
      if (mounted) Navigator.pop(context, true);
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not save budget: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _AllocationPlanDialog extends ConsumerStatefulWidget {
  const _AllocationPlanDialog({required this.periodKey});

  final String periodKey;

  @override
  ConsumerState<_AllocationPlanDialog> createState() =>
      _AllocationPlanDialogState();
}

class _AllocationPlanDialogState extends ConsumerState<_AllocationPlanDialog> {
  final _needs = TextEditingController(text: '50');
  final _wants = TextEditingController(text: '30');
  final _savings = TextEditingController(text: '20');
  IncomeBaseMode _incomeBase = IncomeBaseMode.confirmedIncomeOnly;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _needs.dispose();
    _wants.dispose();
    _savings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Allocation plan'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'Use 50/30/20 or adjust the percentages. Active allocations must total exactly 100%.',
            ),
            Row(
              children: <Widget>[
                Expanded(child: _percentField('Needs %', _needs)),
                const SizedBox(width: 8),
                Expanded(child: _percentField('Wants %', _wants)),
                const SizedBox(width: 8),
                Expanded(child: _percentField('Savings %', _savings)),
              ],
            ),
            DropdownButtonFormField<IncomeBaseMode>(
              initialValue: _incomeBase,
              decoration: const InputDecoration(labelText: 'Income base'),
              items: const <DropdownMenuItem<IncomeBaseMode>>[
                DropdownMenuItem(
                  value: IncomeBaseMode.confirmedIncomeOnly,
                  child: Text('Confirmed income'),
                ),
                DropdownMenuItem(
                  value: IncomeBaseMode.netMonthlyAmount,
                  child: Text('Income minus expenses'),
                ),
                DropdownMenuItem(
                  value: IncomeBaseMode.allIncome,
                  child: Text('All successful income'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _incomeBase = value);
              },
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Save plan'),
      ),
    ],
  );

  Widget _percentField(String label, TextEditingController controller) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label, suffixText: '%'),
      );

  Future<void> _save() async {
    final values = <int?>[
      int.tryParse(_needs.text),
      int.tryParse(_wants.text),
      int.tryParse(_savings.text),
    ];
    if (values.any((value) => value == null || value < 1 || value > 100) ||
        values.cast<int>().fold<int>(0, (sum, value) => sum + value) != 100) {
      setState(() => _error = 'Each percentage must be 1–100 and total 100%.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.budgets.saveAllocationPlan(
        AllocationPlanInput(
          planId: 'monthly-${widget.periodKey}',
          periodType: BudgetPeriod.monthly,
          periodKey: widget.periodKey,
          incomeBaseMode: _incomeBase,
          allocations: <AllocationInput>[
            AllocationInput(
              group: AllocationGroup.needs,
              percentage: values[0]!,
            ),
            AllocationInput(
              group: AllocationGroup.wants,
              percentage: values[1]!,
            ),
            AllocationInput(
              group: AllocationGroup.savings,
              percentage: values[2]!,
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not save plan: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _SavingsGoalDialog extends ConsumerStatefulWidget {
  const _SavingsGoalDialog({this.goal});

  final SavingsGoalRecord? goal;

  @override
  ConsumerState<_SavingsGoalDialog> createState() => _SavingsGoalDialogState();
}

class _SavingsGoalDialogState extends ConsumerState<_SavingsGoalDialog> {
  late final TextEditingController _name;
  late final TextEditingController _target;
  DateTime? _deadline;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    _name = TextEditingController(text: goal?.name);
    _target = TextEditingController(
      text: goal == null ? '' : amountInputFromMinor(goal.targetMinor),
    );
    _deadline = goal?.deadline?.toLocal();
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.goal == null ? 'Create savings goal' : 'Edit savings goal',
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        TextField(
          key: const Key('savings-goal-name-field'),
          controller: _name,
          decoration: const InputDecoration(labelText: 'Goal name'),
        ),
        TextField(
          key: const Key('savings-goal-target-field'),
          controller: _target,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Target',
            prefixText: '₹ ',
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Deadline (optional)'),
          subtitle: Text(
            _deadline == null
                ? 'No deadline'
                : DateFormat.yMMMd('en_IN').format(_deadline!),
          ),
          trailing: const Icon(Icons.calendar_today_outlined),
          onTap: _pickDeadline,
        ),
        if (_error != null) Text(_error!),
      ],
    ),
    actions: <Widget>[
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(widget.goal == null ? 'Create goal' : 'Update goal'),
      ),
    ],
  );

  Future<void> _pickDeadline() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _deadline ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) setState(() => _deadline = date);
  }

  Future<void> _save() async {
    final target = parseAmountMinor(_target.text);
    if (_name.text.trim().isEmpty || target == null || target <= 0) {
      setState(() => _error = 'Enter a name and a positive target amount.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final input = SavingsGoalInput(
        name: _name.text.trim(),
        targetMinor: target,
        currencyCode: widget.goal?.currencyCode ?? 'INR',
        deadline: _deadline,
        accountId: widget.goal?.accountId,
      );
      if (widget.goal == null) {
        await services.budgets.createSavingsGoal(input);
      } else {
        await services.budgets.updateSavingsGoal(widget.goal!.id, input);
      }
      if (mounted) Navigator.pop(context, true);
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not create goal: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _ContributionDialog extends ConsumerStatefulWidget {
  const _ContributionDialog({required this.goal});

  final SavingsGoalRecord goal;

  @override
  ConsumerState<_ContributionDialog> createState() =>
      _ContributionDialogState();
}

class _ContributionDialogState extends ConsumerState<_ContributionDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Contribute to ${widget.goal.name}'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Text(
          'A contribution records earmarked savings; it does not create income or move account money.',
        ),
        TextField(
          key: const Key('savings-contribution-amount-field'),
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Amount',
            prefixText: '₹ ',
          ),
        ),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Note (optional)'),
        ),
        if (_error != null) Text(_error!),
      ],
    ),
    actions: <Widget>[
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Record contribution'),
      ),
    ],
  );

  Future<void> _save() async {
    final amount = parseAmountMinor(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter a positive contribution amount.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.budgets.recordSavingsContribution(
        SavingsContributionInput(
          goalId: widget.goal.id,
          amountMinor: amount,
          currencyCode: widget.goal.currencyCode,
          occurredAt: DateTime.now().toUtc(),
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not record contribution: $error');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _RecurringPlanDialog extends ConsumerStatefulWidget {
  const _RecurringPlanDialog({this.plan});

  final RecurringPlanRecord? plan;

  @override
  ConsumerState<_RecurringPlanDialog> createState() =>
      _RecurringPlanDialogState();
}

class _RecurringPlanDialogState extends ConsumerState<_RecurringPlanDialog> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late LedgerKind _kind;
  late RecurringCadence _cadence;
  late DateTime _nextDue;
  String? _accountId;
  String? _destinationAccountId;
  String? _categoryId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final plan = widget.plan;
    _name = TextEditingController(text: plan?.name ?? '');
    _amount = TextEditingController(
      text: plan == null ? '' : amountInputFromMinor(plan.template.amountMinor),
    );
    _kind = plan?.template.kind ?? LedgerKind.expense;
    _cadence = plan?.cadence ?? RecurringCadence.monthly;
    _nextDue = plan?.nextDueAt.toLocal() ?? DateTime.now();
    _accountId = plan?.template.accountId;
    _accountId ??= plan?.template.sourceAccountId;
    _destinationAccountId = plan?.template.destinationAccountId;
    _categoryId = plan?.template.categoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final categories = ref.watch(categoriesProvider((_kind, false)));
    return AlertDialog(
      title: Text(
        widget.plan == null ? 'New recurring plan' : 'Edit recurring plan',
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text(
                'This plan is not a transaction and will never be marked paid automatically.',
              ),
              TextField(
                key: const Key('recurring-plan-name-field'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Plan name'),
              ),
              DropdownButtonFormField<LedgerKind>(
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Type'),
                items: LedgerKind.values
                    .map(
                      (kind) => DropdownMenuItem<LedgerKind>(
                        value: kind,
                        child: Text(kind.name),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (value) => setState(() {
                  if (value == null) return;
                  _kind = value;
                  _categoryId = null;
                }),
              ),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Amount',
                  prefixText: '₹ ',
                ),
              ),
              DropdownButtonFormField<RecurringCadence>(
                initialValue: _cadence,
                decoration: const InputDecoration(labelText: 'Cadence'),
                items: RecurringCadence.values
                    .map(
                      (cadence) => DropdownMenuItem<RecurringCadence>(
                        value: cadence,
                        child: Text(cadence.name),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (value) {
                  if (value != null) setState(() => _cadence = value);
                },
              ),
              accounts.when(
                loading: () => const LoadingState(label: 'Loading accounts'),
                error: (error, stack) =>
                    ErrorState(message: 'Accounts could not be loaded. $error'),
                data: (items) => DropdownButtonFormField<String>(
                  initialValue: _accountId,
                  decoration: const InputDecoration(labelText: 'Account'),
                  items: items
                      .map(
                        (item) => DropdownMenuItem<String>(
                          value: item.accountId,
                          child: Text(item.name),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) => setState(() => _accountId = value),
                ),
              ),
              if (_kind == LedgerKind.transfer)
                accounts.when(
                  loading: () =>
                      const LoadingState(label: 'Loading destination accounts'),
                  error: (error, stack) => ErrorState(
                    message: 'Accounts could not be loaded. $error',
                  ),
                  data: (items) => DropdownButtonFormField<String>(
                    initialValue: _destinationAccountId,
                    decoration: const InputDecoration(
                      labelText: 'Destination account',
                    ),
                    items: items
                        .map(
                          (item) => DropdownMenuItem<String>(
                            value: item.accountId,
                            child: Text(item.name),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) =>
                        setState(() => _destinationAccountId = value),
                  ),
                ),
              if (_kind != LedgerKind.transfer)
                categories.when(
                  loading: () =>
                      const LoadingState(label: 'Loading categories'),
                  error: (error, stack) => ErrorState(
                    message: 'Categories could not be loaded. $error',
                  ),
                  data: (items) => DropdownButtonFormField<String>(
                    initialValue: _categoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: items
                        .map(
                          (item) => DropdownMenuItem<String>(
                            value: item.id,
                            child: Text(item.name),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) => setState(() => _categoryId = value),
                  ),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Next due date'),
                subtitle: Text(DateFormat.yMMMd('en_IN').format(_nextDue)),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: _pickDate,
              ),
              if (_error != null) Text(_error!),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save plan'),
        ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _nextDue,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) setState(() => _nextDue = date);
  }

  Future<void> _save() async {
    final amount = parseAmountMinor(_amount.text);
    if (_name.text.trim().isEmpty ||
        amount == null ||
        amount <= 0 ||
        _accountId == null ||
        (_kind == LedgerKind.transfer &&
            (_destinationAccountId == null ||
                _destinationAccountId == _accountId))) {
      setState(
        () => _error =
            'Enter a name, positive amount, and valid account selection.',
      );
      return;
    }
    final local = DateTime(_nextDue.year, _nextDue.month, _nextDue.day);
    final input = TransactionInput(
      kind: _kind,
      amountMinor: amount,
      currencyCode: 'INR',
      occurredAtUtc: local.toUtc(),
      localDateKey: localDateKey(local),
      status: TransactionStatus.successful,
      accountId: _kind == LedgerKind.transfer ? null : _accountId,
      sourceAccountId: _kind == LedgerKind.transfer ? _accountId : null,
      destinationAccountId: _kind == LedgerKind.transfer
          ? _destinationAccountId
          : null,
      categoryId: _kind == LedgerKind.transfer ? null : _categoryId,
      occurredLocalOffsetMinutes: local.timeZoneOffset.inMinutes,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final plan = RecurringPlanInput(
        name: _name.text.trim(),
        cadence: _cadence,
        startAt: local.toUtc(),
        nextDueAt: local.toUtc(),
        template: input,
      );
      if (widget.plan == null) {
        await services.budgets.createRecurringPlan(plan);
      } else {
        await services.budgets.updateRecurringPlan(widget.plan!.id, plan);
      }
      if (mounted) Navigator.pop(context, true);
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not save plan: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
