import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(
          body: Center(child: Text('AranesTech Voucher Login')),
        ),
      ),
      GoRoute(
        path: '/gate',
        builder: (_, _) => const Scaffold(
          body: Center(child: Text('Eligibility Gate')),
        ),
      ),
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(
          body: Center(child: Text('Create Voucher')),
        ),
      ),
      GoRoute(
        path: '/history',
        builder: (_, _) => const Scaffold(
          body: Center(child: Text('Voucher History')),
        ),
      ),
      GoRoute(
        path: '/settings/printer',
        builder: (_, _) => const Scaffold(
          body: Center(child: Text('Printer Settings')),
        ),
      ),
    ],
  );
});
