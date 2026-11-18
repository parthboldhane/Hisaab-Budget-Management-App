import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/domain/ledger_models.dart';
import '../core/widgets/app_scaffold.dart';
import '../features/budgets/presentation/budgets_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/insights/presentation/insights_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/transactions/presentation/transaction_detail_screen.dart';
import '../features/transactions/presentation/transaction_form_screen.dart';
import '../features/transactions/presentation/transactions_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppScaffold(navigationShell: navigationShell),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: HomeScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/transactions',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: TransactionsScreen()),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'new',
                    builder: (context, state) => TransactionFormScreen(
                      initialKind: _transactionKind(
                        state.uri.queryParameters['kind'],
                      ),
                    ),
                  ),
                  GoRoute(
                    path: ':transactionId',
                    builder: (context, state) => TransactionDetailScreen(
                      transactionId: state.pathParameters['transactionId']!,
                    ),
                    routes: <RouteBase>[
                      GoRoute(
                        path: 'edit',
                        builder: (context, state) => TransactionEditRoute(
                          transactionId: state.pathParameters['transactionId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/insights',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: InsightsScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/budgets',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: BudgetsScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/profile',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: ProfileScreen()),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

LedgerKind _transactionKind(String? value) => switch (value) {
  'income' => LedgerKind.income,
  'transfer' => LedgerKind.transfer,
  _ => LedgerKind.expense,
};
