import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/operator_session.dart';
import 'auth_controller.dart';

class GateScreen extends ConsumerWidget {
  const GateScreen({
    super.key,
    this.sessionOverride,
    this.onOpenUrl,
    this.onOpenBilling,
    this.onRefreshOverride,
    this.onSignOutOverride,
  });

  final OperatorSession? sessionOverride;
  final Future<void> Function(String url)? onOpenUrl;
  final VoidCallback? onOpenBilling;
  final Future<void> Function()? onRefreshOverride;
  final Future<void> Function()? onSignOutOverride;

  Future<void> _openUrl(String url) async {
    if (onOpenUrl != null) {
      await onOpenUrl!(url);
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final session = sessionOverride ?? auth.session;
    final status = session?.status ?? EligibilityStatus.pendingApproval;

    final (IconData icon, Color color, String title, String message) =
        switch (status) {
          EligibilityStatus.frozen => (
            Icons.block_rounded,
            const Color(0xFFB91C1C),
            'Account Frozen',
            'Naka-freeze ang Voucher System ng account mo. Makipag-ugnayan sa AranesTech support. (Magagamit pa rin ng Suki ang mga nagawa nang voucher.)',
          ),
          EligibilityStatus.pendingApproval => (
            Icons.hourglass_top_rounded,
            const Color(0xFFB45309),
            'Pending Approval',
            'Hindi pa naka-enable ang Voucher System sa iyong remote.aranestech.com Owner account. I-message ang AranesTech para ma-activate.',
          ),
          EligibilityStatus.noRouter => (
            Icons.router_outlined,
            const Color(0xFF1D4ED8),
            'No Router Connected',
            'Kailangan may kahit isang active/provisioned MikroTik router sa remote.aranestech.com bago makagawa ng voucher.',
          ),
          EligibilityStatus.creditsExpired => (
            Icons.account_balance_wallet_outlined,
            const Color(0xFFB45309),
            'Top Up Credits Required',
            'Ubos na ang credits mo sa remote.aranestech.com. Mag-top up muna para makagawa ulit ng voucher. (Magagamit pa rin ng Suki ang mga dati mong voucher.)',
          ),
          EligibilityStatus.ready => (
            Icons.check_circle_outline,
            const Color(0xFF0F766E),
            'Ready',
            'Handa na ang account mo.',
          ),
        };

    final topupUrl =
        session?.credits.topupUrl ??
        'https://remote.aranestech.com/vpn-dashboard.html';

    return Scaffold(
      appBar: AppBar(title: const Text('Account Status')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(icon, size: 56, color: color),
                      const SizedBox(height: 14),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFF475569)),
                      ),
                      if (session != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${session.user.displayName} (${session.user.username})',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (status == EligibilityStatus.creditsExpired ||
                          status == EligibilityStatus.noRouter) ...[
                        FilledButton.icon(
                          onPressed: () {
                            if (status != EligibilityStatus.creditsExpired) {
                              _openUrl(topupUrl);
                            } else if (onOpenBilling != null) {
                              onOpenBilling!();
                            } else {
                              context.go('/gate/billing');
                            }
                          },
                          icon: Icon(
                            status == EligibilityStatus.creditsExpired
                                ? Icons.account_balance_wallet_outlined
                                : Icons.open_in_new_rounded,
                          ),
                          label: Text(
                            status == EligibilityStatus.creditsExpired
                                ? 'Top Up Credits'
                                : 'Open remote.aranestech.com',
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      OutlinedButton.icon(
                        onPressed: auth.isLoading
                            ? null
                            : () async {
                                if (onRefreshOverride != null) {
                                  await onRefreshOverride!();
                                } else {
                                  await ref
                                      .read(authControllerProvider.notifier)
                                      .refreshSession();
                                }
                              },
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Refresh Status'),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () async {
                          if (onSignOutOverride != null) {
                            await onSignOutOverride!();
                          } else {
                            await ref
                                .read(authControllerProvider.notifier)
                                .signOut();
                          }
                        },
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Sign Out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
