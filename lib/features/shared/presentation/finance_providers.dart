import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/backend_providers.dart';
import '../../../core/domain/ledger_models.dart';
import '../../../core/domain/repository_contracts.dart';

final financeRevisionProvider = NotifierProvider<FinanceRevision, int>(
  FinanceRevision.new,
);

class FinanceRevision extends Notifier<int> {
  @override
  int build() => 0;

  void refresh() => state++;
}

final accountsProvider = FutureProvider<List<AccountBalance>>((ref) async {
  ref.watch(financeRevisionProvider);
  final services = await ref.watch(hisaabServicesProvider.future);
  return services.accounts.listAccounts();
});

final categoriesProvider =
    FutureProvider.family<List<CategoryRecord>, (LedgerKind?, bool)>((
      ref,
      query,
    ) async {
      ref.watch(financeRevisionProvider);
      final services = await ref.watch(hisaabServicesProvider.future);
      return services.catalog.listCategories(
        kind: query.$1,
        includeArchived: query.$2,
      );
    });

final subcategoriesProvider =
    FutureProvider.family<List<SubcategoryRecord>, String>((
      ref,
      categoryId,
    ) async {
      ref.watch(financeRevisionProvider);
      final services = await ref.watch(hisaabServicesProvider.future);
      return services.catalog.listSubcategories(categoryId);
    });

final paymentMethodsProvider = FutureProvider<List<PaymentMethodRecord>>((
  ref,
) async {
  ref.watch(financeRevisionProvider);
  final services = await ref.watch(hisaabServicesProvider.future);
  return services.catalog.listPaymentMethods();
});

final transactionListProvider =
    FutureProvider.family<List<LedgerTransaction>, TransactionFilter>((
      ref,
      filter,
    ) async {
      ref.watch(financeRevisionProvider);
      final services = await ref.watch(hisaabServicesProvider.future);
      return services.transactions.listTransactions(
        filter,
        page: const PageRequest(limit: 1000),
      );
    });

final transactionByIdProvider =
    FutureProvider.family<LedgerTransaction?, String>((ref, id) async {
      ref.watch(financeRevisionProvider);
      final services = await ref.watch(hisaabServicesProvider.future);
      return services.transactions.getTransaction(id);
    });

final candidatesProvider = FutureProvider<List<CandidateReviewItem>>((
  ref,
) async {
  ref.watch(financeRevisionProvider);
  final services = await ref.watch(hisaabServicesProvider.future);
  return services.candidates.listCandidates(
    states: const <CandidateState>{
      CandidateState.needsReview,
      CandidateState.duplicateReviewPending,
    },
  );
});

final savingsGoalsProvider = FutureProvider<List<SavingsGoalRecord>>((
  ref,
) async {
  ref.watch(financeRevisionProvider);
  final services = await ref.watch(hisaabServicesProvider.future);
  return services.budgets.listSavingsGoals();
});

final recurringPlansProvider = FutureProvider<List<RecurringPlanRecord>>((
  ref,
) async {
  ref.watch(financeRevisionProvider);
  final services = await ref.watch(hisaabServicesProvider.future);
  return services.budgets.listRecurringPlans();
});

final localSettingsProvider = FutureProvider<Map<String, Object?>>((ref) async {
  ref.watch(financeRevisionProvider);
  final services = await ref.watch(hisaabServicesProvider.future);
  return services.settings.getAllSettings();
});

final notificationPermissionProvider = FutureProvider<TrackingPermissionState>((
  ref,
) async {
  final services = await ref.watch(hisaabServicesProvider.future);
  final state = await services.notificationTracking.getPermissionState();
  if (state != TrackingPermissionState.granted ||
      await services.settings.getSetting<bool>(
            'notification_tracking_enabled',
          ) !=
          true) {
    return state;
  }
  final queued = await services.notificationTracking.drainPendingCandidates();
  var createdCandidateCount = 0;
  for (final candidate in queued) {
    await services.candidates.submitCandidate(candidate);
    final reference = candidate.externalReference;
    if (reference != null) {
      await services.notificationTracking.acknowledgePendingCandidates(<String>{
        reference,
      });
    }
    createdCandidateCount++;
  }
  if (createdCandidateCount > 0) {
    ref.read(financeRevisionProvider.notifier).refresh();
  }
  return state;
});

