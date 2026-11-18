import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/backend_providers.dart';
import '../../../core/design/hisaab_spacing.dart';
import '../../../core/domain/backend_errors.dart';
import '../../../core/domain/ledger_models.dart';
import '../../../core/domain/money_formatter.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/loading_state.dart';
import '../../shared/presentation/finance_providers.dart';
import '../../shared/presentation/presentation_utils.dart';

class TransactionDetailScreen extends ConsumerWidget {
  const TransactionDetailScreen({required this.transactionId, super.key});

  final String transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(transactionByIdProvider(transactionId))
        .when(
          loading: () => const Scaffold(body: LoadingState()),
          error: (error, stack) => Scaffold(
            appBar: AppBar(title: const Text('Transaction')),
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
                  appBar: AppBar(title: const Text('Transaction')),
                  body: const Center(
                    child: Text('This transaction is no longer available.'),
                  ),
                )
              : _TransactionDetail(transaction: transaction),
        );
  }
}

class _TransactionDetail extends ConsumerWidget {
  const _TransactionDetail({required this.transaction});

  final LedgerTransaction transaction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = switch (transaction.kind) {
      LedgerKind.income => 'Income',
      LedgerKind.expense => 'Expense',
      LedgerKind.transfer => 'Transfer',
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaction details'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Edit transaction',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () =>
                context.push('/transactions/${transaction.id}/edit'),
          ),
          IconButton(
            tooltip: 'Delete transaction',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _delete(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(HisaabSpacing.page),
        children: <Widget>[
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: HisaabSpacing.sm),
          Text(
            formatMoneyMinor(
              transaction.amountMinor,
              currencyCode: transaction.currencyCode,
            ),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: HisaabSpacing.md),
          FinancialStatusLabel(status: transaction.status),
          const SizedBox(height: HisaabSpacing.lg),
          _DetailRow(label: 'Reporting date', value: transaction.localDateKey),
          _DetailRow(label: 'Source', value: _sourceLabel(transaction.source)),
          if (transaction.accountId != null)
            _DetailRow(label: 'Account ID', value: transaction.accountId!),
          if (transaction.sourceAccountId != null)
            _DetailRow(
              label: 'From account ID',
              value: transaction.sourceAccountId!,
            ),
          if (transaction.destinationAccountId != null)
            _DetailRow(
              label: 'To account ID',
              value: transaction.destinationAccountId!,
            ),
          if (transaction.categoryId != null)
            _DetailRow(label: 'Category ID', value: transaction.categoryId!),
          if (transaction.paymentMethodId != null)
            _DetailRow(
              label: 'Payment method ID',
              value: transaction.paymentMethodId!,
            ),
          if (transaction.description?.isNotEmpty ?? false)
            _DetailRow(label: 'Note', value: transaction.description!),
          const SizedBox(height: HisaabSpacing.lg),
          OutlinedButton.icon(
            onPressed: () =>
                context.push('/transactions/${transaction.id}/edit'),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit transaction'),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete this transaction?',
      message:
          'This explicit deletion removes it from current balances and reports. '
          'This action cannot be undone from the app.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.transactions.deleteTransaction(transaction.id);
      ref.read(financeRevisionProvider.notifier).refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Transaction deleted.')));
        context.pop();
      }
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }
}

String _sourceLabel(TransactionSource source) => switch (source) {
  TransactionSource.manualEntry => 'Manual entry',
  TransactionSource.notification => 'Notification',
  TransactionSource.sms => 'SMS',
  TransactionSource.import => 'Import',
};

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(value),
    minTileHeight: HisaabSpacing.minTouchTarget,
  );
}
