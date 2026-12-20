import 'package:flutter/material.dart';

import '../../../core/domain/backend_errors.dart';
import '../../../core/domain/ledger_models.dart';
import '../../../core/design/hisaab_spacing.dart';

String monthPeriodKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';

String localDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

PeriodRange monthRange(DateTime date) => PeriodRange(
  startDate: DateTime(date.year, date.month),
  endDate: DateTime(date.year, date.month + 1, 0),
);

int? parseAmountMinor(String value) {
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(value.trim());
  if (match == null) return null;
  final major = int.tryParse(match.group(1)!);
  if (major == null) return null;
  final minor = int.parse((match.group(2) ?? '').padRight(2, '0'));
  return major * 100 + minor;
}

String amountInputFromMinor(int value) =>
    '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';

void showActionError(BuildContext context, Object error) {
  final message = error is BackendException
      ? error.message
      : 'The action could not be completed. $error';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                )
              : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

class SurfaceGroup extends StatelessWidget {
  const SurfaceGroup({
    required this.title,
    required this.children,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(HisaabSpacing.radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class FinancialStatusLabel extends StatelessWidget {
  const FinancialStatusLabel({required this.status, super.key});

  final TransactionStatus status;

  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      TransactionStatus.successful => 'Successful',
      TransactionStatus.pending => 'Pending',
      TransactionStatus.failed => 'Failed',
      TransactionStatus.refunded => 'Refunded',
      TransactionStatus.reversed => 'Reversed',
    };
    return Semantics(
      label: 'Status: $label',
      child: Chip(
        label: Text(label),
        visualDensity: VisualDensity.compact,
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    );
  }
}
