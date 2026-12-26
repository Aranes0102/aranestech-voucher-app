import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/router/app_router.dart';
import 'core/storage/printer_prefs.dart';
import 'core/storage/token_storage.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/printing/printer_service.dart';
import 'features/voucher/presentation/voucher_receipt_sheet.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return SecureTokenStorage();
});

final sessionCacheProvider = Provider<SessionCache>((ref) {
  return SessionCache();
});

final printerPrefsProvider = Provider<PrinterPrefs>((ref) {
  return PrinterPrefs();
});

final unauthorizedSignalProvider = NotifierProvider<UnauthorizedSignal, int>(
  UnauthorizedSignal.new,
);

class UnauthorizedSignal extends Notifier<int> {
  @override
  int build() => 0;

  void trigger() => state = state + 1;
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  return ApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    tokenStorage: storage,
    onUnauthorized: () => ref.read(unauthorizedSignalProvider.notifier).trigger(),
  );
});

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      overrides: [
        voucherPrintCallbackProvider.overrideWith(
          (ref) => (ctx, vouchers) =>
              ref.read(printerServiceProvider).showPrintPicker(ctx, vouchers),
        ),
      ],
      child: const AranesTechVoucherApp(),
    ),
  );
}

class AranesTechVoucherApp extends ConsumerStatefulWidget {
  const AranesTechVoucherApp({super.key});

  @override
  ConsumerState<AranesTechVoucherApp> createState() =>
      _AranesTechVoucherAppState();
}

class _AranesTechVoucherAppState extends ConsumerState<AranesTechVoucherApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(authControllerProvider.notifier).restoreSession();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'AranesTech Voucher',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: router,
    );
  }
}
