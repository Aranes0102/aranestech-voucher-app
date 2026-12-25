import 'package:aranestech_voucher/features/auth/domain/operator_session.dart';
import 'package:aranestech_voucher/features/auth/presentation/gate_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

OperatorSession _expiredSession() => OperatorSession.fromMeJson({
  'user': {'username': 'op1', 'fullName': 'Juan', 'email': 'j@example.com', 'role': 'viewer'},
  'eligibility': {
    'enabled': true,
    'frozen': false,
    'hasRouter': true,
    'routerCount': 1,
    'canMint': false,
    'lockReason': 'credits_expired',
  },
  'routers': [
    {'id': 'r1', 'name': 'Main', 'port': 18728, 'status': 'provisioned'},
  ],
  'credits': {
    'aktibo': false,
    'kredito': 0,
    'arawNatitira': 0,
    'mungkahiPiso': 300,
    'topupUrl': 'https://remote.aranestech.com/vpn-dashboard.html',
  },
  'sales': {},
  'limits': {},
});

void main() {
  testWidgets('GateScreen shows Top Up Credits CTA, Refresh, and Sign Out when creditsExpired', (tester) async {
    String? launchedUrl;
    var refreshed = false;
    var signedOut = false;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: GateScreen(
            sessionOverride: _expiredSession(),
            onOpenUrl: (u) async => launchedUrl = u,
            onRefreshOverride: () async => refreshed = true,
            onSignOutOverride: () async => signedOut = true,
          ),
        ),
      ),
    );

    expect(find.text('Top Up Credits'), findsOneWidget);
    expect(find.text('Refresh Status'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);

    await tester.tap(find.text('Top Up Credits'));
    await tester.pump();
    expect(launchedUrl, 'https://remote.aranestech.com/vpn-dashboard.html');

    await tester.tap(find.text('Refresh Status'));
    await tester.pump();
    expect(refreshed, isTrue);

    await tester.tap(find.text('Sign Out'));
    await tester.pump();
    expect(signedOut, isTrue);
  });
}
