import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/router/app_router.dart';
import 'core/storage/printer_prefs.dart';
import 'core/storage/token_storage.dart';
import 'core/theme/app_theme.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return SecureTokenStorage();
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
  runApp(const ProviderScope(child: AranesTechVoucherApp()));
}

class AranesTechVoucherApp extends ConsumerWidget {
  const AranesTechVoucherApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'AranesTech Voucher',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: router,
    );
  }
}
