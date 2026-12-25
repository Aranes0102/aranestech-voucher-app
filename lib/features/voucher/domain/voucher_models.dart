import '../../../core/config/app_config.dart';

enum VoucherStatus { active, redeemed, voided, expired }

VoucherStatus parseVoucherStatus(String? raw) {
  return switch ((raw ?? '').toLowerCase()) {
    'redeemed' => VoucherStatus.redeemed,
    'voided' => VoucherStatus.voided,
    'expired' => VoucherStatus.expired,
    _ => VoucherStatus.active,
  };
}

class VoucherItem {
  const VoucherItem({
    required this.id,
    required this.code,
    required this.batchId,
    required this.ownerUsername,
    required this.amountPiso,
    this.note = '',
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.redeemedBy,
    this.redeemedAt,
    this.voidedAt,
  });

  factory VoucherItem.fromJson(Map<String, dynamic> json) => VoucherItem(
    id: json['id']?.toString() ?? '',
    code: json['code']?.toString() ?? '',
    batchId: json['batchId']?.toString() ?? '',
    ownerUsername: json['ownerUsername']?.toString() ?? '',
    amountPiso: (json['amountPiso'] as num?)?.toInt() ?? 0,
    note: json['note']?.toString() ?? '',
    status: parseVoucherStatus(json['status']?.toString()),
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
        DateTime.now(),
    expiresAt: DateTime.tryParse(json['expiresAt']?.toString() ?? '') ??
        DateTime.now().add(const Duration(days: 30)),
    redeemedBy: json['redeemedBy']?.toString(),
    redeemedAt: json['redeemedAt'] != null
        ? DateTime.tryParse(json['redeemedAt'].toString())
        : null,
    voidedAt: json['voidedAt'] != null
        ? DateTime.tryParse(json['voidedAt'].toString())
        : null,
  );

  final String id;
  final String code;
  final String batchId;
  final String ownerUsername;
  final int amountPiso;
  final String note;
  final VoucherStatus status;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? redeemedBy;
  final DateTime? redeemedAt;
  final DateTime? voidedAt;

  String get qrPayload => '${AppConfig.sukiRedeemBaseUrl}?voucher=$code';
}

class VoucherBatch {
  const VoucherBatch({
    required this.batchId,
    required this.createdAt,
    required this.amountPiso,
    required this.quantity,
    this.note = '',
    required this.vouchers,
  });

  factory VoucherBatch.fromCreateJson(Map<String, dynamic> json) {
    final list = (json['vouchers'] as List?) ?? const [];
    return VoucherBatch(
      batchId: json['batchId']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      amountPiso: (json['amountPiso'] as num?)?.toInt() ?? 0,
      quantity: (json['quantity'] as num?)?.toInt() ?? list.length,
      note: json['note']?.toString() ?? '',
      vouchers: list
          .whereType<Map>()
          .map((m) => VoucherItem.fromJson(m.cast<String, dynamic>()))
          .toList(),
    );
  }

  final String batchId;
  final DateTime createdAt;
  final int amountPiso;
  final int quantity;
  final String note;
  final List<VoucherItem> vouchers;
}

class BatchSummary {
  const BatchSummary({
    required this.batchId,
    required this.amountPiso,
    required this.quantity,
    this.note = '',
    required this.createdAt,
    required this.expiresAt,
    required this.activeCount,
    required this.redeemedCount,
    required this.voidedCount,
    required this.expiredCount,
  });

  factory BatchSummary.fromJson(Map<String, dynamic> json) {
    final counts = (json['counts'] as Map?)?.cast<String, dynamic>() ?? {};
    return BatchSummary(
      batchId: json['batchId']?.toString() ?? '',
      amountPiso: (json['amountPiso'] as num?)?.toInt() ?? 0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      note: json['note']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      expiresAt: DateTime.tryParse(json['expiresAt']?.toString() ?? '') ??
          DateTime.now(),
      activeCount: (counts['active'] as num?)?.toInt() ?? 0,
      redeemedCount: (counts['redeemed'] as num?)?.toInt() ?? 0,
      voidedCount: (counts['voided'] as num?)?.toInt() ?? 0,
      expiredCount: (counts['expired'] as num?)?.toInt() ?? 0,
    );
  }

  final String batchId;
  final int amountPiso;
  final int quantity;
  final String note;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int activeCount;
  final int redeemedCount;
  final int voidedCount;
  final int expiredCount;
}

class BatchVoidResult {
  const BatchVoidResult({
    required this.batchId,
    required this.voidedCount,
    required this.skippedRedeemedCount,
  });

  final String batchId;
  final int voidedCount;
  final int skippedRedeemedCount;
}
