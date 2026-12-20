import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/backend_providers.dart';
import '../../../core/design/hisaab_spacing.dart';
import '../../../core/domain/backend_errors.dart';
import '../../../core/domain/ledger_models.dart';
import '../../../core/domain/repository_contracts.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/loading_state.dart';
import '../../shared/presentation/finance_providers.dart';
import '../../shared/presentation/presentation_utils.dart';

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    this.initialKind = LedgerKind.expense,
    this.existingTransaction,
    this.candidate,
    super.key,
  });

  final LedgerKind initialKind;
  final LedgerTransaction? existingTransaction;
  final CandidateReviewItem? candidate;

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;
  late LedgerKind _kind;
  late TransactionStatus _status;
  late DateTime _occurredAt;
  bool _dateChanged = false;
  String? _accountId;
  String? _sourceAccountId;
  String? _destinationAccountId;
  String? _categoryId;
  String? _subcategoryId;
  String? _paymentMethodId;
  ExpenseBehavior? _expenseBehavior;
  AllocationGroup? _allocationGroup;
  String? _allocationGroupName;
  String _currencyCode = 'INR';
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final tx = widget.existingTransaction;
    final candidate = widget.candidate?.input;
    _kind = tx?.kind ?? candidate?.kind ?? widget.initialKind;
    _currencyCode = tx?.currencyCode ?? candidate?.currencyCode ?? 'INR';
    _status = tx?.status ?? candidate?.status ?? TransactionStatus.successful;
    final storedUtc = tx?.occurredAtUtc ?? candidate?.occurredAtUtc;
    final storedOffset =
        tx?.occurredLocalOffsetMinutes ?? candidate?.occurredLocalOffsetMinutes;
    if (storedUtc != null && storedOffset != null) {
      final capturedLocal = storedUtc.add(Duration(minutes: storedOffset));
      _occurredAt = DateTime(
        capturedLocal.year,
        capturedLocal.month,
        capturedLocal.day,
        capturedLocal.hour,
        capturedLocal.minute,
      );
    } else {
      _occurredAt = storedUtc?.toLocal() ?? DateTime.now();
    }
    _accountId = tx?.accountId ?? candidate?.accountId;
    _sourceAccountId = tx?.sourceAccountId ?? candidate?.sourceAccountId;
    _destinationAccountId =
        tx?.destinationAccountId ?? candidate?.destinationAccountId;
    _categoryId = tx?.categoryId ?? candidate?.categoryId;
    _subcategoryId = tx?.subcategoryId;
    _paymentMethodId = tx?.paymentMethodId ?? candidate?.paymentMethodId;
    _expenseBehavior = tx?.expenseBehavior ?? candidate?.expenseBehavior;
    _allocationGroup = tx?.allocationGroup ?? candidate?.allocationGroup;
    _allocationGroupName =
        tx?.allocationGroupName ?? candidate?.allocationGroupName;
    _amountController = TextEditingController(
      text: tx != null
          ? amountInputFromMinor(tx.amountMinor)
          : candidate == null
          ? ''
          : amountInputFromMinor(candidate.amountMinor),
    );
    _descriptionController = TextEditingController(
      text: tx?.description ?? candidate?.description ?? '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  bool get _isEditing => widget.existingTransaction != null;
  bool get _isCandidate => widget.candidate != null;

  AccountBalance? _findAccount(String? id, List<AccountBalance>? accounts) {
    if (id == null || accounts == null) return null;
    for (final account in accounts) {
      if (account.accountId == id) return account;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final categories = _kind == LedgerKind.transfer
        ? const AsyncValue<List<CategoryRecord>>.data(<CategoryRecord>[])
        : ref.watch(categoriesProvider((_kind, false)));
    final subcategories = _categoryId == null
        ? const AsyncValue<List<SubcategoryRecord>>.data(<SubcategoryRecord>[])
        : ref.watch(subcategoriesProvider(_categoryId!));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isCandidate
              ? 'Review transaction'
              : _isEditing
              ? 'Edit transaction'
              : 'Add ${_kind.name}',
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            key: const Key('transaction-form-list'),
            padding: const EdgeInsets.all(HisaabSpacing.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (_isCandidate)
                  _CandidateNotice(candidate: widget.candidate!),
                SegmentedButton<LedgerKind>(
                  segments: const <ButtonSegment<LedgerKind>>[
                    ButtonSegment(
                      value: LedgerKind.expense,
                      label: Text('Expense'),
                      icon: Icon(Icons.remove_rounded),
                    ),
                    ButtonSegment(
                      value: LedgerKind.income,
                      label: Text('Income'),
                      icon: Icon(Icons.add_rounded),
                    ),
                    ButtonSegment(
                      value: LedgerKind.transfer,
                      label: Text('Transfer'),
                      icon: Icon(Icons.swap_horiz_rounded),
                    ),
                  ],
                  selected: <LedgerKind>{_kind},
                  onSelectionChanged: _isEditing || _isCandidate
                      ? null
                      : (selection) {
                          if (selection.isEmpty) return;
                          setState(() {
                            _kind = selection.first;
                            _categoryId = null;
                            _subcategoryId = null;
                            _expenseBehavior = null;
                            _allocationGroup = null;
                            _allocationGroupName = null;
                          });
                        },
                ),
                const SizedBox(height: HisaabSpacing.lg),
                TextFormField(
                  key: const Key('transaction-amount-field'),
                  controller: _amountController,
                  decoration: InputDecoration(
                    labelText: 'Amount',
                    prefixText: _currencyCode == 'INR'
                        ? '₹ '
                        : '$_currencyCode ',
                    helperText:
                        'Enter the amount in the selected account currency.',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  autofocus: !_isEditing && !_isCandidate,
                  validator: (value) =>
                      parseAmountMinor(value ?? '') == null ||
                          parseAmountMinor(value ?? '')! <= 0
                      ? 'Enter an amount greater than zero.'
                      : null,
                ),
                const SizedBox(height: HisaabSpacing.md),
                if (_kind == LedgerKind.transfer) ...<Widget>[
                  _AccountPicker(
                    label: 'From account',
                    selectedId: _sourceAccountId,
                    onChanged: (id) {
                      final account = _findAccount(id, accounts.asData?.value);
                      setState(() {
                        _sourceAccountId = id;
                        if (!_isEditing && !_isCandidate && account != null) {
                          _currencyCode = account.currencyCode;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: HisaabSpacing.md),
                  _AccountPicker(
                    label: 'To account',
                    selectedId: _destinationAccountId,
                    onChanged: (id) =>
                        setState(() => _destinationAccountId = id),
                  ),
                  if (_sourceAccountId != null &&
                      _sourceAccountId == _destinationAccountId)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Choose two different accounts for a transfer.',
                        key: Key('transaction-validation-error'),
                      ),
                    ),
                ] else ...<Widget>[
                  _AccountPicker(
                    label: 'Account',
                    selectedId: _accountId,
                    onChanged: (id) {
                      final account = _findAccount(id, accounts.asData?.value);
                      setState(() {
                        _accountId = id;
                        if (!_isEditing && !_isCandidate && account != null) {
                          _currencyCode = account.currencyCode;
                        }
                      });
                    },
                  ),
                ],
                const SizedBox(height: HisaabSpacing.md),
                if (_kind != LedgerKind.transfer)
                  categories.when(
                    loading: () =>
                        const LoadingState(label: 'Loading categories'),
                    error: (error, stack) => ErrorState(
                      message: 'Categories could not be loaded. $error',
                      onRetry: () => ref.invalidate(categoriesProvider),
                    ),
                    data: (items) => DropdownButtonFormField<String>(
                      key: const Key('transaction-category-picker'),
                      initialValue: _categoryId,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                      ),
                      items: <DropdownMenuItem<String>>[
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text('Uncategorized'),
                        ),
                        for (final item in items)
                          DropdownMenuItem<String>(
                            value: item.id,
                            child: Text(item.name),
                          ),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _categoryId = value == null || value.isEmpty
                              ? null
                              : value;
                          _subcategoryId = null;
                        });
                      },
                    ),
                  ),
                if (_kind != LedgerKind.transfer &&
                    _categoryId != null) ...<Widget>[
                  const SizedBox(height: HisaabSpacing.md),
                  subcategories.when(
                    loading: () =>
                        const LoadingState(label: 'Loading subcategories'),
                    error: (error, stack) => ErrorState(
                      message: 'Subcategories could not be loaded. $error',
                      onRetry: () =>
                          ref.invalidate(subcategoriesProvider(_categoryId!)),
                    ),
                    data: (items) => DropdownButtonFormField<String>(
                      initialValue: _subcategoryId,
                      decoration: const InputDecoration(
                        labelText: 'Subcategory (optional)',
                        border: OutlineInputBorder(),
                      ),
                      items: <DropdownMenuItem<String>>[
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text('None'),
                        ),
                        for (final item in items)
                          DropdownMenuItem<String>(
                            value: item.id,
                            child: Text(item.name),
                          ),
                      ],
                      onChanged: (value) => setState(
                        () => _subcategoryId = value == null || value.isEmpty
                            ? null
                            : value,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: HisaabSpacing.md),
                _PaymentMethodPicker(
                  selectedId: _paymentMethodId,
                  onChanged: (id) => setState(() => _paymentMethodId = id),
                ),
                if (_kind == LedgerKind.expense) ...<Widget>[
                  const SizedBox(height: HisaabSpacing.md),
                  DropdownButtonFormField<ExpenseBehavior>(
                    initialValue: _expenseBehavior,
                    decoration: const InputDecoration(
                      labelText: 'Expense behavior',
                      border: OutlineInputBorder(),
                    ),
                    items: const <DropdownMenuItem<ExpenseBehavior>>[
                      DropdownMenuItem(
                        value: ExpenseBehavior.fixed,
                        child: Text('Fixed'),
                      ),
                      DropdownMenuItem(
                        value: ExpenseBehavior.variable,
                        child: Text('Variable'),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => _expenseBehavior = value),
                  ),
                  const SizedBox(height: HisaabSpacing.md),
                  DropdownButtonFormField<AllocationGroup>(
                    initialValue: _allocationGroup,
                    decoration: const InputDecoration(
                      labelText: 'Budget allocation group (optional)',
                      border: OutlineInputBorder(),
                    ),
                    items: const <DropdownMenuItem<AllocationGroup>>[
                      DropdownMenuItem(
                        value: AllocationGroup.needs,
                        child: Text('Needs'),
                      ),
                      DropdownMenuItem(
                        value: AllocationGroup.wants,
                        child: Text('Wants'),
                      ),
                      DropdownMenuItem(
                        value: AllocationGroup.savings,
                        child: Text('Savings'),
                      ),
                    ],
                    onChanged: (value) => setState(() {
                      _allocationGroup = value;
                      _allocationGroupName = null;
                    }),
                  ),
                ],
                const SizedBox(height: HisaabSpacing.md),
                DropdownButtonFormField<TransactionStatus>(
                  initialValue: _status,
                  decoration: const InputDecoration(
                    labelText: 'Transaction status',
                    border: OutlineInputBorder(),
                  ),
                  items: TransactionStatus.values
                      .map(
                        (status) => DropdownMenuItem<TransactionStatus>(
                          value: status,
                          child: Text(_statusLabel(status)),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value != null) setState(() => _status = value);
                  },
                ),
                const SizedBox(height: HisaabSpacing.md),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Date and time'),
                  subtitle: Text(
                    '${MaterialLocalizations.of(context).formatMediumDate(_occurredAt)} · '
                    '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(_occurredAt))}',
                  ),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: _pickDate,
                ),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 160,
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: HisaabSpacing.sm),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      key: const Key('transaction-validation-error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: HisaabSpacing.md),
                FilledButton.icon(
                  key: const Key('save-transaction-button'),
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(
                    _isCandidate
                        ? 'Confirm transaction'
                        : _isEditing
                        ? 'Save changes'
                        : 'Save transaction',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(
                      HisaabSpacing.minTouchTarget,
                    ),
                  ),
                ),
                const SizedBox(height: HisaabSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    if (!mounted) return;
    setState(() {
      _dateChanged = true;
      _occurredAt = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _occurredAt.hour,
        time?.minute ?? _occurredAt.minute,
      );
    });
  }

  TransactionInput? _buildInput() {
    final amount = parseAmountMinor(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(
        () => _error = 'Enter a positive amount in the selected currency.',
      );
      return null;
    }
    if (_kind == LedgerKind.transfer) {
      if (_sourceAccountId == null || _destinationAccountId == null) {
        setState(() => _error = 'Select source and destination accounts.');
        return null;
      }
      if (_sourceAccountId == _destinationAccountId) {
        setState(() => _error = 'A transfer must use two different accounts.');
        return null;
      }
    } else if (_accountId == null) {
      setState(() => _error = 'Select an account before saving.');
      return null;
    }
    final accounts = ref.read(accountsProvider).asData?.value;
    if (accounts == null) {
      setState(() => _error = 'Accounts are still loading. Please try again.');
      return null;
    }
    String? currencyFor(String? accountId) {
      for (final account in accounts) {
        if (account.accountId == accountId) return account.currencyCode;
      }
      return null;
    }

    if (_kind == LedgerKind.transfer) {
      final sourceCurrency = currencyFor(_sourceAccountId);
      final destinationCurrency = currencyFor(_destinationAccountId);
      if (sourceCurrency == null || destinationCurrency == null) {
        setState(() => _error = 'Select two available accounts.');
        return null;
      }
      if (sourceCurrency != destinationCurrency) {
        setState(
          () => _error =
              'Transfers between different currencies are not supported.',
        );
        return null;
      }
      if (sourceCurrency != _currencyCode) {
        setState(() => _currencyCode = sourceCurrency);
      }
    } else {
      final accountCurrency = currencyFor(_accountId);
      final recordCurrency =
          widget.candidate?.input.currencyCode ??
          widget.existingTransaction?.currencyCode;
      if (accountCurrency == null) {
        setState(() => _error = 'Select an available account.');
        return null;
      }
      if (recordCurrency != null && accountCurrency != recordCurrency) {
        setState(() => _error = 'Choose an account that uses $recordCurrency.');
        return null;
      }
      if (accountCurrency != _currencyCode) {
        setState(() => _currencyCode = accountCurrency);
      }
    }
    final localOffset = _occurredAt.timeZoneOffset.inMinutes;
    final candidateInput = widget.candidate?.input;
    final existing = widget.existingTransaction;
    final preserveStoredDate =
        !_dateChanged && (existing != null || candidateInput != null);
    return TransactionInput(
      kind: _kind,
      amountMinor: amount,
      currencyCode:
          candidateInput?.currencyCode ??
          widget.existingTransaction?.currencyCode ??
          _currencyCode,
      occurredAtUtc: preserveStoredDate
          ? existing?.occurredAtUtc ?? candidateInput!.occurredAtUtc
          : _occurredAt.toUtc(),
      localDateKey: preserveStoredDate
          ? existing?.localDateKey ?? candidateInput!.localDateKey
          : localDateKey(_occurredAt),
      status: _status,
      accountId: _kind == LedgerKind.transfer ? null : _accountId,
      sourceAccountId: _kind == LedgerKind.transfer ? _sourceAccountId : null,
      destinationAccountId: _kind == LedgerKind.transfer
          ? _destinationAccountId
          : null,
      categoryId: _kind == LedgerKind.transfer ? null : _categoryId,
      subcategoryId: _kind == LedgerKind.transfer ? null : _subcategoryId,
      paymentMethodId: _paymentMethodId,
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      externalReference:
          candidateInput?.externalReference ??
          widget.existingTransaction?.externalReference,
      occurredLocalOffsetMinutes: preserveStoredDate
          ? existing?.occurredLocalOffsetMinutes ??
                candidateInput?.occurredLocalOffsetMinutes
          : localOffset,
      occurredTimezoneId: preserveStoredDate
          ? existing?.occurredTimezoneId ?? candidateInput?.occurredTimezoneId
          : null,
      source:
          candidateInput?.source ??
          existing?.source ??
          TransactionSource.manualEntry,
      expenseBehavior: _kind == LedgerKind.expense ? _expenseBehavior : null,
      allocationGroup: _kind == LedgerKind.expense ? _allocationGroup : null,
      allocationGroupName: _kind == LedgerKind.expense
          ? _allocationGroupName
          : null,
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final input = _buildInput();
    if (input == null) return;
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      if (_isCandidate) {
        await services.candidates.confirmCandidate(
          widget.candidate!.id,
          corrections: input,
        );
      } else if (_isEditing) {
        await services.transactions.updateTransaction(
          widget.existingTransaction!.id,
          input,
        );
      } else {
        await services.transactions.createTransaction(input);
      }
      ref.read(financeRevisionProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isCandidate
                ? 'Candidate confirmed and added to transactions.'
                : _isEditing
                ? 'Transaction updated.'
                : 'Transaction saved on this device.',
          ),
        ),
      );
      context.pop();
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not save transaction: $error');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _statusLabel(TransactionStatus status) => switch (status) {
    TransactionStatus.successful => 'Successful',
    TransactionStatus.pending => 'Pending',
    TransactionStatus.failed => 'Failed',
    TransactionStatus.refunded => 'Refunded',
    TransactionStatus.reversed => 'Reversed',
  };
}

class TransactionEditRoute extends ConsumerWidget {
  const TransactionEditRoute({required this.transactionId, super.key});

  final String transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(transactionByIdProvider(transactionId))
        .when(
          loading: () => const Scaffold(body: LoadingState()),
          error: (error, stack) => Scaffold(
            appBar: AppBar(title: const Text('Edit transaction')),
            body: Padding(
              padding: const EdgeInsets.all(HisaabSpacing.page),
              child: ErrorState(
                message: 'Transaction could not be loaded. $error',
                onRetry: () =>
                    ref.invalidate(transactionByIdProvider(transactionId)),
              ),
            ),
          ),
          data: (transaction) => transaction == null
              ? Scaffold(
                  appBar: AppBar(title: const Text('Edit transaction')),
                  body: const Center(
                    child: Text('This transaction is unavailable.'),
                  ),
                )
              : TransactionFormScreen(existingTransaction: transaction),
        );
  }
}

class _AccountPicker extends ConsumerWidget {
  const _AccountPicker({
    required this.label,
    required this.selectedId,
    required this.onChanged,
  });

  final String label;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(accountsProvider)
        .when(
          loading: () => const LoadingState(label: 'Loading accounts'),
          error: (error, stack) => ErrorState(
            message: 'Accounts could not be loaded. $error',
            onRetry: () => ref.invalidate(accountsProvider),
          ),
          data: (accounts) {
            if (accounts.isEmpty) {
              return OutlinedButton.icon(
                onPressed: () => _createFirstAccount(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create an account to continue'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(
                    HisaabSpacing.minTouchTarget,
                  ),
                ),
              );
            }
            final value =
                accounts.any((account) => account.accountId == selectedId)
                ? selectedId
                : null;
            return DropdownButtonFormField<String>(
              key: Key('account-picker-$label'),
              initialValue: value,
              decoration: InputDecoration(
                labelText: label,
                border: const OutlineInputBorder(),
              ),
              items: accounts
                  .map(
                    (account) => DropdownMenuItem<String>(
                      value: account.accountId,
                      child: Text('${account.name} · ${account.currencyCode}'),
                    ),
                  )
                  .toList(growable: false),
              onChanged: onChanged,
            );
          },
        );
  }

  Future<void> _createFirstAccount(BuildContext context, WidgetRef ref) async {
    var accountName = '';
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create your first account'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Account name'),
          onChanged: (value) => accountName = value,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, accountName),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final currencyCode =
          await services.settings.getSetting<String>('default_currency') ??
          'INR';
      await services.accounts.createAccount(
        AccountInput(name: name, kind: 'cash', currencyCode: currencyCode),
      );
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }
}

