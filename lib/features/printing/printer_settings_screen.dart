import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import 'package:universal_ble/universal_ble.dart';

import '../../core/storage/printer_prefs.dart';
import '../../main.dart';
import '../auth/presentation/auth_controller.dart';
import '../voucher/domain/voucher_models.dart';
import 'printer_models.dart';
import 'printer_service.dart';

class PrinterSettingsScreen extends ConsumerStatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  ConsumerState<PrinterSettingsScreen> createState() =>
      _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends ConsumerState<PrinterSettingsScreen> {
  final _shopCtrl = TextEditingController();
  PrinterPrefsData _data = const PrinterPrefsData();
  List<BluetoothInfo> _pt210Devices = const [];
  List<BleDevice> _bleResults = const [];
  String _shorebirdLabel = 'Checking...';
  bool _scanning = false;
  StreamSubscription<BleDevice>? _scanSub;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    UniversalBle.stopScan().catchError((_) {});
    _shopCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final loaded = await ref.read(printerPrefsProvider).load();
    String patchLabel = 'Baseline (no OTA patch)';
    try {
      final patch = await ShorebirdUpdater().readCurrentPatch();
      if (patch != null) patchLabel = 'Patch #${patch.number}';
    } catch (_) {
      patchLabel = 'Local / debug build';
    }
    if (!mounted) return;
    _shopCtrl.text = loaded.shopName;
    setState(() {
      _data = loaded;
      _shorebirdLabel = patchLabel;
    });
  }

  Future<bool> _requestBtPermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ].request();
    return statuses.values.every((s) => s.isGranted || s.isLimited);
  }

  Future<void> _scanPt210() async {
    final ok = await _requestBtPermissions();
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kailangan ng Bluetooth permission.')),
        );
      }
      return;
    }
    final list = await PrintBluetoothThermal.pairedBluetooths;
    if (!mounted) return;
    setState(() => _pt210Devices = list);
  }

  Future<void> _scanFunPrintBle() async {
    final ok = await _requestBtPermissions();
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kailangan ng Bluetooth permission.')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _scanning = true;
      _bleResults = const [];
    });
    final found = <String, BleDevice>{};
    await _scanSub?.cancel();
    _scanSub = UniversalBle.scanStream.listen((device) {
      final name = device.name ?? '';
      if (name.isNotEmpty) {
        found[device.deviceId] = device;
        if (mounted) setState(() => _bleResults = found.values.toList());
      }
    });
    try {
      final state = await UniversalBle.getBluetoothAvailabilityState();
      if (state != AvailabilityState.poweredOn) {
        throw StateError('I-on muna ang Bluetooth ng phone.');
      }
      await UniversalBle.startScan();
      await Future<void>.delayed(const Duration(seconds: 6));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('BLE scan error: $e')),
        );
      }
    } finally {
      try {
        await UniversalBle.stopScan();
      } catch (_) {}
      await _scanSub?.cancel();
      _scanSub = null;
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _save(PrinterPrefsData next) async {
    await ref.read(printerPrefsProvider).save(next);
    if (!mounted) return;
    setState(() => _data = next);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Na-save ang printer settings.')),
    );
  }

  Future<void> _testPrint(PrinterMode mode) async {
    final sample = VoucherItem(
      id: 'test',
      code: 'AT-TEST-2345',
      batchId: 'TEST',
      ownerUsername: 'test',
      amountPiso: 20,
      status: VoucherStatus.active,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(days: 30)),
    );
    try {
      await ref.read(printerServiceProvider).printWithMode(mode, [sample]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Test print sent!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Printer & App Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Shop Header Name',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _shopCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Hal. Juan PisoWiFi',
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () =>
                        _save(_data.copyWith(shopName: _shopCtrl.text.trim())),
                    child: const Text('I-save ang Shop Name'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Goojprt PT-210 (Bluetooth Classic ESC/POS)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _data.pt210Name.isNotEmpty
                        ? 'Selected: ${_data.pt210Name} (${_data.pt210Mac})'
                        : 'Walang naka-save na PT-210.',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _scanPt210,
                          child: const Text('Paired Devices'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _testPrint(PrinterMode.pt210EscPos),
                          child: const Text('Test Print'),
                        ),
                      ),
                    ],
                  ),
                  for (final d in _pt210Devices)
                    ListTile(
                      dense: true,
                      title: Text(d.name),
                      subtitle: Text(d.macAdress),
                      onTap: () => _save(
                        _data.copyWith(pt210Mac: d.macAdress, pt210Name: d.name),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Fun Print Mini Printer (BLE)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _data.funPrintName.isNotEmpty
                        ? 'Selected: ${_data.funPrintName} (${_data.funPrintId})'
                        : 'Walang naka-save na Fun Print.',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey(_data.funPrintVariant),
                    initialValue: _data.funPrintVariant,
                    decoration: const InputDecoration(
                      labelText: 'BLE Protocol Variant',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'gb01Mx06',
                        child: Text('GB01 / MX06 (0x51 0x78)'),
                      ),
                      DropdownMenuItem(
                        value: 'mxw01',
                        child: Text('MXW01 (0x22 0x21)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) _save(_data.copyWith(funPrintVariant: v));
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _scanning ? null : _scanFunPrintBle,
                          child: Text(_scanning ? 'Scanning...' : 'Scan BLE'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _testPrint(PrinterMode.funPrintBle),
                          child: const Text('Test Print'),
                        ),
                      ),
                    ],
                  ),
                  for (final d in _bleResults)
                    ListTile(
                      dense: true,
                      title: Text(d.name ?? d.deviceId),
                      subtitle: Text(d.deviceId),
                      onTap: () => _save(
                        _data.copyWith(
                          funPrintId: d.deviceId,
                          funPrintName: d.name ?? d.deviceId,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: const Text('Bond Paper A4 PDF Test'),
              trailing: const Icon(Icons.picture_as_pdf_rounded),
              onTap: () => _testPrint(PrinterMode.bondPaperPdf),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Shorebird OTA Status'),
                  subtitle: Text(_shorebirdLabel),
                  leading: const Icon(Icons.system_update_rounded),
                ),
                if (auth.session != null)
                  ListTile(
                    title: Text(auth.session!.user.displayName),
                    subtitle: Text(auth.session!.user.email),
                    trailing: TextButton(
                      onPressed: () =>
                          ref.read(authControllerProvider.notifier).signOut(),
                      child: const Text('Sign Out'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
