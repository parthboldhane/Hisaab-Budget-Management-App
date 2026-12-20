import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/core/application/finance_services.dart';
import 'package:hisaab/core/data/android_local_adapters.dart';
import 'package:hisaab/core/data/app_database.dart';
import 'package:hisaab/core/data/drift_hisaab_repository.dart';
import 'package:hisaab/core/data/local_file_services.dart';
import 'package:hisaab/core/domain/backend_errors.dart';
import 'package:hisaab/core/domain/ledger_models.dart';
import 'package:hisaab/core/domain/money_formatter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  late DriftHisaabRepository repository;

  setUp(() async {
    database = AppDatabase.forTesting();
    repository = DriftHisaabRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  DateTime utc(int year, int month, int day, [int hour = 12]) =>
      DateTime.utc(year, month, day, hour);

  TransactionInput entry({
    required LedgerKind kind,
    required int amount,
    required String accountId,
    required DateTime at,
    String? categoryId,
    String? externalReference,
    ExpenseBehavior? expenseBehavior,
    AllocationGroup? allocationGroup,
    String? allocationGroupName,
  }) => TransactionInput(
    kind: kind,
    amountMinor: amount,
    currencyCode: 'INR',
    occurredAtUtc: at,
    localDateKey:
        '${at.year.toString().padLeft(4, '0')}-'
        '${at.month.toString().padLeft(2, '0')}-'
        '${at.day.toString().padLeft(2, '0')}',
    status: TransactionStatus.successful,
    accountId: accountId,
    occurredLocalOffsetMinutes: 0,
    categoryId: categoryId,
    externalReference: externalReference,
    expenseBehavior: expenseBehavior,
    allocationGroup: allocationGroup,
    allocationGroupName: allocationGroupName,
  );

  NormalizedCandidateInput candidate({
    required String accountId,
    required int amount,
    required DateTime at,
    String? externalReference,
  }) => NormalizedCandidateInput(
    source: TransactionSource.notification,
    kind: LedgerKind.expense,
    amountMinor: amount,
    currencyCode: 'INR',
    occurredAtUtc: at,
    localDateKey:
        '${at.year.toString().padLeft(4, '0')}-'
        '${at.month.toString().padLeft(2, '0')}-'
        '${at.day.toString().padLeft(2, '0')}',
    status: TransactionStatus.successful,
    accountId: accountId,
    externalReference: externalReference,
    occurredLocalOffsetMinutes: 0,
  );

  test('money stays integer paise and INR formatting is exact', () {
    const first = Money(amountMinor: 12550);
    const second = Money(amountMinor: 50);
    expect((first + second).amountMinor, 12600);
    expect((first - second).amountMinor, 12500);
    expect(formatMoneyMinor(123456), '₹1,234.56');
    expect(formatMoneyMinor(1), '₹0.01');
  });

  test('PIN app lock stores a salted hash and verifies correctly', () async {
    final security = PinLocalSecurityService(settings: repository);
    await security.setPin('1234');
    expect(await security.authenticate('1234'), isTrue);
    expect(await security.authenticate('0000'), isFalse);
    await security.clearPin();
    expect(await security.authenticate('1234'), isFalse);
  });

  test('local settings survive closing and reopening the database', () async {
    final directory = await Directory.systemTemp.createTemp(
      'hisaab-settings-persistence-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'settings.sqlite'));

    await database.close();
    database = AppDatabase(NativeDatabase(file));
    repository = DriftHisaabRepository(database);
    await repository.setSetting<String>('default_currency', 'USD');
    await repository.setSetting<String>('theme_mode', 'dark');
    await repository.setSetting<bool>('hide_balances', true);
    await repository.setSetting<int>('app_lock_timeout_minutes', 15);
    await repository.setSetting<bool>('notification_tracking_enabled', false);
    await database.close();

    database = AppDatabase(NativeDatabase(file));
    repository = DriftHisaabRepository(database);
    expect(await repository.getSetting<String>('default_currency'), 'USD');
    expect(await repository.getSetting<String>('theme_mode'), 'dark');
    expect(await repository.getSetting<bool>('hide_balances'), isTrue);
    expect(await repository.getSetting<int>('app_lock_timeout_minutes'), 15);
    expect(
      await repository.getSetting<bool>('notification_tracking_enabled'),
      false,
    );
    await database.close();
    database = AppDatabase.forTesting();
    repository = DriftHisaabRepository(database);
  });

  test(
    'income, expenses, and one-row transfers update balances correctly',
    () async {
      final cash = await repository.createAccount(
        const AccountInput(
          name: 'Cash',
          kind: 'cash',
          currencyCode: 'INR',
          openingBalanceMinor: 10000,
        ),
      );
      final bank = await repository.createAccount(
        const AccountInput(name: 'Bank', kind: 'bank', currencyCode: 'INR'),
      );
      await repository.createTransaction(
        entry(
          kind: LedgerKind.income,
          amount: 5000,
          accountId: cash.accountId,
          at: utc(2025, 1, 1),
        ),
      );
      await repository.createTransaction(
        entry(
          kind: LedgerKind.expense,
          amount: 1200,
          accountId: cash.accountId,
          at: utc(2025, 1, 2),
        ),
      );
      await repository.createTransaction(
        TransactionInput(
          kind: LedgerKind.transfer,
          amountMinor: 3000,
          currencyCode: 'INR',
          occurredAtUtc: utc(2025, 1, 3),
          localDateKey: '2025-01-03',
          status: TransactionStatus.successful,
          sourceAccountId: cash.accountId,
          destinationAccountId: bank.accountId,
          occurredLocalOffsetMinutes: 0,
        ),
      );
      final accounts = await repository.listAccounts();
      expect(
        accounts
            .singleWhere((account) => account.accountId == cash.accountId)
            .balanceMinor,
        10800,
      );
      expect(
        accounts
            .singleWhere((account) => account.accountId == bank.accountId)
            .balanceMinor,
        3000,
      );
      expect(
        (await repository.listTransactions(const TransactionFilter())).length,
        3,
      );
      await expectLater(
        repository.createTransaction(
          TransactionInput(
            kind: LedgerKind.transfer,
            amountMinor: 500,
            currencyCode: 'INR',
            occurredAtUtc: utc(2025, 1, 4),
            localDateKey: '2025-01-04',
            status: TransactionStatus.successful,
            sourceAccountId: cash.accountId,
            destinationAccountId: 'missing-account',
            occurredLocalOffsetMinutes: 0,
          ),
        ),
        throwsA(isA<RecordNotFoundException>()),
      );
      expect(
        (await repository.listTransactions(const TransactionFilter())).length,
        3,
      );
      final report = await repository.getReport(
        PeriodRange(
          startDate: DateTime(2025, 1, 1),
          endDate: DateTime(2025, 1, 31),
        ),
      );
      expect(report.incomeMinor, 5000);
      expect(report.expenseMinor, 1200);
    },
  );

  test(
    'account detail edits opening balance without replacing ledger effects',
    () async {
      final account = await repository.createAccount(
        const AccountInput(
          name: 'Cash',
          kind: 'cash',
          currencyCode: 'INR',
          openingBalanceMinor: 1000,
        ),
      );
      await repository.createTransaction(
        entry(
          kind: LedgerKind.income,
          amount: 500,
          accountId: account.accountId,
          at: utc(2025, 2, 1),
        ),
      );
      final detail = await repository.getAccount(account.accountId);
      expect(detail?.openingBalanceMinor, 1000);
      expect(detail?.balanceMinor, 1500);
      await repository.updateAccount(
        account.accountId,
        const AccountInput(
          name: 'Wallet',
          kind: 'wallet',
          currencyCode: 'INR',
          openingBalanceMinor: 2000,
        ),
      );
      final updated = await repository.getAccount(account.accountId);
      expect(updated?.name, 'Wallet');
      expect(updated?.kind, 'wallet');
      expect(updated?.openingBalanceMinor, 2000);
      expect(updated?.balanceMinor, 2500);
    },
  );

  test(
    'editing and deleting refresh ledger-derived balances and reports',
    () async {
      final account = await repository.createAccount(
        const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
      );
      final transaction = await repository.createTransaction(
        entry(
          kind: LedgerKind.expense,
          amount: 1000,
          accountId: account.accountId,
          at: utc(2025, 2, 1),
        ),
      );
      await repository.updateTransaction(
        transaction.id,
        entry(
          kind: LedgerKind.expense,
          amount: 2500,
          accountId: account.accountId,
          at: utc(2025, 2, 1),
        ),
      );
      expect((await repository.listAccounts()).single.balanceMinor, -2500);
      expect(
        (await repository.getReport(
          PeriodRange(
            startDate: DateTime(2025, 2, 1),
            endDate: DateTime(2025, 2, 28),
          ),
        )).expenseMinor,
        2500,
      );
      await repository.deleteTransaction(transaction.id);
      expect((await repository.listAccounts()).single.balanceMinor, 0);
      expect(
        (await repository.listTransactions(const TransactionFilter())),
        isEmpty,
      );
    },
  );

  test(
    'account streams emit when ledger writes change derived balances',
    () async {
      final account = await repository.createAccount(
        const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
      );
      final iterator = StreamIterator(repository.watchAccounts());
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.single.balanceMinor, 0);

      final transaction = await repository.createTransaction(
        entry(
          kind: LedgerKind.income,
          amount: 700,
          accountId: account.accountId,
          at: utc(2025, 2, 1),
        ),
      );
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.single.balanceMinor, 700);

      await repository.deleteTransaction(transaction.id);
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.single.balanceMinor, 0);
      await iterator.cancel();
    },
  );

  test(
    'candidate duplicate routes to review and confirmation is idempotent',
    () async {
      final account = await repository.createAccount(
        const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
      );
      await repository.createTransaction(
        entry(
          kind: LedgerKind.expense,
          amount: 2500,
          accountId: account.accountId,
          at: utc(2025, 3, 5),
          externalReference: 'statement-1',
        ),
      );
      final review = await repository.submitCandidate(
        candidate(
          accountId: account.accountId,
          amount: 2500,
          at: utc(2025, 3, 5, 13),
          externalReference: 'statement-1',
        ),
      );
      expect(review.state, CandidateState.duplicateReviewPending);
      expect(review.matches, hasLength(1));
      final confirmed = await repository.confirmCandidate(review.id);
      final confirmedAgain = await repository.confirmCandidate(review.id);
      expect(confirmed.id, confirmedAgain.id);
      expect(
        (await repository.listTransactions(const TransactionFilter())).length,
        2,
      );
    },
  );

  test(
    'marking an imported candidate duplicate links its transaction atomically',
    () async {
      final account = await repository.createAccount(
        const AccountInput(name: 'Bank', kind: 'bank', currencyCode: 'INR'),
      );
      final existing = await repository.createTransaction(
        entry(
          kind: LedgerKind.expense,
          amount: 1299,
          accountId: account.accountId,
          at: utc(2025, 7, 1, 10),
        ),
      );
      final temp = await Directory.systemTemp.createTemp('hisaab-duplicate-');
      final files = LocalFileServices(
        database: database,
        transactions: repository,
        candidates: repository,
        directoryProvider: () async => temp,
      );
      const csv =
          'kind,amount_minor,currency_code,occurred_at,occurred_local_offset_minutes,occurred_timezone_id,local_date_key,description\n'
          'expense,1299,INR,2025-07-01T10:00:00Z,0,UTC,2025-07-01,Groceries\n';
      final preview = await files.previewCsv(csv, accountId: account.accountId);
      final result = await files.commitCsvPreview(preview, <int>{
        preview.rows.single.rowNumber,
      });
      final candidateId = result.candidateIds.single;
      await repository.markCandidateDuplicate(
        candidateId,
        transactionId: existing.id,
      );
      final candidateRow = await (database.select(
        database.detectedTransactionCandidates,
      )..where((row) => row.id.equals(candidateId))).getSingle();
      final importRow = await (database.select(
        database.importRows,
      )..where((row) => row.candidateId.equals(candidateId))).getSingle();
      expect(candidateRow.candidateState, enumValue(CandidateState.ignored));
      expect(candidateRow.duplicateOfTransactionId, existing.id);
      expect(importRow.userDecision, 'rejected');
      expect(importRow.duplicateOfTransactionId, existing.id);

      final anotherCandidate = await repository.submitCandidate(
        candidate(
          accountId: account.accountId,
          amount: 999,
          at: utc(2025, 7, 2),
        ),
      );
      await expectLater(
        repository.markCandidateDuplicate(
          anotherCandidate.id,
          transactionId: 'missing',
        ),
        throwsA(isA<RecordNotFoundException>()),
      );
      expect(
        (await repository.listCandidates())
            .singleWhere((item) => item.id == anotherCandidate.id)
            .state,
        CandidateState.needsReview,
      );
      await temp.delete(recursive: true);
    },
  );

  test('candidate-to-candidate duplicate resolution is recorded', () async {
    final account = await repository.createAccount(
      const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
    );
    final first = await repository.submitCandidate(
      candidate(
        accountId: account.accountId,
        amount: 777,
        at: utc(2025, 8, 1, 9),
        externalReference: 'source-a',
      ),
    );
    final second = await repository.submitCandidate(
      candidate(
        accountId: account.accountId,
        amount: 778,
        at: utc(2025, 8, 2, 10),
        externalReference: 'source-b',
      ),
    );

    await repository.markCandidateDuplicateAgainstCandidate(
      first.id,
      duplicateOfCandidateId: second.id,
    );

    final rows = await (database.select(
      database.detectedTransactionCandidates,
    )..where((row) => row.id.equals(first.id))).get();
    expect(rows.single.candidateState, 'ignored');
    final links = await (database.select(
      database.candidateDuplicateLinks,
    )..where((row) => row.candidateId.equals(first.id))).get();
    expect(links.single.relatedCandidateId, second.id);
  });

  test('ignored candidate never affects balances or reports', () async {
    final account = await repository.createAccount(
      const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
    );
    final review = await repository.submitCandidate(
      candidate(
        accountId: account.accountId,
        amount: 2500,
        at: utc(2025, 4, 5),
      ),
    );
    await repository.ignoreCandidate(review.id);
    expect((await repository.listAccounts()).single.balanceMinor, 0);
    expect(
      (await repository.getReport(
        PeriodRange(
          startDate: DateTime(2025, 4, 1),
          endDate: DateTime(2025, 4, 30),
        ),
      )).expenseMinor,
      0,
    );
  });

  test(
    'unassigned notification candidates remain review-only until corrected',
    () async {
      final at = utc(2025, 4, 6);
      final review = await repository.submitCandidate(
        NormalizedCandidateInput(
          source: TransactionSource.notification,
          kind: LedgerKind.expense,
          amountMinor: 2400,
          currencyCode: 'INR',
          occurredAtUtc: at,
          localDateKey: '2025-04-06',
          status: TransactionStatus.pending,
          occurredLocalOffsetMinutes: 0,
        ),
      );
      expect(review.state, CandidateState.needsReview);
      await expectLater(
        repository.confirmCandidate(review.id),
        throwsA(isA<ValidationException>()),
      );
      expect(
        await repository.listTransactions(const TransactionFilter()),
        isEmpty,
      );
    },
  );

  test('reports preserve stored local date across month rollover', () async {
    final account = await repository.createAccount(
      const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
    );
    await repository.createTransaction(
      entry(
        kind: LedgerKind.expense,
        amount: 110,
        accountId: account.accountId,
        at: utc(2024, 12, 31, 23),
      ),
    );
    await repository.createTransaction(
      TransactionInput(
        kind: LedgerKind.expense,
        amountMinor: 220,
        currencyCode: 'INR',
        occurredAtUtc: utc(2024, 12, 31, 20),
        localDateKey: '2025-01-01',
        status: TransactionStatus.successful,
        accountId: account.accountId,
        occurredLocalOffsetMinutes: 330,
        occurredTimezoneId: 'Asia/Kolkata',
      ),
    );
    final december = await repository.getReport(
      PeriodRange(
        startDate: DateTime(2024, 12, 1),
        endDate: DateTime(2024, 12, 31),
      ),
    );
    final january = await repository.getReport(
      PeriodRange(
        startDate: DateTime(2025, 1, 1),
        endDate: DateTime(2025, 1, 31),
      ),
    );
    expect(december.expenseMinor, 110);
    expect(january.expenseMinor, 220);
  });

  test(
    'archived payment methods retain historical transaction references',
    () async {
      final account = await repository.createAccount(
        const AccountInput(name: 'Bank', kind: 'bank', currencyCode: 'INR'),
      );
      final methodId = await repository.createPaymentMethod(
        PaymentMethodInput(name: 'UPI', accountId: account.accountId),
      );
      final transaction = await repository.createTransaction(
        TransactionInput(
          kind: LedgerKind.expense,
          amountMinor: 500,
          currencyCode: 'INR',
          occurredAtUtc: utc(2025, 4, 1),
          localDateKey: '2025-04-01',
          status: TransactionStatus.successful,
          accountId: account.accountId,
          paymentMethodId: methodId,
          occurredLocalOffsetMinutes: 0,
        ),
      );
      await repository.archivePaymentMethod(methodId);
      expect((await repository.listPaymentMethods()), isEmpty);
      expect(
        (await repository.listPaymentMethods(includeArchived: true)).single.id,
        methodId,
      );
      expect(
        (await repository.getTransaction(transaction.id))?.paymentMethodId,
        methodId,
      );
    },
  );

  test(
    'allocation plan enforces 100 percent and derives target from income',
    () async {
      final account = await repository.createAccount(
        const AccountInput(name: 'Bank', kind: 'bank', currencyCode: 'INR'),
      );
      await repository.createTransaction(
        entry(
          kind: LedgerKind.income,
          amount: 100000,
          accountId: account.accountId,
          at: utc(2025, 5, 10),
        ),
      );
      await repository.createTransaction(
        entry(
          kind: LedgerKind.expense,
          amount: 20000,
          accountId: account.accountId,
          at: utc(2025, 5, 12),
          allocationGroup: AllocationGroup.needs,
        ),
      );
      await expectLater(
        repository.saveAllocationPlan(
          const AllocationPlanInput(
            planId: 'plan',
            periodType: BudgetPeriod.monthly,
            periodKey: '2025-05',
            incomeBaseMode: IncomeBaseMode.confirmedIncomeOnly,
            allocations: <AllocationInput>[
              AllocationInput(group: AllocationGroup.needs, percentage: 50),
              AllocationInput(group: AllocationGroup.wants, percentage: 30),
            ],
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
      await repository.saveAllocationPlan(
        const AllocationPlanInput(
          planId: 'plan',
          periodType: BudgetPeriod.monthly,
          periodKey: '2025-05',
          incomeBaseMode: IncomeBaseMode.confirmedIncomeOnly,
          allocations: <AllocationInput>[
            AllocationInput(group: AllocationGroup.needs, percentage: 50),
            AllocationInput(group: AllocationGroup.wants, percentage: 30),
            AllocationInput(group: AllocationGroup.savings, percentage: 20),
          ],
        ),
      );
      final budgets = await repository.listBudgets(
        periodType: BudgetPeriod.monthly,
        periodKey: '2025-05',
      );
      expect(budgets, hasLength(3));
      expect(
        await repository.getBudgetAllocationAmountMinor(budgets.first.id),
        50000,
      );
      final needs = budgets.singleWhere(
        (budget) => budget.allocationGroup == AllocationGroup.needs,
      );
      expect(await repository.getBudgetActualMinor(needs.id), 20000);
    },
  );

  test(
    'fixed budgets and savings goals can be updated without replacing history',
    () async {
      final categories = await repository.listCategories(
        kind: LedgerKind.expense,
      );
      final budgetId = await repository.createFixedBudget(
        BudgetInput(
          periodType: BudgetPeriod.monthly,
          periodKey: '2025-08',
          mode: BudgetMode.fixedAmount,
          currencyCode: 'INR',
          categoryId: categories.first.id,
          limitMinor: 10000,
        ),
      );
      await repository.updateFixedBudget(
        budgetId,
        BudgetInput(
          periodType: BudgetPeriod.monthly,
          periodKey: '2025-08',
          mode: BudgetMode.fixedAmount,
          currencyCode: 'INR',
          categoryId: categories.first.id,
          limitMinor: 20000,
          alertThresholdMinor: 15000,
        ),
      );
      final budget = (await repository.listBudgets(
        periodType: BudgetPeriod.monthly,
        periodKey: '2025-08',
      )).single;
      expect(budget.id, budgetId);
      expect(budget.limitMinor, 20000);
      expect(budget.alertThresholdMinor, 15000);

      final goalId = await repository.createSavingsGoal(
        const SavingsGoalInput(
          name: 'Trip',
          targetMinor: 50000,
          currencyCode: 'INR',
        ),
      );
      await repository.recordSavingsContribution(
        SavingsContributionInput(
          goalId: goalId,
          amountMinor: 1000,
          currencyCode: 'INR',
          occurredAt: utc(2025, 8, 1),
        ),
      );
      await repository.updateSavingsGoal(
        goalId,
        const SavingsGoalInput(
          name: 'Long trip',
          targetMinor: 75000,
          currencyCode: 'INR',
        ),
      );
      final goal = (await repository.listSavingsGoals()).single;
      expect(goal.name, 'Long trip');
      expect(goal.targetMinor, 75000);
      expect(goal.contributedMinor, 1000);
    },
  );

  test(
    'subcategories can be renamed while transaction references stay stable',
    () async {
      final category = (await repository.listCategories(
        kind: LedgerKind.expense,
      )).first;
      final subcategoryId = await repository.createSubcategory(
        categoryId: category.id,
        name: 'Produce',
      );
      final account = await repository.createAccount(
        const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
      );
      final transaction = await repository.createTransaction(
        TransactionInput(
          kind: LedgerKind.expense,
          amountMinor: 100,
          currencyCode: 'INR',
          occurredAtUtc: utc(2025, 9, 1),
          localDateKey: '2025-09-01',
          status: TransactionStatus.successful,
          accountId: account.accountId,
          categoryId: category.id,
          subcategoryId: subcategoryId,
          occurredLocalOffsetMinutes: 0,
        ),
      );
      await repository.updateSubcategory(subcategoryId, 'Fresh produce');
      expect(
        (await repository.listSubcategories(category.id)).single.name,
        'Fresh produce',
      );
      expect(
        (await repository.getTransaction(transaction.id))?.subcategoryId,
        subcategoryId,
      );
      await expectLater(
        repository.updateSubcategory(subcategoryId, '  '),
        throwsA(isA<ValidationException>()),
      );
    },
  );

  test('savings contributions do not create income', () async {
    final account = await repository.createAccount(
      const AccountInput(name: 'Bank', kind: 'bank', currencyCode: 'INR'),
    );
    final goalId = await repository.createSavingsGoal(
      const SavingsGoalInput(
        name: 'Emergency fund',
        targetMinor: 100000,
        currencyCode: 'INR',
      ),
    );
    await repository.recordSavingsContribution(
      SavingsContributionInput(
        goalId: goalId,
        amountMinor: 15000,
        currencyCode: 'INR',
        occurredAt: utc(2025, 6, 1),
      ),
    );
    final report = await repository.getReport(
      PeriodRange(
        startDate: DateTime(2025, 6, 1),
        endDate: DateTime(2025, 6, 30),
      ),
    );
    expect(report.incomeMinor, 0);
    expect(
      (await repository.listSavingsGoals()).single.contributedMinor,
      15000,
    );
    expect(
      (await repository.listAccounts()).single.accountId,
      account.accountId,
    );
  });

  test(
    'CSV preview is non-mutating and commit creates only candidates',
    () async {
      final account = await repository.createAccount(
        const AccountInput(name: 'Bank', kind: 'bank', currencyCode: 'INR'),
      );
      final temp = await Directory.systemTemp.createTemp('hisaab-test-');
      final files = LocalFileServices(
        database: database,
        transactions: repository,
        candidates: repository,
        directoryProvider: () async => temp,
      );
      const csv =
          'kind,amount_minor,currency_code,occurred_at,occurred_local_offset_minutes,occurred_timezone_id,local_date_key,description\n'
          'expense,1299,INR,2025-07-01T10:00:00Z,0,UTC,2025-07-01,Groceries\n';
      final preview = await files.previewCsv(csv, accountId: account.accountId);
      expect(preview.rows.single.isValid, isTrue);
      expect(await repository.listCandidates(), isEmpty);
      expect(
        await repository.listTransactions(const TransactionFilter()),
        isEmpty,
      );
      final result = await files.commitCsvPreview(preview, <int>{
        preview.rows.single.rowNumber,
      });
      expect(result.imported, 1);
      expect(await repository.listCandidates(), hasLength(1));
      expect(
        await repository.listTransactions(const TransactionFilter()),
        isEmpty,
      );
      await temp.delete(recursive: true);
    },
  );

  test('invalid backup is rejected without replacing local records', () async {
    final account = await repository.createAccount(
      const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
    );
    final temp = await Directory.systemTemp.createTemp('hisaab-backup-test-');
    final files = LocalFileServices(
      database: database,
      transactions: repository,
      candidates: repository,
      directoryProvider: () async => temp,
    );
    final invalid = await files.validateBackup('not a backup');
    expect(invalid.valid, isFalse);
    await expectLater(
      files.restoreBackup('not a backup', confirmed: true),
      throwsA(isA<InvalidBackupException>()),
    );
    expect(
      (await repository.listAccounts()).single.accountId,
      account.accountId,
    );
    await expectLater(
      files.restoreBackup('{}', confirmed: false),
      throwsA(isA<ValidationException>()),
    );
    await temp.delete(recursive: true);
  });

  test(
    'valid restore requires confirmation and restores the local snapshot',
    () async {
      final original = await repository.createAccount(
        const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
      );
      final temp = await Directory.systemTemp.createTemp(
        'hisaab-valid-backup-',
      );
      final files = LocalFileServices(
        database: database,
        transactions: repository,
        candidates: repository,
        directoryProvider: () async => temp,
      );
      final backup = await files.createBackup(label: 'before change');
      final contents = await File(backup.filePath).readAsString();
      expect((await files.validateBackup(contents)).valid, isTrue);
      await repository.createAccount(
        const AccountInput(
          name: 'New account',
          kind: 'bank',
          currencyCode: 'INR',
        ),
      );
      await expectLater(
        files.restoreBackup(contents, confirmed: false),
        throwsA(isA<ValidationException>()),
      );
      await files.restoreBackup(contents, confirmed: true);
      final restored = await repository.listAccounts();
      expect(restored, hasLength(1));
      expect(restored.single.accountId, original.accountId);
      await temp.delete(recursive: true);
    },
  );

  test('encrypted backup requires the correct password', () async {
    await repository.createAccount(
      const AccountInput(
        name: 'Encrypted cash',
        kind: 'cash',
        currencyCode: 'INR',
      ),
    );
    final temp = await Directory.systemTemp.createTemp(
      'hisaab-encrypted-backup-',
    );
    final files = LocalFileServices(
      database: database,
      transactions: repository,
      candidates: repository,
      directoryProvider: () async => temp,
    );
    final backup = await files.createBackup(
      label: 'encrypted test',
      password: 'strong-password',
    );
    expect(backup.encrypted, isTrue);
    final contents = await File(backup.filePath).readAsString();
    expect(contents, isNot(contains('Encrypted cash')));
    expect(
      (await files.validateBackup(contents, password: 'wrong-password')).valid,
      isFalse,
    );
    expect(
      (await files.validateBackup(contents, password: 'strong-password')).valid,
      isTrue,
    );
    await temp.delete(recursive: true);
  });

  test('denied tracking leaves manual transaction entry available', () async {
    final account = await repository.createAccount(
      const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
    );
    final bridge = CandidateOnlyTrackingBridge(
      candidates: repository,
      settings: repository,
    );
    await expectLater(
      bridge.submitNotificationCandidate(
        candidate(
          accountId: account.accountId,
          amount: 100,
          at: utc(2025, 8, 1),
        ),
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
    final service = LedgerApplicationService(repository);
    await service.createManualTransaction(
      entry(
        kind: LedgerKind.expense,
        amount: 100,
        accountId: account.accountId,
        at: utc(2025, 8, 1),
      ),
    );
    expect(
      (await repository.listTransactions(const TransactionFilter())),
      hasLength(1),
    );
  });

  test(
    'tracking adapter reflects granted, denied, and revoked access',
    () async {
      const channel = MethodChannel('com.hisaab.local/notifications');
      var status = 'granted';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'trackingAvailable') return true;
            if (call.method == 'permissionStatus') return status;
            return null;
          });
      final adapter = MethodChannelNotificationTrackingAdapter(
        channel: channel,
        isAndroid: true,
      );
      expect(
        await adapter.getPermissionState(),
        TrackingPermissionState.granted,
      );
      status = 'denied';
      expect(
        await adapter.getPermissionState(),
        TrackingPermissionState.denied,
      );
      status = 'denied';
      expect(
        await adapter.getPermissionState(),
        TrackingPermissionState.denied,
        reason: 'Revoked Android access is surfaced as denied on re-check.',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    },
  );

  test(
    'notification handoff decodes candidate metadata and acknowledges locally',
    () async {
      const channel = MethodChannel('com.hisaab.local/notifications');
      final acknowledgements = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'drainPendingCandidates') {
              return <Map<String, Object>>[
                <String, Object>{
                  'sourceApp': 'com.example.bank',
                  'amountMinor': 12345,
                  'currencyCode': 'INR',
                  'kind': 'expense',
                  'status': 'pending',
                  'occurredAt': '2025-10-12T10:00:00.000Z',
                  'occurredLocalOffsetMinutes': 330,
                  'occurredTimezoneId': 'Asia/Kolkata',
                  'localDateKey': '2025-10-12',
                  'externalReference': 'hash',
                  'confidence': 0.6,
                },
              ];
            }
            if (call.method == 'acknowledgePendingCandidates') {
              acknowledgements.addAll(
                ((call.arguments as Map)['externalReferences'] as List<Object?>)
                    .cast<String>(),
              );
            }
            return null;
          });
      final adapter = MethodChannelNotificationTrackingAdapter(
        channel: channel,
        isAndroid: true,
      );
      final candidates = await adapter.drainPendingCandidates();
      expect(candidates, hasLength(1));
      expect(candidates.single.source, TransactionSource.notification);
      expect(candidates.single.kind, LedgerKind.expense);
      expect(candidates.single.amountMinor, 12345);
      expect(candidates.single.status, TransactionStatus.pending);
      expect(candidates.single.description, isNull);
      expect(candidates.single.partyDetails, isNull);
      await adapter.acknowledgePendingCandidates(<String>{'hash'});
      expect(acknowledgements, <String>['hash']);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    },
  );
}
