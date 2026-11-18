import 'package:intl/date_symbol_data_local.dart' as date_symbols;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';

import 'app/app.dart';

Future<void> main() async {
  await date_symbols.initializeDateFormatting('en_IN');
  runApp(const ProviderScope(child: HisaabApp()));
}
