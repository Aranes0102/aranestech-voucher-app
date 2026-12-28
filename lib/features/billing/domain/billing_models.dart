int _int(Object? v) => v is num ? v.round() : 0;
String _str(Object? v) => v?.toString() ?? '';
Map<String, dynamic> _map(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : const {};
List<Map<String, dynamic>> _maps(Object? v) => v is List
    ? v.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList()
    : const [];

class BillingCredits {
  const BillingCredits({
    required this.balance,
    required this.active,
    required this.perDay,
    required this.routers,
    required this.daysLeft,
    required this.lowDays,
  });

  factory BillingCredits.fromJson(Map<String, dynamic> json) => BillingCredits(
    balance: _int(json['balance']),
    active: json['active'] == true,
    perDay: _int(json['perDay']),
    routers: _int(json['routers']),
    daysLeft: json['daysLeft'] is num ? _int(json['daysLeft']) : null,
    lowDays: _int(json['lowDays']),
  );

  final int balance;
  final bool active;
  final int perDay;
  final int routers;

  /// Null when no router is using credits.
  final int? daysLeft;
  final int lowDays;

  bool get isLow => active && daysLeft != null && daysLeft! <= lowDays;
}

class TopupTier {
  const TopupTier({
    required this.piso,
    required this.credits,
    required this.rate,
  });

  factory TopupTier.fromJson(Map<String, dynamic> json) => TopupTier(
    piso: _int(json['piso']),
    credits: _int(json['credits']),
    rate: _int(json['rate']),
  );

  final int piso;
  final int credits;
  final int rate;
}

class TopupOptions {
  const TopupOptions({
    required this.enabled,
    required this.minPiso,
    required this.maxPiso,
    required this.suggestedPiso,
    required this.tiers,
  });

  factory TopupOptions.fromJson(Map<String, dynamic> json) => TopupOptions(
    enabled: json['enabled'] == true,
    minPiso: _int(json['minPiso']),
    maxPiso: _int(json['maxPiso']),
    suggestedPiso: _int(json['suggestedPiso']),
    tiers: _maps(json['tiers']).map(TopupTier.fromJson).toList()
      ..sort((a, b) => a.piso.compareTo(b.piso)),
  );

  final bool enabled;
  final int minPiso;
  final int maxPiso;
  final int suggestedPiso;
  final List<TopupTier> tiers;

  bool accepts(int? piso) => piso != null && piso >= minPiso && piso <= maxPiso;

  /// Preview only. The server decides the credits when the order is made.
  int creditsFor(int piso) {
    var rate = 0;
    for (final t in tiers) {
      if (rate == 0 || piso >= t.piso) rate = t.rate;
    }
    return piso * rate;
  }
}

class LedgerEntry {
  const LedgerEntry({
    required this.date,
    required this.type,
    required this.credits,
    required this.balance,
    required this.routers,
    required this.days,
    required this.piso,
  });

  factory LedgerEntry.fromJson(Map<String, dynamic> json) => LedgerEntry(
    date: DateTime.tryParse(_str(json['date'])),
    type: _str(json['type']),
    credits: _int(json['credits']),
    balance: _int(json['balance']),
    routers: _int(json['routers']),
    days: _int(json['days']),
    piso: _int(json['piso']),
  );

  final DateTime? date;
  final String type;
  final int credits;
  final int balance;
  final int routers;
  final int days;
  final int piso;

  bool get isDailyUse => type == 'kaltas';

  String get title => switch (type) {
    'kaltas' => 'Daily use',
    'topup' => piso > 0 ? 'Top-up ₱$piso' : 'Top-up',
    'promo' => 'Promo credits',
    'revoke' => piso > 0 ? 'Top-up reversed ₱$piso' : 'Top-up reversed',
    _ => 'Adjustment',
  };
}

enum PaymentStatus {
  awaitingReceipt,
  checking,
  accepted,
  rejected,
  expired,
  reversed,
  unknown;

  static PaymentStatus parse(Object? raw) => switch (raw) {
    'awaiting_receipt' => awaitingReceipt,
    'pending_verification' => checking,
    'verified' => accepted,
    'rejected' => rejected,
    'expired' => expired,
    'revoked_fake' => reversed,
    _ => unknown,
  };
}

class TopupOrder {
  const TopupOrder({
    required this.id,
    required this.piso,
    required this.credits,
    required this.status,
    this.createdAt,
    this.expiresAt,
    this.reason = '',
  });

  factory TopupOrder.fromJson(Map<String, dynamic> json) => TopupOrder(
    id: _str(json['id']),
    piso: _int(json['piso']),
    credits: _int(json['credits']),
    status: PaymentStatus.parse(json['status']),
    createdAt: DateTime.tryParse(_str(json['createdAt']))?.toLocal(),
    expiresAt: DateTime.tryParse(_str(json['expiresAt']))?.toLocal(),
    reason: _str(json['reason']),
  );

  final String id;
  final int piso;
  final int credits;
  final PaymentStatus status;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final String reason;
}

class BillingData {
  const BillingData({
    required this.credits,
    required this.topup,
    required this.ledger,
    required this.orders,
  });

  factory BillingData.fromJson(Map<String, dynamic> json) => BillingData(
    credits: BillingCredits.fromJson(_map(json['credits'])),
    topup: TopupOptions.fromJson(_map(json['topup'])),
    ledger: _maps(json['ledger']).map(LedgerEntry.fromJson).toList(),
    orders: _maps(json['orders']).map(TopupOrder.fromJson).toList(),
  );

  final BillingCredits credits;
  final TopupOptions topup;
  final List<LedgerEntry> ledger;
  final List<TopupOrder> orders;
}

class GcashQr {
  const GcashQr({
    required this.number,
    required this.name,
    required this.qrDataUrl,
  });

  factory GcashQr.fromJson(Map<String, dynamic> json) => GcashQr(
    number: _str(json['number']),
    name: _str(json['name']),
    qrDataUrl: _str(json['qrDataUrl']),
  );

  final String number;
  final String name;
  final String qrDataUrl;
}
