import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/app/app.dart';
import 'package:hisaab/core/data/app_database.dart';
import 'package:hisaab/core/data/backend_providers.dart';
import 'package:hisaab/core/data/drift_hisaab_repository.dart';
import 'package:hisaab/core/domain/ledger_models.dart';
import 'package:hisaab/core/widgets/app_bottom_navigation.dart';
import 'package:hisaab/features/shared/presentation/finance_providers.dart';
import 'package:hisaab/features/transactions/presentation/transaction_form_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  testWidgets('manual income, expense, and transfer save through the UI', (
    tester,
  ) async {
    final fixture = await _pumpApp(tester, seedAccounts: true);

    await _openQuickAdd(tester, 'expense');
    await tester.enterText(
      find.byKey(const Key('transaction-amount-field')),
      '12.34',
    );
    await _selectAccount(tester, 'account-picker-Account', 'Cash · INR');
    await _saveForm(tester);

    await _openQuickAdd(tester, 'income');
    await tester.enterText(
      find.byKey(const Key('transaction-amount-field')),
      '500.00',
    );
    await _selectAccount(tester, 'account-picker-Account', 'Cash · INR');
    await _saveForm(tester);

    await _openQuickAdd(tester, 'transfer');
    await tester.enterText(
      find.byKey(const Key('transaction-amount-field')),
      '25.00',
    );
    await _selectAccount(tester, 'account-picker-From account', 'Cash · INR');
    await _selectAccount(tester, 'account-picker-To account', 'Bank · INR');
    await _saveForm(tester);

    final records = await fixture.repository.listTransactions(
      const TransactionFilter(),
    );
    expect(records, hasLength(3));
    expect(records.map((record) => record.kind).toSet(), <LedgerKind>{
      LedgerKind.expense,
      LedgerKind.income,
      LedgerKind.transfer,
    });
    expect(
      records
          .singleWhere((record) => record.kind == LedgerKind.transfer)
          .sourceAccountId,
      isNotNull,
    );
  });

  testWidgets(
    'default currency persists and is used by new accounts and transactions',
    (tester) async {
      final fixture = await _pumpApp(tester, seedAccounts: false);
      await _selectDestination(tester, 'Profile');
      final currencySelector = find.byKey(
        const Key('default-currency-selector'),
      );
      await _scrollUntilFound(tester, currencySelector);
      await tester.ensureVisible(currencySelector);
      await tester.tap(currencySelector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('USD').last);
      await tester.pumpAndSettle();
      expect(
        await fixture.repository.getSetting<String>('default_currency'),
        'USD',
      );

      await _selectDestination(tester, 'Home');
      await _openQuickAdd(tester, 'expense');
      final createAccount = find.text('Create an account to continue');
      await tester.ensureVisible(createAccount);
      await tester.tap(createAccount);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'USD wallet');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      final account = (await fixture.repository.listAccounts()).single;
      expect(account.currencyCode, 'USD');
      await _selectAccount(
        tester,
        'account-picker-Account',
        'USD wallet · USD',
      );
      await tester.enterText(
        find.byKey(const Key('transaction-amount-field')),
        '12.34',
      );
      await _saveForm(tester);

      final transactions = await fixture.repository.listTransactions(
        const TransactionFilter(),
      );
      expect(transactions.single.currencyCode, 'USD');
      expect(transactions.single.amountMinor, 1234);
    },
  );

  testWidgets('transaction form shows validation for same-account transfer', (
    tester,
  ) async {
    await _pumpApp(tester, seedAccounts: false);
    final services = await _container(tester)
        .read(hisaabServicesProvider.future);
    await services.accounts.createAccount(
      const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
    );
    _container(tester).read(financeRevisionProvider.notifier).refresh();
    await tester.pumpAndSettle();

    await _openQuickAdd(tester, 'transfer');
    await tester.enterText(
      find.byKey(const Key('transaction-amount-field')),
      '10.00',
    );
    await _selectAccount(tester, 'account-picker-From account', 'Cash · INR');
    await _selectAccount(tester, 'account-picker-To account', 'Cash · INR');
    await _saveForm(tester);

    expect(
      find.text('A transfer must use two different accounts.'),
      findsOneWidget,
    );
    expect(
      await services.transactions.listTransactions(const TransactionFilter()),
      isEmpty,
    );
  });

  testWidgets('transaction edit and explicit delete update local ledger', (
    tester,
  ) async {
    final fixture = await _pumpApp(tester, seedAccounts: true);
    final cash = (await fixture.repository.listAccounts()).first;
    final now = DateTime.now();
    final tx = await fixture.repository.createTransaction(
      TransactionInput(
        kind: LedgerKind.expense,
        amountMinor: 1250,
        currencyCode: 'INR',
        occurredAtUtc: now.toUtc(),
        localDateKey: _dateKey(now),
        status: TransactionStatus.successful,
        accountId: cash.accountId,
        description: 'Lunch',
        occurredLocalOffsetMinutes: now.timeZoneOffset.inMinutes,
      ),
    );
    _container(tester).read(financeRevisionProvider.notifier).refresh();
    await tester.pumpAndSettle();

    await _selectDestination(tester, 'Transactions');
    final transactionRow = find.byKey(Key('transaction-row-${tx.id}'));
    await tester.ensureVisible(transactionRow);
    await tester.pumpAndSettle();
    await tester.tap(transactionRow);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('transaction-amount-field')),
      '22.50',
    );
    await _saveForm(tester);
    expect((await fixture.repository.getTransaction(tx.id))?.amountMinor, 2250);

    await tester.ensureVisible(find.byTooltip('Delete transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete transaction'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    await tester.pumpAndSettle();
    expect(await fixture.repository.getTransaction(tx.id), isNotNull);
    expect(
      await fixture.repository.listTransactions(const TransactionFilter()),
      isEmpty,
    );
  });

  testWidgets('candidate confirm and ignore are explicit review actions', (
    tester,
  ) async {
    final fixture = await _pumpApp(tester, seedAccounts: true);
    final cash = (await fixture.repository.listAccounts()).first;
    final now = DateTime.now().toUtc();
    final ignoredAt = now.subtract(const Duration(hours: 1));
    final editedAt = now.subtract(const Duration(minutes: 30));
    final confirmedCandidate = await fixture.repository.submitCandidate(
      NormalizedCandidateInput(
        source: TransactionSource.notification,
        kind: LedgerKind.expense,
        amountMinor: 700,
        currencyCode: 'INR',
        occurredAtUtc: now,
        localDateKey: _dateKey(now.toLocal()),
        status: TransactionStatus.successful,
        accountId: cash.accountId,
        description: 'Coffee',
        occurredLocalOffsetMinutes: now.toLocal().timeZoneOffset.inMinutes,
      ),
    );
    final ignoredCandidate = await fixture.repository.submitCandidate(
      NormalizedCandidateInput(
        source: TransactionSource.import,
        kind: LedgerKind.expense,
        amountMinor: 900,
        currencyCode: 'INR',
        occurredAtUtc: ignoredAt,
        localDateKey: _dateKey(ignoredAt.toLocal()),
        status: TransactionStatus.successful,
        accountId: cash.accountId,
        description: 'Ignored item',
        occurredLocalOffsetMinutes: ignoredAt
            .toLocal()
            .timeZoneOffset
            .inMinutes,
      ),
    );
    final editedCandidate = await fixture.repository.submitCandidate(
      NormalizedCandidateInput(
        source: TransactionSource.import,
        kind: LedgerKind.expense,
        amountMinor: 1100,
        currencyCode: 'INR',
        occurredAtUtc: editedAt,
        localDateKey: _dateKey(editedAt.toLocal()),
        status: TransactionStatus.successful,
        accountId: cash.accountId,
        description: 'Taxi fare',
        occurredLocalOffsetMinutes: editedAt.toLocal().timeZoneOffset.inMinutes,
      ),
    );
    _container(tester).read(financeRevisionProvider.notifier).refresh();
    await tester.pumpAndSettle();
    await _selectDestination(tester, 'Transactions');

    final confirmButton = find.byKey(
      Key('candidate-confirm-${confirmedCandidate.id}'),
    );
    await _scrollUntilFound(tester, confirmButton);
    await tester.ensureVisible(confirmButton);
    await tester.pumpAndSettle();
    await tester.tap(confirmButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Confirm'),
      ),
    );
    await tester.pumpAndSettle();

    final ignoreButton = find.byKey(
      Key('candidate-ignore-${ignoredCandidate.id}'),
    );
    await _scrollUntilFound(tester, ignoreButton);
    await tester.ensureVisible(ignoreButton);
    await tester.pumpAndSettle();
    await tester.tap(ignoreButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Ignore'),
      ),
    );
    await tester.pumpAndSettle();

    final editButton = find.byKey(Key('candidate-edit-${editedCandidate.id}'));
    await _scrollUntilFound(tester, editButton);
    await tester.ensureVisible(editButton);
    await tester.pumpAndSettle();
    await tester.tap(editButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('transaction-amount-field')),
      '8.50',
    );
    await _saveForm(tester);

    final transactions = await fixture.repository.listTransactions(
      const TransactionFilter(),
    );
    expect(transactions, hasLength(2));
    expect(transactions.any((record) => record.amountMinor == 850), isTrue);
    final candidates = await fixture.repository.listCandidates();
    expect(
      candidates.singleWhere((item) => item.id == ignoredCandidate.id).state,
      CandidateState.ignored,
    );
    expect(
      candidates.singleWhere((item) => item.id == editedCandidate.id).state,
      CandidateState.confirmed,
    );
  });

  testWidgets('budget plan and savings contribution are saved from the UI', (
    tester,
  ) async {
    final fixture = await _pumpApp(tester, seedAccounts: true);
    await _selectDestination(tester, 'Budgets');

    await tester.tap(find.text('Add category budget'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget-category-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groceries').last);
    await tester.enterText(
      find.byKey(const Key('budget-limit-field')),
      '200.00',
    );
    await tester.tap(find.text('Save budget'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Groceries'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('budget-limit-field')),
      '250.00',
    );
    await tester.tap(find.text('Update budget'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Allocation plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save plan'));
    await tester.pumpAndSettle();

    final createGoalButton = find.byKey(const Key('create-savings-goal'));
    await _scrollUntilFound(tester, createGoalButton);
    await tester.ensureVisible(createGoalButton);
    await tester.pumpAndSettle();
    await tester.tap(createGoalButton);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byKey(const Key('savings-goal-name-field')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('savings-goal-name-field')),
      'Emergency fund',
    );
    await tester.enterText(
      find.byKey(const Key('savings-goal-target-field')),
      '1000.00',
    );
    await tester.tap(find.text('Create goal'));
    await tester.pumpAndSettle();
    final contributionButton = find.byTooltip('Record contribution');
    await _scrollUntilFound(tester, contributionButton);
    await tester.ensureVisible(contributionButton);
    await tester.pumpAndSettle();
    await tester.tap(contributionButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('savings-contribution-amount-field')),
      '50.00',
    );
    await tester.tap(find.text('Record contribution'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit savings goal'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('savings-goal-name-field')),
      'Emergency reserve',
    );
    await tester.enterText(
      find.byKey(const Key('savings-goal-target-field')),
      '1200.00',
    );
    await tester.tap(find.text('Update goal'));
    await tester.pumpAndSettle();

    final budgetRecords = await fixture.repository.listBudgets(
      periodType: BudgetPeriod.monthly,
      periodKey: _monthKey(DateTime.now()),
    );
    expect(budgetRecords, hasLength(4));
    expect(
      budgetRecords
          .singleWhere((budget) => budget.mode == BudgetMode.fixedAmount)
          .limitMinor,
      25000,
    );
    final goal = (await fixture.repository.listSavingsGoals()).single;
    expect(goal.name, 'Emergency reserve');
    expect(goal.targetMinor, 120000);
    expect(goal.contributedMinor, 5000);
  });

  testWidgets('CSV preview does not write until the user commits', (
    tester,
  ) async {
    FilePicker.platform = _MemoryFilePicker(
      Uint8List.fromList(
        utf8.encode(
          'kind,amount_minor,currency_code,occurred_at,occurred_local_offset_minutes,local_date_key\n'
          'expense,1299,INR,2026-10-12T10:00:00Z,0,2026-10-12',
        ),
      ),
    );
    final fixture = await _pumpApp(tester, seedAccounts: true);
    await _selectDestination(tester, 'Transactions');
    await tester.tap(find.text('Import CSV'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash · INR').last);
    await tester.ensureVisible(find.byKey(const Key('csv-import-contents')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('csv-import-contents')));
    await tester.pumpAndSettle();
    expect(find.text('Selected: statement.csv'), findsOneWidget);
    await tester.tap(find.byKey(const Key('csv-preview-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 row(s)'), findsOneWidget);
    expect(
      await fixture.repository.listTransactions(const TransactionFilter()),
      isEmpty,
    );
    expect(await fixture.repository.listCandidates(), isEmpty);

    await tester.tap(find.byKey(const Key('csv-commit-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Import'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      await fixture.repository.listTransactions(const TransactionFilter()),
      isEmpty,
    );
    expect(await fixture.repository.listCandidates(), hasLength(1));
  });

  testWidgets('permission denial leaves manual entry available', (
    tester,
  ) async {
    final database = AppDatabase.forTesting();
    final repository = DriftHisaabRepository(database);
    await repository.createAccount(
      const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
    );
    final container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => database),
        notificationPermissionProvider.overrideWith(
          (ref) async => TrackingPermissionState.denied,
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const HisaabApp()),
    );
    await tester.pumpAndSettle();
    await _selectDestination(tester, 'Profile');
    await _scrollUntilFound(
      tester,
      find.byKey(const Key('notification-permission-state')),
    );
    expect(
      await container.read(notificationPermissionProvider.future),
      TrackingPermissionState.denied,
    );
    final deniedMessage = find.descendant(
      of: find.byKey(const Key('notification-permission-state')),
      matching: find.textContaining('Access denied.'),
    );
    await tester.ensureVisible(deniedMessage);
    expect(deniedMessage, findsOneWidget);
    expect(find.byKey(const Key('quick-add-button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('quick-add-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-add-expense')), findsOneWidget);
  });

  testWidgets('notification access refreshes when Android settings resumes', (
    tester,
  ) async {
    final database = AppDatabase.forTesting();
    var permissionChecks = 0;
    final container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => database),
        notificationPermissionProvider.overrideWith((ref) async {
          permissionChecks++;
          return permissionChecks == 1
              ? TrackingPermissionState.denied
              : TrackingPermissionState.granted;
        }),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const HisaabApp()),
    );
    await tester.pumpAndSettle();
    await _selectDestination(tester, 'Profile');
    expect(permissionChecks, 1);
    final openSettings = find.text('Open Android notification settings');
    await _scrollUntilFound(tester, openSettings);
    await tester.ensureVisible(openSettings);
    await tester.pumpAndSettle();
    expect(openSettings, findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(permissionChecks, 2);
    final sourceApps = find.byKey(const Key('notification-source-apps'));
    await _scrollUntilFound(tester, sourceApps);
    await tester.ensureVisible(sourceApps);
    await tester.pumpAndSettle();
    expect(sourceApps, findsOneWidget);
    expect(
      find.text('Android access granted. Tracking is opt-in and local.'),
      findsOneWidget,
    );
  });

  testWidgets('empty and error states are shown without fabricated records', (
    tester,
  ) async {
    final fixture = await _pumpApp(tester, seedAccounts: false);
    await _selectDestination(tester, 'Transactions');
    expect(find.text('No transactions found'), findsOneWidget);
    expect(
      await fixture.repository.listTransactions(const TransactionFilter()),
      isEmpty,
    );

    final failureContainer = ProviderContainer(
      overrides: [
        hisaabServicesProvider.overrideWith(
          (ref) async => throw StateError('local database unavailable'),
        ),
      ],
    );
    addTearDown(failureContainer.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: failureContainer,
        child: const HisaabApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Your local settings could not be loaded.'),
      findsOneWidget,
    );
  });

  testWidgets('overview shows a loading state while the local database opens', (
    tester,
  ) async {
    final database = AppDatabase.forTesting();
    final databaseReady = Completer<AppDatabase>();
    final container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) => databaseReady.future),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const HisaabApp()),
    );
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Opening your local ledger...'), findsOneWidget);

    databaseReady.complete(database);
    await tester.pumpAndSettle();
    expect(find.text('Opening your local ledger...'), findsNothing);
  });

  testWidgets('candidate can be explicitly linked as a duplicate', (
    tester,
  ) async {
    final fixture = await _pumpApp(tester, seedAccounts: true);
    final cash = (await fixture.repository.listAccounts()).first;
    final now = DateTime.now().toUtc();
    final transaction = await fixture.repository.createTransaction(
      TransactionInput(
        kind: LedgerKind.expense,
        amountMinor: 1200,
        currencyCode: 'INR',
        occurredAtUtc: now,
        localDateKey: _dateKey(now.toLocal()),
        status: TransactionStatus.successful,
        accountId: cash.accountId,
        occurredLocalOffsetMinutes: now.toLocal().timeZoneOffset.inMinutes,
      ),
    );
    final candidate = await fixture.repository.submitCandidate(
      NormalizedCandidateInput(
        source: TransactionSource.import,
        kind: LedgerKind.expense,
        amountMinor: 1200,
        currencyCode: 'INR',
        occurredAtUtc: now,
        localDateKey: _dateKey(now.toLocal()),
        status: TransactionStatus.successful,
        accountId: cash.accountId,
        occurredLocalOffsetMinutes: now.toLocal().timeZoneOffset.inMinutes,
      ),
    );
    _container(tester).read(financeRevisionProvider.notifier).refresh();
    await tester.pumpAndSettle();
    await _selectDestination(tester, 'Transactions');

    final duplicateButton = find.byKey(
      Key('candidate-duplicate-${candidate.id}'),
    );
    await _scrollUntilFound(tester, duplicateButton);
    await tester.ensureVisible(duplicateButton);
    await tester.pumpAndSettle();
    await tester.tap(duplicateButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('₹12.00'),
          )
          .last,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Mark duplicate'),
      ),
    );
    await tester.pumpAndSettle();

    final row = await (fixture.database.select(
      fixture.database.detectedTransactionCandidates,
    )..where((item) => item.id.equals(candidate.id))).getSingle();
    expect(row.candidateState, 'ignored');
    expect(row.duplicateOfTransactionId, transaction.id);
  });

  testWidgets(
    'backup restore picks a local file and still requires confirmation',
    (tester) async {
      final fixture = await _pumpApp(tester, seedAccounts: true);
      const tableNames = <String>[
        'accounts',
        'categories',
        'subcategories',
        'payment_methods',
        'transactions',
        'budgets',
        'savings_goals',
        'savings_contributions',
        'recurring_plans',
        'detected_transaction_candidates',
        'candidate_duplicate_links',
        'candidate_fingerprints',
        'import_batches',
        'import_rows',
        'user_settings',
        'local_backup_metadata',
      ];
      final tables = <String, Object?>{
        for (final name in tableNames)
          name:
              (await fixture.database
                      .customSelect('SELECT * FROM "$name"')
                      .get())
                  .map((row) => row.data)
                  .toList(growable: false),
      };
      final payload = <String, Object?>{
        'formatVersion': 1,
        'schemaVersion': fixture.database.schemaVersion,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'tables': tables,
      };
      final digest = sha256
          .convert(utf8.encode(jsonEncode(payload)))
          .toString();
      final backupBytes = Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, Object>{
            'payload': payload,
            'sha256': digest,
            'checksumAlgorithm': 'SHA-256',
          }),
        ),
      );
      FilePicker.platform = _MemoryFilePicker(
        backupBytes,
        fileName: 'hisaab-backup.json',
      );
      await _selectDestination(tester, 'Profile');
      final restoreAction = find.text('Restore local backup');
      await _scrollUntilFound(tester, restoreAction);
      await tester.ensureVisible(restoreAction);
      await tester.pumpAndSettle();
      await tester.tap(restoreAction);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace local data'));
      await tester.pumpAndSettle();
      expect(await fixture.repository.listAccounts(), hasLength(2));
      expect(find.text('Local backup restored.'), findsOneWidget);
    },
  );

  testWidgets('account and subcategory edits are available in Profile', (
    tester,
  ) async {
    final fixture = await _pumpApp(tester, seedAccounts: true);
    await _selectDestination(tester, 'Profile');
    final accountsAction = find.text('Accounts').last;
    await tester.ensureVisible(accountsAction);
    await tester.tap(accountsAction);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Cash'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Wallet');
    await tester.enterText(find.byType(TextField).at(1), 'wallet');
    await tester.enterText(find.byType(TextField).at(2), '25.00');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await fixture.repository.listAccounts()).first.name, 'Wallet');
    expect(
      (await fixture.repository.listAccounts()).first.openingBalanceMinor,
      2500,
    );
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();

    final categoriesAction = find.text('Categories and subcategories');
    await tester.ensureVisible(categoriesAction);
    await tester.tap(categoriesAction);
    await tester.pumpAndSettle();
    final foodCategoryTile = find.ancestor(
      of: find.text('Groceries').last,
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(
        of: foodCategoryTile,
        matching: find.byTooltip('Manage subcategories'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Produce');
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Produce'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Fresh produce');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    final categories = await fixture.repository.listCategories(
      kind: LedgerKind.expense,
    );
    final foodCategory = categories.singleWhere(
      (category) => category.name == 'Groceries',
    );
    final subcategories = await fixture.repository.listSubcategories(
      foodCategory.id,
    );
    expect(subcategories.single.name, 'Fresh produce');
  });
}

