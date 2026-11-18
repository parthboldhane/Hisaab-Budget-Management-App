import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/data/backend_providers.dart';
import '../../../core/design/hisaab_spacing.dart';
import '../../../core/domain/backend_errors.dart';
import '../../../core/domain/money_formatter.dart';
import '../../../core/domain/service_contracts.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/loading_state.dart';
import '../../shared/presentation/finance_providers.dart';
import '../../shared/presentation/presentation_utils.dart';

class CsvImportDialog extends ConsumerStatefulWidget {
  const CsvImportDialog({super.key});

  @override
  ConsumerState<CsvImportDialog> createState() => _CsvImportDialogState();
}

class _CsvImportDialogState extends ConsumerState<CsvImportDialog> {
  CsvImportPreview? _preview;
  String? _contents;
  String? _fileName;
  String? _accountId;
  String? _error;
  bool _working = false;
  final Set<int> _selected = <int>{};

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    return AlertDialog(
      title: const Text('Import CSV statement'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Choose a CSV statement to preview. Preview is non-mutating. No row enters the '
                'ledger until you confirm it, and imported rows remain candidates '
                'for review.',
              ),
              const SizedBox(height: HisaabSpacing.md),
              accounts.when(
                loading: () => const LoadingState(label: 'Loading accounts'),
                error: (error, stack) =>
                    ErrorState(message: 'Accounts could not be loaded. $error'),
                data: (items) => DropdownButtonFormField<String>(
                  initialValue: _accountId,
                  decoration: const InputDecoration(
                    labelText: 'Default account',
                    border: OutlineInputBorder(),
                  ),
                  items: items
                      .map(
                        (item) => DropdownMenuItem<String>(
                          value: item.accountId,
                          child: Text('${item.name} · ${item.currencyCode}'),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) => setState(() => _accountId = value),
                ),
              ),
              const SizedBox(height: HisaabSpacing.md),
              OutlinedButton.icon(
                key: const Key('csv-import-contents'),
                onPressed: _working ? null : _pickCsv,
                icon: const Icon(Icons.attach_file_rounded),
                label: Text(_fileName ?? 'Choose CSV file'),
              ),
              if (_fileName != null) ...<Widget>[
                const SizedBox(height: HisaabSpacing.xs),
                Text('Selected: $_fileName'),
              ],
              const SizedBox(height: HisaabSpacing.sm),
              OutlinedButton.icon(
                key: const Key('csv-preview-button'),
                onPressed: _working || _contents == null ? null : _previewCsv,
                icon: const Icon(Icons.preview_outlined),
                label: const Text('Preview rows'),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: HisaabSpacing.sm),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (_preview != null) ...<Widget>[
                const SizedBox(height: HisaabSpacing.md),
                Text(
                  '${_preview!.rows.length} row(s) · '
                  '${_preview!.rows.where((row) => row.isValid).length} valid',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final row in _preview!.rows)
                  CheckboxListTile(
                    value: _selected.contains(row.rowNumber),
                    onChanged: row.isValid
                        ? (value) => setState(() {
                            if (value == true) {
                              _selected.add(row.rowNumber);
                            } else {
                              _selected.remove(row.rowNumber);
                            }
                          })
                        : null,
                    title: Text(
                      'Row ${row.rowNumber}: '
                      '${row.kind?.name ?? 'Unknown'} · '
                      '${row.amountMinor == null ? 'invalid amount' : formatMoneyMinor(row.amountMinor!, currencyCode: row.currencyCode ?? 'INR')}',
                    ),
                    subtitle: Text(
                      <String>[
                        if (row.localDateKey != null) row.localDateKey!,
                        if (row.errors.isNotEmpty) row.errors.join(' '),
                        if (row.possibleDuplicateTransactionIds.isNotEmpty)
                          'Possible transaction duplicate',
                        if (row.possibleDuplicateCandidateIds.isNotEmpty)
                          'Possible candidate duplicate',
                      ].join(' · '),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _working ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (_preview != null)
          FilledButton(
            key: const Key('csv-commit-button'),
            onPressed: _working ? null : _commit,
            child: Text(_working ? 'Importing…' : 'Confirm selected'),
          ),
      ],
    );
  }

  Future<void> _pickCsv() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['csv'],
        withReadStream: true,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final stream = file.readStream;
      if (stream == null) {
        throw StateError('The selected CSV file could not be read locally.');
      }
      setState(() {
        _working = true;
      });
      final contents = await utf8.decoder.bind(stream).join();
      if (!mounted) return;
      setState(() {
        _contents = contents;
        _fileName = file.name;
        _preview = null;
        _selected.clear();
        _error = null;
      });
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _error = 'CSV file is not valid UTF-8: $error');
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not open CSV file: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _previewCsv() async {
    if (_accountId == null || _contents == null) {
      setState(() => _error = 'Choose an account and a CSV file first.');
      return;
    }
    setState(() {
      _working = true;
      _error = null;
      _preview = null;
      _selected.clear();
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final preview = await services.csv.previewCsv(
        _contents!,
        accountId: _accountId!,
      );
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _selected.addAll(
          preview.rows.where((row) => row.isValid).map((row) => row.rowNumber),
        );
      });
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'CSV preview failed: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _commit() async {
    final preview = _preview;
    if (preview == null) return;
    final confirmed = await confirmAction(
      context,
      title: 'Import selected rows?',
      message: 'Selected rows will be stored as candidates for review, not as confirmed ledger transactions.',
      confirmLabel: 'Import',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final result = await services.csv.commitCsvPreview(preview, _selected);
      ref.read(financeRevisionProvider.notifier).refresh();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Import complete: ${result.imported} candidates, '
            '${result.skipped} skipped, ${result.failed} failed.',
          ),
        ),
      );
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'CSV import failed: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }
}
