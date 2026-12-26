import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/gate_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/history/presentation/history_screen.dart';
import '../../features/printing/printer_settings_screen.dart';
import '../../features/printing/voucher_design_screen.dart';
import '../../features/voucher/presentation/home_create_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void ping() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefreshNotifier();
  String? lastKey;

  ref.listen<AuthState>(authControllerProvider, (_, next) {
    final nextKey = next.session == null
        ? 'logged_out'
        : '${next.session!.user.username}|${next.session!.status.name}';
    if (nextKey != lastKey) {
      lastKey = nextKey;
      refresh.ping();
    }
  });

  final router = GoRouter(
    initialLocation: '/login',
    refreshListenable: refresh,
    redirect: (context, state) {
      final path = state.matchedLocation;
      final session = ref.read(authControllerProvider).session;
      if (session == null) {
        return path == '/login' ? null : '/login';
      }
      if (!session.isReady) {
        return path == '/gate' ? null : '/gate';
      }
      if (path == '/login' || path == '/gate') {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/gate', builder: (_, _) => const GateScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const HomeCreateScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/history',
                builder: (_, _) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings/printer',
                builder: (_, _) => const PrinterSettingsScreen(),
              ),
              GoRoute(
                path: '/settings/voucher-design',
                builder: (_, _) => const VoucherDesignScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    refresh.dispose();
    router.dispose();
  });
  return router;
});

class _AppShell extends StatelessWidget {
  const _AppShell({required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.qr_code_2_rounded),
            label: 'Create',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.print_rounded),
            label: 'Printers',
          ),
        ],
      ),
    );
  }
}
