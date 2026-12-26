import 'package:aranestech_voucher/core/storage/printer_prefs.dart';
import 'package:aranestech_voucher/features/printing/voucher_design_screen.dart';
import 'package:aranestech_voucher/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('preset switching, prefix editing, and validation work with live preview', (tester) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    final prefs = PrinterPrefs();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [printerPrefsProvider.overrideWithValue(prefs)],
        child: const MaterialApp(home: VoucherDesignScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Default state shows Wallet copy (in preview + footer field) and May QR badge.
    expect(find.text('May QR'), findsOneWidget);
    expect(find.text('Redeem sa AranesTech Wallet'), findsWidgets);
    expect(find.text('AT-123456'), findsOneWidget);

    // Switch to Tipid Papel preset -> Text-Only, QR off, 40 cards/page in Bond view.
    await tester.ensureVisible(find.text('Tipid Papel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tipid Papel'));
    await tester.pumpAndSettle();
    expect(find.text('Text-Only'), findsOneWidget);

    await tester.ensureVisible(find.text('Bond Card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bond Card'));
    await tester.pumpAndSettle();
    expect(find.textContaining('40 cards/page'), findsOneWidget);

    // Switch back to Default -> May QR returns.
    await tester.ensureVisible(find.text('Default'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Default'));
    await tester.pumpAndSettle();
    expect(find.text('May QR'), findsOneWidget);
    expect(find.textContaining('24 cards/page'), findsOneWidget);

    // Edit prefix to JP -> preview updates live.
    await tester.ensureVisible(find.byKey(const Key('prefixField')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('prefixField')), 'jp');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('JP-123456'));
    await tester.pumpAndSettle();
    expect(find.text('JP-123456'), findsOneWidget);

    // Invalid 1-letter prefix shows inline error and blocks save.
    await tester.ensureVisible(find.byKey(const Key('prefixField')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('prefixField')), 'J');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('saveDesignBtn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveDesignBtn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('eksaktong 2 letra'), findsOneWidget);

    // Valid 2-letter prefix + bottom feed slider save cleanly to PrinterPrefs.
    expect(find.byKey(const Key('bottomFeedSlider')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('prefixField')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('prefixField')), 'JP');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('saveDesignBtn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveDesignBtn')));
    await tester.pumpAndSettle();
    final reloaded = await prefs.load();
    expect(reloaded.template.safePrefix, 'JP');
    expect(reloaded.template.thermalFeedLines, 5);
  });
}
