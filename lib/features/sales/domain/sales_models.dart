import '../../auth/domain/operator_session.dart';

enum SalesPeriod { today, yesterday, week, month, year }

extension SalesPeriodX on SalesPeriod {
  String get apiValue => name;

  String get label => switch (this) {
    SalesPeriod.today => 'Ngayon',
    SalesPeriod.yesterday => 'Kahapon',
    SalesPeriod.week => 'Linggo',
    SalesPeriod.month => 'Buwan',
    SalesPeriod.year => 'Taon',
  };
}

enum SalesSubTab { overview, coins, gcash, voucher }

class SalesTotalsSummary {
  const SalesTotalsSummary({
    this.totalAmount = 0,
    this.coinsAmount = 0,
    this.coinsCount = 0,
    this.gcashAmount = 0,
    this.gcashCount = 0,
    this.voucherAmount = 0,
    this.voucherCount = 0,
  });

  factory SalesTotalsSummary.fromJson(Map<String, dynamic> json) =>
      SalesTotalsSummary(
        totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0,
        coinsAmount: (json['coinsAmount'] as num?)?.toDouble() ?? 0,
        coinsCount: (json['coinsCount'] as num?)?.toInt() ?? 0,
        gcashAmount: (json['gcashAmount'] as num?)?.toDouble() ?? 0,
        gcashCount: (json['gcashCount'] as num?)?.toInt() ?? 0,
        voucherAmount: (json['voucherAmount'] as num?)?.toDouble() ?? 0,
        voucherCount: (json['voucherCount'] as num?)?.toInt() ?? 0,
      );

  final double totalAmount;
  final double coinsAmount;
  final int coinsCount;
  final double gcashAmount;
  final int gcashCount;
  final double voucherAmount;
  final int voucherCount;
}

class SalesSeries {
  const SalesSeries({
    this.granularity = 'day',
    this.labels = const [],
    this.coins = const [],
    this.gcash = const [],
    this.voucher = const [],
  });

