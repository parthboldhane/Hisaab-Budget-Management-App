import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import 'csv_import_dialog.dart';
import 'transaction_form_screen.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _searchController = TextEditingController();
  TransactionFilter _filter = const TransactionFilter();
  String _kindValue = 'all';
  String _statusValue = 'all';
  String _sourceValue = 'all';
  String _accountValue = 'all';
  DateTime? _selectedDate;
  bool _oldestFirst = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transactions = ref.watch(transactionListProvider(_filter));
    final candidates = ref.watch(candidatesProvider);
    final accounts = ref.watch(accountsProvider);
    final categories = ref.watch(categoriesProvider((null, false)));

    return ListView(
      padding: const EdgeInsets.all(HisaabSpacing.page),
      children: <Widget>[
        const PageHeading(
          title: 'Transactions',
          description:
              'Search and review the confirmed activity in your local ledger.',
        ),
        const SizedBox(height: HisaabSpacing.lg),
        TextField(
          key: const Key('transaction-search-field'),
          controller: _searchController,
          decoration: InputDecoration(
            labelText: 'Search transactions',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      _searchController.clear();
                      _updateFilter(searchText: '');
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
            border: const OutlineInputBorder(),
          ),
          onChanged: (value) => _updateFilter(searchText: value),
          textInputAction: TextInputAction.search,
        ),
        const SizedBox(height: HisaabSpacing.md),
        Wrap(
          spacing: HisaabSpacing.sm,
          runSpacing: HisaabSpacing.sm,
          children: <Widget>[
            _FilterDropdown(
              key: const Key('transaction-kind-filter'),
              label: 'Type',
              value: _kindValue,
              values: const <(String, String)>[
                ('all', 'All types'),
                ('expense', 'Expense'),
                ('income', 'Income'),
                ('transfer', 'Transfer'),
              ],
              onChanged: (value) {
                _kindValue = value;
                _updateFilter();
              },
            ),
            _FilterDropdown(
              key: const Key('transaction-status-filter'),
              label: 'Status',
              value: _statusValue,
              values: const <(String, String)>[
                ('all', 'All statuses'),
                ('successful', 'Successful'),
                ('pending', 'Pending'),
                ('failed', 'Failed'),
                ('refunded', 'Refunded'),
                ('reversed', 'Reversed'),
              ],
              onChanged: (value) {
                _statusValue = value;
                _updateFilter();
              },
            ),
            _FilterDropdown(
              key: const Key('transaction-source-filter'),
              label: 'Source',
              value: _sourceValue,
              values: const <(String, String)>[
                ('all', 'All sources'),
                ('manual_entry', 'Manual'),
                ('notification', 'Notification'),
                ('sms', 'SMS'),
                ('import', 'Import'),
              ],
              onChanged: (value) {
                _sourceValue = value;
                _updateFilter();
              },
            ),
            accounts.when(
              loading: () => const SizedBox(
                width: 120,
                child: LoadingState(label: 'Loading accounts'),
              ),
              error: (error, stack) =>
                  const Text('Account filter unavailable.'),
              data: (items) => _FilterDropdown(
                key: const Key('transaction-account-filter'),
                label: 'Account',
                value: _accountValue,
                values: <(String, String)>[
                  const ('all', 'All accounts'),
                  for (final item in items) (item.accountId, item.name),
                ],
                onChanged: (value) {
                  _accountValue = value;
                  _updateFilter();
                },
              ),
            ),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                _selectedDate == null
                    ? 'Choose date'
                    : localDateKey(_selectedDate!),
              ),
            ),
            if (_selectedDate != null)
              IconButton(
                tooltip: 'Clear date filter',
                onPressed: () {
                  setState(() => _selectedDate = null);
                  _updateFilter();
                },
                icon: const Icon(Icons.event_busy_outlined),
              ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        Wrap(
          spacing: HisaabSpacing.sm,
          children: <Widget>[
            FilledButton.icon(
              onPressed: () => context.push('/transactions/new?kind=expense'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add transaction'),
            ),
            OutlinedButton.icon(
              onPressed: _importCsv,
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Import CSV'),
            ),
            OutlinedButton.icon(
              onPressed: _exportCsv,
              icon: const Icon(Icons.file_download_outlined),
              label: const Text('Export CSV'),
            ),
            IconButton(
              tooltip: _oldestFirst ? 'Sort newest first' : 'Sort oldest first',
              onPressed: () => setState(() => _oldestFirst = !_oldestFirst),
              icon: Icon(
                _oldestFirst
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.lg),
        candidates.when(
          loading: () => const LoadingState(label: 'Checking items for review'),
          error: (error, stack) => ErrorState(
            message: 'Review queue could not be loaded. $error',
            onRetry: () => ref.invalidate(candidatesProvider),
          ),
          data: (items) => items.isEmpty
              ? const SizedBox.shrink()
              : _CandidateQueue(
                  items: items,
                  onAction: () =>
                      ref.read(financeRevisionProvider.notifier).refresh(),
                ),
        ),
        const SizedBox(height: HisaabSpacing.lg),
        transactions.when(
          loading: () => const LoadingState(label: 'Loading transactions'),
          error: (error, stack) => ErrorState(
            message: 'Transactions could not be loaded. $error',
            onRetry: () => ref.invalidate(transactionListProvider(_filter)),
          ),
          data: (items) => _history(context, items, categories),
        ),
      ],
    );
  }

  Widget _history(
    BuildContext context,
    List<LedgerTransaction> items,
    AsyncValue<List<CategoryRecord>> categories,
  ) {
    if (items.isEmpty) {
      return EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No transactions found',
        message:
            _filter.searchText?.isNotEmpty == true ||
                _filter.startDate != null ||
                _filter.kind != null
            ? 'Try clearing a search or filter, or add a transaction.'
            : 'Confirmed income, expenses, and transfers will appear here after you record them.',
      );
    }
    final sorted = List<LedgerTransaction>.of(items)
      ..sort((left, right) {
        final compare = left.localDateKey.compareTo(right.localDateKey);
        return _oldestFirst ? compare : -compare;
      });
    final categoryNames = <String, String>{
      for (final category in categories.asData?.value ?? <CategoryRecord>[])
        category.id: category.name,
    };
    final groups = <String, List<LedgerTransaction>>{};
    for (final item in sorted) {
      groups
          .putIfAbsent(item.localDateKey, () => <LedgerTransaction>[])
          .add(item);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final entry in groups.entries) ...<Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: HisaabSpacing.sm),
            child: Text(
              _displayDate(entry.key),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Material(
            color: Theme.of(context).colorScheme.surface,
            shape: RoundedRectangleBorder(
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(HisaabSpacing.radius),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                for (
                  var index = 0;
                  index < entry.value.length;
                  index++
                ) ...<Widget>[
                  _TransactionRow(
                    transaction: entry.value[index],
                    categoryName:
                        categoryNames[entry.value[index].categoryId] ??
                        (entry.value[index].categoryId == null
                            ? null
                            : 'Archived category'),
                  ),
                  if (index != entry.value.length - 1)
                    const Divider(height: 1, indent: 64),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _displayDate(String key) {
    final date = DateTime.parse(key);
    return MaterialLocalizations.of(context).formatFullDate(date);
  }

  void _updateFilter({String? searchText}) {
    setState(() {
      _filter = TransactionFilter(
        searchText: searchText ?? _searchController.text,
        kind: _kindValue == 'all'
            ? null
            : enumFromValue(LedgerKind.values, _kindValue),
        status: _statusValue == 'all'
            ? null
            : enumFromValue(TransactionStatus.values, _statusValue),
        source: _sourceValue == 'all'
            ? null
            : enumFromValue(TransactionSource.values, _sourceValue),
        accountId: _accountValue == 'all' ? null : _accountValue,
        startDate: _selectedDate,
        endDate: _selectedDate,
      );
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final value = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (value == null || !mounted) return;
    setState(() => _selectedDate = value);
    _updateFilter();
  }

  Future<void> _importCsv() async {
    await showDialog<void>(
      context: context,
      builder: (context) => const CsvImportDialog(),
    );
  }

  Future<void> _exportCsv() async {
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final result = await services.csv.exportTransactions(_filter);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('CSV saved locally: ${result.fileName}'),
          duration: const Duration(seconds: 8),
        ),
      );
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Export created'),
          content: SelectableText(
            '${result.fileName}\n${result.filePath}\nSHA-256: ${result.sha256}',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } on BackendException catch (error) {
      if (mounted) showActionError(context, error);
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.transaction, this.categoryName});

  final LedgerTransaction transaction;
  final String? categoryName;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (label, icon, amountColor) = switch (transaction.kind) {
      LedgerKind.income => ('Income', Icons.add_circle_outline, colors.primary),
      LedgerKind.expense => (
        'Expense',
        Icons.remove_circle_outline,
        colors.error,
      ),
      LedgerKind.transfer => (
        'Transfer',
        Icons.swap_horiz_rounded,
        colors.secondary,
      ),
    };
    return Semantics(
      button: true,
      label:
          '$label, ${formatMoneyMinor(transaction.amountMinor, currencyCode: transaction.currencyCode)}, '
          '${_sourceLabel(transaction.source)}, ${_statusLabel(transaction.status)}',
      child: ListTile(
        key: Key('transaction-row-${transaction.id}'),
        minTileHeight: HisaabSpacing.minTouchTarget,
        leading: Icon(icon, color: amountColor),
        title: Text(
          transaction.description?.isNotEmpty == true
              ? transaction.description!
              : categoryName ?? label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${categoryName == null ? '' : '$categoryName · '}${_sourceLabel(transaction.source)} · ${_statusLabel(transaction.status)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(
          '${transaction.kind == LedgerKind.expense
              ? '−'
              : transaction.kind == LedgerKind.income
              ? '+'
              : ''}'
          '${formatMoneyMinor(transaction.amountMinor, currencyCode: transaction.currencyCode)}',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: amountColor,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        onTap: () => context.push('/transactions/${transaction.id}'),
      ),
    );
  }
}

class _CandidateQueue extends StatelessWidget {
  const _CandidateQueue({required this.items, required this.onAction});

  final List<CandidateReviewItem> items;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Transactions awaiting review',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: HisaabSpacing.sm),
        for (final item in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(HisaabSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${item.input.kind.name} · '
                    '${formatMoneyMinor(item.input.amountMinor, currencyCode: item.input.currencyCode)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: HisaabSpacing.xs),
                  Text(
                    '${item.input.source.name} · ${_statusLabel(item.input.status)} · '
                    '${item.input.localDateKey} · ${item.state.name}',
                  ),
                  if (item.input.description?.isNotEmpty == true)
                    Text(item.input.description!),
                  if (item.matches.isNotEmpty)
                    Text(
                      '${item.matches.length} possible match(es); review before confirming.',
                    ),
                  const SizedBox(height: HisaabSpacing.sm),
                  Wrap(
                    spacing: HisaabSpacing.sm,
                    runSpacing: HisaabSpacing.sm,
                    children: <Widget>[
                      FilledButton(
                        key: Key('candidate-confirm-${item.id}'),
                        onPressed: () => _confirm(context, item),
                        child: const Text('Confirm'),
                      ),
                      OutlinedButton(
                        key: Key('candidate-edit-${item.id}'),
                        onPressed: () => Navigator.of(context)
                            .push<void>(
                              MaterialPageRoute<void>(
                                fullscreenDialog: true,
                                builder: (context) =>
                                    TransactionFormScreen(candidate: item),
                              ),
                            )
                            .then((_) => onAction()),
                        child: const Text('Edit then confirm'),
                      ),
                      TextButton(
                        key: Key('candidate-ignore-${item.id}'),
                        onPressed: () => _ignore(context, item),
                        child: const Text('Ignore'),
                      ),
                      OutlinedButton(
                        key: Key('candidate-duplicate-${item.id}'),
                        onPressed: () => _markDuplicate(context, item),
                        child: const Text('Mark duplicate'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _confirm(BuildContext context, CandidateReviewItem item) async {
    final confirmed = await confirmAction(
      context,
      title: 'Confirm candidate?',
      message: 'This will create one confirmed transaction from the candidate. Verify the amount, date, and account first.',
      confirmLabel: 'Confirm',
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ProviderScope.containerOf(context)
          .read(hisaabServicesProvider.future);
      await services.candidates.confirmCandidate(item.id);
      onAction();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Candidate confirmed.')));
      }
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _ignore(BuildContext context, CandidateReviewItem item) async {
    final confirmed = await confirmAction(
      context,
      title: 'Ignore this candidate?',
      message: 'Ignored candidates never affect balances or reports.',
      confirmLabel: 'Ignore',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ProviderScope.containerOf(context)
          .read(hisaabServicesProvider.future);
      await services.candidates.ignoreCandidate(item.id);
      onAction();
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Candidate ignored.')));
      }
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _markDuplicate(
    BuildContext context,
    CandidateReviewItem item,
  ) async {
    try {
      final services = await ProviderScope.containerOf(context)
          .read(hisaabServicesProvider.future);
      final transactions = await services.transactions.listTransactions(
        const TransactionFilter(),
        page: const PageRequest(limit: 1000),
      );
      final candidates = await services.candidates.listCandidates(
        states: const <CandidateState>{
          CandidateState.needsReview,
          CandidateState.duplicateReviewPending,
        },
      );
      if (!context.mounted) return;
      if (transactions.isEmpty &&
          candidates.where((candidate) => candidate.id != item.id).isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'There are no confirmed transactions or candidates to link.',
            ),
          ),
        );
        return;
      }
      final selection = await showDialog<(String, bool)>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Select the matching record'),
          content: SizedBox(
            width: 520,
            height: 420,
            child: ListView.builder(
              itemCount:
                  transactions.length +
                  candidates
                      .where((candidate) => candidate.id != item.id)
                      .length,
              itemBuilder: (context, index) {
                if (index < transactions.length) {
                  final transaction = transactions[index];
                  final matches = item.matches.any(
                    (match) =>
                        match.relatedType == 'transaction' &&
                        match.relatedId == transaction.id,
                  );
                  return ListTile(
                    leading: Icon(
                      matches
                          ? Icons.link_rounded
                          : Icons.receipt_long_outlined,
                    ),
                    title: Text(
                      '${transaction.kind.name} · '
                      '${formatMoneyMinor(transaction.amountMinor, currencyCode: transaction.currencyCode)}',
                    ),
                    subtitle: Text(
                      '${transaction.localDateKey} · '
                      '${transaction.description ?? transaction.source.name}',
                    ),
                    onTap: () =>
                        Navigator.pop(dialogContext, (transaction.id, false)),
                  );
                }
                final candidate = candidates
                    .where((candidate) => candidate.id != item.id)
                    .elementAt(index - transactions.length);
                return ListTile(
                  leading: const Icon(Icons.copy_all_outlined),
                  title: Text(
                    'Candidate · '
                    '${formatMoneyMinor(candidate.input.amountMinor, currencyCode: candidate.input.currencyCode)}',
                  ),
                  subtitle: Text(
                    '${candidate.input.localDateKey} · ${candidate.input.description ?? candidate.input.source.name}',
                  ),
                  onTap: () =>
                      Navigator.pop(dialogContext, (candidate.id, true)),
                );
              },
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
      if (selection == null || !context.mounted) return;
      final confirmed = await confirmAction(
        context,
        title: 'Mark candidate as duplicate?',
        message: 'The candidate will be ignored and linked to the selected record. It will not affect balances or reports.',
        confirmLabel: 'Mark duplicate',
      );
      if (!confirmed || !context.mounted) return;
      if (selection.$2) {
        await services.candidates.markCandidateDuplicateAgainstCandidate(
          item.id,
          duplicateOfCandidateId: selection.$1,
        );
      } else {
        await services.candidates.markCandidateDuplicate(
          item.id,
          transactionId: selection.$1,
        );
      }
      onAction();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Candidate marked as duplicate.')),
        );
      }
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
    super.key,
  });

  final String label;
  final String value;
  final List<(String, String)> values;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final known = values.any((entry) => entry.$1 == value);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 140, maxWidth: 220),
      child: DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: known ? value : values.first.$1,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        items: values
            .map(
              (entry) => DropdownMenuItem<String>(
                value: entry.$1,
                child: Text(entry.$2, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(growable: false),
        onChanged: (value) {
          if (value != null) onChanged(value);
        },
      ),
    );
  }
}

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