final homeSnapshotProvider = FutureProvider.family<HomeSnapshot, String>((
  ref,
  periodKey,
) async {
  ref.watch(financeRevisionProvider);
  final services = await ref.watch(hisaabServicesProvider.future);
  final year = int.parse(periodKey.substring(0, 4));
  final month = int.parse(periodKey.substring(5, 7));
  final period = PeriodRange(
    startDate: DateTime(year, month),
    endDate: DateTime(year, month + 1, 0),
  );
  final dashboardFuture = services.transactions.getDashboard(period);
  final budgetRecordsFuture = services.budgets.listBudgets(
    periodType: BudgetPeriod.monthly,
    periodKey: periodKey,
  );
  final savingsGoalsFuture = services.budgets.listSavingsGoals();
  final today = DateTime.now();
  final todayReportFuture = services.transactions.getReport(
    PeriodRange(
      startDate: DateTime(today.year, today.month, today.day),
      endDate: DateTime(today.year, today.month, today.day),
    ),
  );
  final recentTransactionsFuture = services.transactions.listTransactions(
    TransactionFilter(startDate: period.startDate, endDate: period.endDate),
    page: const PageRequest(limit: 5),
  );
  final dashboard = await dashboardFuture;
  final budgetRecords = await budgetRecordsFuture;
  final savingsGoals = await savingsGoalsFuture;
  final todayReport = await todayReportFuture;
  final recentTransactions = await recentTransactionsFuture;
  final budgets = await Future.wait(
    budgetRecords.map((budget) async {
      final actualFuture = services.budgets.getBudgetActualMinor(budget.id);
      final limitFuture = budget.mode == BudgetMode.fixedAmount
          ? Future<int>.value(budget.limitMinor ?? 0)
          : services.budgets.getBudgetAllocationAmountMinor(budget.id);
      final actual = await actualFuture;
      final limit = await limitFuture;
      return BudgetSnapshot(
        budget: budget,
        actualMinor: actual,
        limitMinor: limit,
      );
    }),
  );
  return HomeSnapshot(
    dashboard: dashboard,
    todayExpenseMinor: todayReport.expenseMinor,
    budgets: budgets,
    savingsGoals: savingsGoals,
    recentTransactions: recentTransactions,
  );
});

final budgetSnapshotProvider =
    FutureProvider.family<BudgetSnapshotList, String>((ref, periodKey) async {
      ref.watch(financeRevisionProvider);
      final services = await ref.watch(hisaabServicesProvider.future);
      final records = await services.budgets.listBudgets(
        periodType: BudgetPeriod.monthly,
        periodKey: periodKey,
      );
      final snapshots = await Future.wait(
        records.map((budget) async {
          final actualFuture = services.budgets.getBudgetActualMinor(budget.id);
          final limitFuture = budget.mode == BudgetMode.fixedAmount
              ? Future<int>.value(budget.limitMinor ?? 0)
              : services.budgets.getBudgetAllocationAmountMinor(budget.id);
          final actual = await actualFuture;
          final limit = await limitFuture;
          return BudgetSnapshot(
            budget: budget,
            actualMinor: actual,
            limitMinor: limit,
          );
        }),
      );
      return BudgetSnapshotList(items: snapshots);
    });

final reportSnapshotProvider =
    FutureProvider.family<ReportSnapshot, ReportQuery>((ref, query) async {
      ref.watch(financeRevisionProvider);
      final services = await ref.watch(hisaabServicesProvider.future);
      final report = await services.transactions.getReport(query.period);
      final comparison = await services.transactions.comparePeriods(
        query.previousPeriod,
        query.period,
      );
      return ReportSnapshot(report: report, comparison: comparison.periodA);
    });

class HomeSnapshot {
  const HomeSnapshot({
    required this.dashboard,
    required this.todayExpenseMinor,
    required this.budgets,
    required this.savingsGoals,
    required this.recentTransactions,
  });

  final DashboardSummary dashboard;
  final int todayExpenseMinor;
  final List<BudgetSnapshot> budgets;
  final List<SavingsGoalRecord> savingsGoals;
  final List<LedgerTransaction> recentTransactions;
}

class BudgetSnapshotList {
  const BudgetSnapshotList({required this.items});

  final List<BudgetSnapshot> items;
}

class BudgetSnapshot {
  const BudgetSnapshot({
    required this.budget,
    required this.actualMinor,
    required this.limitMinor,
  });

  final BudgetRecord budget;
  final int actualMinor;
  final int limitMinor;
}

class ReportQuery {
  const ReportQuery({required this.period, required this.previousPeriod});

  final PeriodRange period;
  final PeriodRange previousPeriod;

  @override
  bool operator ==(Object other) =>
      other is ReportQuery &&
      other.period.startDate == period.startDate &&
      other.period.endDate == period.endDate &&
      other.previousPeriod.startDate == previousPeriod.startDate &&
      other.previousPeriod.endDate == previousPeriod.endDate;

  @override
  int get hashCode => Object.hash(
    period.startDate,
    period.endDate,
    previousPeriod.startDate,
    previousPeriod.endDate,
  );
}

class ReportSnapshot {
  const ReportSnapshot({required this.report, required this.comparison});

  final FinanceReport report;
  final FinanceReport comparison;
}