  factory SalesSeries.fromJson(Map<String, dynamic> json) {
    List<double> toDoubles(dynamic raw) {
      if (raw is! List) return const [];
      return raw.map((e) => (e as num?)?.toDouble() ?? 0).toList();
    }

    return SalesSeries(
      granularity: json['granularity']?.toString() ?? 'day',
      labels: ((json['labels'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      coins: toDoubles(json['coins']),
      gcash: toDoubles(json['gcash']),
      voucher: toDoubles(json['voucher']),
    );
  }

  final String granularity;
  final List<String> labels;
  final List<double> coins;
  final List<double> gcash;
  final List<double> voucher;

  bool get hasAnyValue {
    for (final v in coins) {
      if (v > 0) return true;
    }
    for (final v in gcash) {
      if (v > 0) return true;
    }
    for (final v in voucher) {
      if (v > 0) return true;
    }
    return false;
  }
}

class RouterSalesRow {
  const RouterSalesRow({
    required this.routerId,
    required this.routerLabel,
    this.coinsAmount = 0,
    this.coinsCount = 0,
    this.gcashAmount = 0,
    this.gcashCount = 0,
    this.voucherAmount = 0,
    this.voucherCount = 0,
    this.redeemedCount = 0,
    this.totalAmount = 0,
  });

  factory RouterSalesRow.fromJson(Map<String, dynamic> json) => RouterSalesRow(
    routerId: json['routerId']?.toString() ?? '',
    routerLabel: json['routerLabel']?.toString() ?? '',
    coinsAmount: (json['coinsAmount'] as num?)?.toDouble() ?? 0,
    coinsCount: (json['coinsCount'] as num?)?.toInt() ?? 0,
    gcashAmount: (json['gcashAmount'] as num?)?.toDouble() ?? 0,
    gcashCount: (json['gcashCount'] as num?)?.toInt() ?? 0,
    voucherAmount: (json['voucherAmount'] as num?)?.toDouble() ?? 0,
    voucherCount: (json['voucherCount'] as num?)?.toInt() ?? 0,
    redeemedCount: (json['redeemedCount'] as num?)?.toInt() ?? 0,
    totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0,
  );

  final String routerId;
  final String routerLabel;
  final double coinsAmount;
  final int coinsCount;
  final double gcashAmount;
  final int gcashCount;
  final double voucherAmount;
  final int voucherCount;
  final int redeemedCount;
  final double totalAmount;
}

class GcashWalletSummary {
  const GcashWalletSummary({
    this.incoming = 0,
    this.withdrawable = 0,
    this.pending = 0,
    this.susunodNaCutoff,
    this.mayPin = false,
    this.gcashNumber = '',
    this.gcashName = '',
    this.mayEmail = false,
    this.minCashout = 100,
    this.cashoutFee = 15,
  });

  factory GcashWalletSummary.fromJson(Map<String, dynamic> json) =>
      GcashWalletSummary(
        incoming: (json['incoming'] as num?)?.toDouble() ?? 0,
        withdrawable: (json['withdrawable'] as num?)?.toDouble() ?? 0,
        pending: (json['pending'] as num?)?.toDouble() ?? 0,
        susunodNaCutoff: json['susunodNaCutoff']?.toString(),
        mayPin: json['mayPin'] == true,
        gcashNumber: json['gcashNumber']?.toString() ?? '',
        gcashName: json['gcashName']?.toString() ?? '',
        mayEmail: json['mayEmail'] == true,
        minCashout: (json['minCashout'] as num?)?.toInt() ?? 100,
        cashoutFee: (json['cashoutFee'] as num?)?.toInt() ?? 15,
      );

  final double incoming;
  final double withdrawable;
  final double pending;
  final String? susunodNaCutoff;
  final bool mayPin;
  final String gcashNumber;
  final String gcashName;
  final bool mayEmail;
  final int minCashout;
  final int cashoutFee;

  bool get canRequestCashout =>
      pending <= 0 && withdrawable >= minCashout && mayEmail;
}

class SalesLogItem {
  const SalesLogItem({
    required this.timestamp,
    required this.amount,
    this.routerLabel = '',
    this.title = '',
    this.subtitle = '',
    this.status = '',
    this.isCashout = false,
  });

  factory SalesLogItem.fromEventJson(Map<String, dynamic> json) => SalesLogItem(
    timestamp: json['timestamp']?.toString() ?? '',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    routerLabel: json['routerLabel']?.toString() ?? '',
    title: json['vendoName']?.toString() ?? '',
    subtitle: json['mac']?.toString() ?? '',
  );

  factory SalesLogItem.fromGcashJson(Map<String, dynamic> json) {
    final uri = json['uri']?.toString() ?? '';
    final isCo = uri == 'cashout' || json.containsKey('status');
    final rawAmt = isCo
        ? ((json['hiningi'] ?? json['net'] ?? json['amount']) as num?)
                  ?.toDouble() ??
              0
        : ((json['gross'] ?? json['net'] ?? json['amount']) as num?)
                  ?.toDouble() ??
              0;
    return SalesLogItem(
      timestamp: json['at']?.toString() ?? '',
      amount: rawAmt,
      routerLabel: json['routerName']?.toString() ?? '',
      title: isCo
          ? 'Cash Out'
          : (json['routerName']?.toString() ?? 'GCash Sale'),
      subtitle: json['payoutRef']?.toString() ?? json['note']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      isCashout: isCo,
    );
  }

  final String timestamp;
  final double amount;
  final String routerLabel;
  final String title;
  final String subtitle;
  final String status;
  final bool isCashout;
}

class CashoutRequestChallenge {
  const CashoutRequestChallenge({
    required this.email,
    required this.hiningi,
    required this.bayad,
    required this.matatanggap,
  });

  factory CashoutRequestChallenge.fromJson(Map<String, dynamic> json) =>
      CashoutRequestChallenge(
        email: json['email']?.toString() ?? '',
        hiningi: (json['hiningi'] as num?)?.toInt() ?? 0,
        bayad: (json['bayad'] as num?)?.toInt() ?? 15,
        matatanggap: (json['matatanggap'] as num?)?.toInt() ?? 0,
      );

  final String email;
  final int hiningi;
  final int bayad;
  final int matatanggap;
}

class SalesAnalyticsData {
  const SalesAnalyticsData({
    required this.periodLabel,
    required this.totals,
    required this.series,
    required this.routers,
    required this.voucherOverview,
    required this.gcashSummary,
    this.recentCoins = const [],
    this.recentGcash = const [],
    this.recentVoucher = const [],
  });

  factory SalesAnalyticsData.fromJson(Map<String, dynamic> json) {
    final period = (json['period'] as Map?)?.cast<String, dynamic>() ?? {};
    final recent = (json['recent'] as Map?)?.cast<String, dynamic>() ?? {};

    List<SalesLogItem> parseEvents(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => SalesLogItem.fromEventJson(m.cast<String, dynamic>()))
          .toList();
    }

    List<SalesLogItem> parseGcash(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => SalesLogItem.fromGcashJson(m.cast<String, dynamic>()))
          .toList();
    }

    return SalesAnalyticsData(
      periodLabel: period['label']?.toString() ?? '',
      totals: SalesTotalsSummary.fromJson(
        (json['totals'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      series: SalesSeries.fromJson(
        (json['series'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      routers: ((json['routers'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => RouterSalesRow.fromJson(m.cast<String, dynamic>()))
          .toList(),
      voucherOverview: SalesTotals.fromJson(
        (json['voucherOverview'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      gcashSummary: GcashWalletSummary.fromJson(
        (json['gcashSummary'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      recentCoins: parseEvents(recent['coins']),
      recentGcash: parseGcash(recent['gcash']),
      recentVoucher: parseEvents(recent['voucher']),
    );
  }

  final String periodLabel;
  final SalesTotalsSummary totals;
  final SalesSeries series;
  final List<RouterSalesRow> routers;
  final SalesTotals voucherOverview;
  final GcashWalletSummary gcashSummary;
  final List<SalesLogItem> recentCoins;
  final List<SalesLogItem> recentGcash;
  final List<SalesLogItem> recentVoucher;
}
