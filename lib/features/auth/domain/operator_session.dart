enum EligibilityStatus {
  ready,
  pendingApproval,
  noRouter,
  frozen,
  creditsExpired,
}

class OperatorUser {
  const OperatorUser({
    required this.username,
    required this.fullName,
    required this.email,
    required this.role,
  });

  factory OperatorUser.fromJson(Map<String, dynamic> json) => OperatorUser(
    username: json['username']?.toString() ?? '',
    fullName: json['fullName']?.toString() ?? '',
    email: json['email']?.toString() ?? '',
    role: json['role']?.toString() ?? '',
  );

  final String username;
  final String fullName;
  final String email;
  final String role;

  String get displayName => fullName.isNotEmpty ? fullName : username;
}

class ConnectedRouterInfo {
  const ConnectedRouterInfo({
    required this.id,
    required this.name,
    this.port,
    required this.status,
  });

  factory ConnectedRouterInfo.fromJson(Map<String, dynamic> json) =>
      ConnectedRouterInfo(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        port: json['port'] is num ? (json['port'] as num).toInt() : null,
        status: json['status']?.toString() ?? 'provisioned',
      );

  final String id;
  final String name;
  final int? port;
  final String status;
}

class CreditsSummary {
  const CreditsSummary({
    required this.aktibo,
    required this.kredito,
    required this.arawNatitira,
    required this.mungkahiPiso,
    required this.topupUrl,
  });

  factory CreditsSummary.fromJson(Map<String, dynamic> json) => CreditsSummary(
    aktibo: json['aktibo'] == true,
    kredito: (json['kredito'] as num?)?.toDouble() ?? 0,
    arawNatitira: (json['arawNatitira'] as num?)?.toInt() ?? 0,
    mungkahiPiso: (json['mungkahiPiso'] as num?)?.toDouble() ?? 0,
    topupUrl: json['topupUrl']?.toString() ??
        'https://remote.aranestech.com/vpn-dashboard.html',
  );

  final bool aktibo;
  final double kredito;
  final int arawNatitira;
  final double mungkahiPiso;
  final String topupUrl;

  bool get isLowSoon => aktibo && arawNatitira <= 3;
}

class SalesTotals {
  const SalesTotals({
    this.issuedPiso = 0,
    this.issuedCount = 0,
    this.redeemedPiso = 0,
    this.redeemedCount = 0,
    this.spentPiso = 0,
    this.spentCount = 0,
    this.todayIssuedPiso = 0,
    this.todayIssuedCount = 0,
  });

  factory SalesTotals.fromJson(Map<String, dynamic> json) => SalesTotals(
    issuedPiso: (json['issuedPiso'] as num?)?.toDouble() ?? 0,
    issuedCount: (json['issuedCount'] as num?)?.toInt() ?? 0,
    redeemedPiso: (json['redeemedPiso'] as num?)?.toDouble() ?? 0,
    redeemedCount: (json['redeemedCount'] as num?)?.toInt() ?? 0,
    spentPiso: (json['spentPiso'] as num?)?.toDouble() ?? 0,
    spentCount: (json['spentCount'] as num?)?.toInt() ?? 0,
    todayIssuedPiso: (json['todayIssuedPiso'] as num?)?.toDouble() ?? 0,
    todayIssuedCount: (json['todayIssuedCount'] as num?)?.toInt() ?? 0,
  );

  final double issuedPiso;
  final int issuedCount;
  final double redeemedPiso;
  final int redeemedCount;
  final double spentPiso;
  final int spentCount;
  final double todayIssuedPiso;
  final int todayIssuedCount;
}

class VoucherLimits {
  const VoucherLimits({
    this.minPiso = 5,
    this.maxPiso = 1000,
    this.maxBatchSize = 100,
    this.maxDailyVouchers = 500,
    this.expiryDays = 30,
  });

  factory VoucherLimits.fromJson(Map<String, dynamic> json) => VoucherLimits(
    minPiso: (json['minPiso'] as num?)?.toInt() ?? 5,
    maxPiso: (json['maxPiso'] as num?)?.toInt() ?? 1000,
    maxBatchSize: (json['maxBatchSize'] as num?)?.toInt() ?? 100,
    maxDailyVouchers: (json['maxDailyVouchers'] as num?)?.toInt() ?? 500,
    expiryDays: (json['expiryDays'] as num?)?.toInt() ?? 30,
  );

  final int minPiso;
  final int maxPiso;
  final int maxBatchSize;
  final int maxDailyVouchers;
  final int expiryDays;
}

class OperatorSession {
  const OperatorSession({
    required this.user,
    required this.status,
    required this.routers,
    required this.credits,
    required this.sales,
    required this.limits,
  });

  factory OperatorSession.fromMeJson(Map<String, dynamic> json) {
    final elig = (json['eligibility'] as Map?)?.cast<String, dynamic>() ?? {};
    final enabled = elig['enabled'] == true;
    final frozen = elig['frozen'] == true;
    final hasRouter = elig['hasRouter'] == true;
    final credits = CreditsSummary.fromJson(
      (json['credits'] as Map?)?.cast<String, dynamic>() ?? {},
    );

    final EligibilityStatus status;
    if (frozen) {
      status = EligibilityStatus.frozen;
    } else if (!enabled) {
      status = EligibilityStatus.pendingApproval;
    } else if (!hasRouter) {
      status = EligibilityStatus.noRouter;
    } else if (!credits.aktibo) {
      status = EligibilityStatus.creditsExpired;
    } else {
      status = EligibilityStatus.ready;
    }

    final rawRouters = (json['routers'] as List?) ?? const [];
    return OperatorSession(
      user: OperatorUser.fromJson(
        (json['user'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
      status: status,
      routers: rawRouters
          .whereType<Map>()
          .map((m) => ConnectedRouterInfo.fromJson(m.cast<String, dynamic>()))
          .toList(),
      credits: credits,
      sales: SalesTotals.fromJson(
        (json['sales'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
      limits: VoucherLimits.fromJson(
        (json['limits'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
    );
  }

  final OperatorUser user;
  final EligibilityStatus status;
  final List<ConnectedRouterInfo> routers;
  final CreditsSummary credits;
  final SalesTotals sales;
  final VoucherLimits limits;

  bool get isReady => status == EligibilityStatus.ready;
}