class _PaymentMethodPicker extends ConsumerWidget {
  const _PaymentMethodPicker({
    required this.selectedId,
    required this.onChanged,
  });

  final String? selectedId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(paymentMethodsProvider)
        .when(
          loading: () => const LoadingState(label: 'Loading payment methods'),
          error: (error, stack) => ErrorState(
            message: 'Payment methods could not be loaded. $error',
            onRetry: () => ref.invalidate(paymentMethodsProvider),
          ),
          data: (methods) => DropdownButtonFormField<String>(
            initialValue: selectedId ?? '',
            decoration: const InputDecoration(
              labelText: 'Payment method (optional)',
              border: OutlineInputBorder(),
            ),
            items: <DropdownMenuItem<String>>[
              const DropdownMenuItem<String>(value: '', child: Text('None')),
              for (final method in methods)
                DropdownMenuItem<String>(
                  value: method.id,
                  child: Text(method.name),
                ),
            ],
            onChanged: (value) =>
                onChanged(value == null || value.isEmpty ? null : value),
          ),
        );
  }
}

class _CandidateNotice extends StatelessWidget {
  const _CandidateNotice({required this.candidate});

  final CandidateReviewItem candidate;

  @override
  Widget build(BuildContext context) {
    final input = candidate.input;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(HisaabSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Source: ${input.source.name} · '
              '${candidate.state == CandidateState.duplicateReviewPending ? 'Possible duplicate' : 'Needs review'}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: HisaabSpacing.xs),
            Text(
              'This item will not affect balances or reports unless you confirm it.',
            ),
            if (candidate.matches.isNotEmpty) ...<Widget>[
              const SizedBox(height: HisaabSpacing.xs),
              Text(
                '${candidate.matches.length} possible matching record(s) found.',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