class _MemoryFilePicker extends FilePicker {
  _MemoryFilePicker(this.contents, {this.fileName = 'statement.csv'});

  final Uint8List contents;
  final String fileName;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult(<PlatformFile>[
    PlatformFile(
      name: fileName,
      size: contents.length,
      readStream: Stream<List<int>>.value(contents),
    ),
  ]);
}

class _Fixture {
  const _Fixture({required this.database, required this.repository});

  final AppDatabase database;
  final DriftHisaabRepository repository;
}

Future<_Fixture> _pumpApp(
  WidgetTester tester, {
  required bool seedAccounts,
}) async {
  final database = AppDatabase.forTesting();
  final repository = DriftHisaabRepository(database);
  if (seedAccounts) {
    await repository.createAccount(
      const AccountInput(name: 'Cash', kind: 'cash', currencyCode: 'INR'),
    );
    await repository.createAccount(
      const AccountInput(name: 'Bank', kind: 'bank', currencyCode: 'INR'),
    );
  }
  final container = ProviderContainer(
    overrides: [localDatabaseProvider.overrideWith((ref) async => database)],
  );
  addTearDown(() async {
    container.dispose();
    await database.close();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const HisaabApp()),
  );
  await tester.pumpAndSettle();
  return _Fixture(database: database, repository: repository);
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(HisaabApp)));

Future<void> _openQuickAdd(WidgetTester tester, String kind) async {
  await tester.tap(find.byKey(const Key('quick-add-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('quick-add-$kind')));
  await tester.pumpAndSettle();
  expect(find.byType(TransactionFormScreen), findsOneWidget);
}

Future<void> _selectAccount(
  WidgetTester tester,
  String key,
  String label,
) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _saveForm(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('save-transaction-button')));
  await tester.tap(find.byKey(const Key('save-transaction-button')));
  await tester.pumpAndSettle();
}

Future<void> _selectDestination(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(AppBottomNavigation.navigationKey),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollUntilFound(WidgetTester tester, Finder target) async {
  for (var attempt = 0; attempt < 8 && target.evaluate().isEmpty; attempt++) {
    final lists = find.byType(ListView);
    expect(lists, findsWidgets);
    await tester.drag(lists.last, const Offset(0, -450));
    await tester.pumpAndSettle();
  }
  expect(target, findsOneWidget);
}

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _monthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';
