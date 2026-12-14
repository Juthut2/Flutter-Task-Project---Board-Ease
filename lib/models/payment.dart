import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/helpers.dart';
import 'tenant_snapshot.dart';

enum PaymentStatus {
  pending('pending', 'Pending'),
  verified('verified', 'Verified'),
  rejected('rejected', 'Rejected');

  const PaymentStatus(this.value, this.label);

  final String value;
  final String label;

  static PaymentStatus fromValue(String? value) {
    return values.firstWhere(
      (status) => status.value == value,
      orElse: () => PaymentStatus.pending,
    );
  }
}

/// How the tenant paid. Rows created before payment methods existed have no
/// stored method and are treated as [online] so their proof still displays.
enum PaymentMethod {
  gcash('gcash', 'GCash'),
  bank('bank', 'Bank transfer'),
  cash('cash', 'Cash'),
  online('online', 'Online transfer');

  const PaymentMethod(this.value, this.label);

  final String value;
  final String label;

  static PaymentMethod fromValue(String? value) {
    return values.firstWhere(
      (method) => method.value == value,
      orElse: () => PaymentMethod.online,
    );
  }

  bool get isCash => this == PaymentMethod.cash;

  bool get requiresProof => this != PaymentMethod.cash;
}

/// What a payment covers.
///
/// Legacy rows may omit `paymentType`; they are treated as [monthly] because
/// the previous app only collected rent. Phase 0 flags ambiguous legacy rows
/// separately with `paymentTypeNeedsReview`.
enum PaymentType {
  monthly('monthly', 'Monthly rent'),
  moveIn('move_in', 'Move-in payment');

  const PaymentType(this.value, this.label);

  final String value;
  final String label;

  static PaymentType fromValue(String? value) {
    return value == PaymentType.moveIn.value
        ? PaymentType.moveIn
        : PaymentType.monthly;
  }
}

class Payment {
  const Payment({
    this.id = '',
    required this.roomId,
    this.houseId = '',
    this.ownerId = '',
    required this.tenantId,
    this.tenantSnapshot = const TenantSnapshot(),
    required this.amount,
    required this.month,
    this.paymentType = PaymentType.monthly,
    this.paymentTypeNeedsReview = false,
    this.rentAmount,
    this.depositAmount,
    this.rentMonths = 0,
    this.reservationId,
    this.method = PaymentMethod.online,
    this.proofUrl,
    required this.status,
    required this.createdAt,
    this.verifiedAt,
    this.verifiedBy,
    this.reviewedAt,
    this.rejectionReason,
  });

  final String id;
  final String roomId;
  final String houseId;
  final String ownerId;
  final String tenantId;
  final TenantSnapshot tenantSnapshot;
  final double amount;
  final String month;
  final PaymentType paymentType;

  /// True when the migration could not classify a legacy row as monthly rent
  /// or a move-in payment. These rows are excluded from monthly collections
  /// until an owner reviews them.
  final bool paymentTypeNeedsReview;

  /// Rent portion of a move-in payment. Monthly payments leave this null and
  /// the whole [amount] is rent.
  final double? rentAmount;

  /// Refundable deposit portion of a move-in payment. Deposits are tracked
  /// separately from rent and are never counted as rent coverage.
  final double? depositAmount;

  /// Number of rental months covered by the advance rent portion of a move-in
  /// payment, starting at [month]. Zero for legacy rows and monthly payments.
  final int rentMonths;

  /// Approved reservation that allowed this payment, primarily used to prove
  /// move-in eligibility in the security rules.
  final String? reservationId;

  final PaymentMethod method;

  String get tenantName => tenantSnapshot.name;

  String get tenantPhone => tenantSnapshot.phone;

  String? get tenantPhotoUrl => tenantSnapshot.photoUrl;

  bool get isMoveIn => paymentType == PaymentType.moveIn;

  /// Rent money represented by this payment.
  ///
  /// Legacy move-in rows did not split rent from deposit, so they contribute no
  /// rent and stay excluded from coverage instead of being double counted.
  double get effectiveRentAmount {
    if (rentAmount != null) return rentAmount!;
    return isMoveIn ? 0 : amount;
  }

  double get effectiveDepositAmount => depositAmount ?? 0;

  /// True when this move-in payment carries an explicit rent/deposit split.
  bool get hasRentSplit => isMoveIn && rentAmount != null;

  /// Rent coverage by rental month (`yyyy-MM`) for advance/move-in rent.
  ///
  /// The rent portion is spread evenly across [rentMonths]. Any rounding
  /// remainder is applied to the last covered month so the total always equals
  /// [effectiveRentAmount].
  Map<String, double> rentCoverage() {
    if (!isMoveIn || rentMonths <= 0 || effectiveRentAmount <= 0) {
      return const <String, double>{};
    }
    final base = effectiveRentAmount / rentMonths;
    final coverage = <String, double>{};
    var allocated = 0.0;
    final parsed = DateTime.tryParse('$month-01');
    if (parsed == null) return const <String, double>{};
    for (var index = 0; index < rentMonths; index++) {
      final coveredMonth = AppHelpers.monthKey(
        DateTime(parsed.year, parsed.month + index, 1),
      );
      final isLast = index == rentMonths - 1;
      final value = isLast ? effectiveRentAmount - allocated : base;
      coverage[coveredMonth] = value;
      allocated += value;
    }
    return coverage;
  }

  /// Cloudinary proof image. Null for cash payments.
  final String? proofUrl;
  final PaymentStatus status;
  final DateTime createdAt;
  final DateTime? verifiedAt;
  final String? verifiedBy;

  /// Set when an owner rejects a submission. The original row is kept so the
  /// tenant and owner retain the full review history.
  final DateTime? reviewedAt;
  final String? rejectionReason;

  bool get hasProof => proofUrl != null && proofUrl!.isNotEmpty;

  bool get isCash => method.isCash;

  bool get isRejected => status == PaymentStatus.rejected;

  String get rejectionMessage => (rejectionReason ?? '').trim().isEmpty
      ? 'No reason was recorded.'
      : rejectionReason!.trim();

  factory Payment.fromMap(String id, Map<String, dynamic> map) {
    return Payment(
      id: id,
      roomId: (map['roomId'] as String?)?.trim() ?? '',
      houseId: (map['houseId'] as String?)?.trim() ?? '',
      ownerId: (map['ownerId'] as String?)?.trim() ?? '',
      tenantId: (map['tenantId'] as String?)?.trim() ?? '',
      tenantSnapshot: TenantSnapshot.fromMap(map),
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      month: (map['month'] as String?)?.trim() ?? '',
      paymentType: PaymentType.fromValue(map['paymentType'] as String?),
      paymentTypeNeedsReview: map['paymentTypeNeedsReview'] == true,
      rentAmount: (map['rentAmount'] as num?)?.toDouble(),
      depositAmount: (map['depositAmount'] as num?)?.toDouble(),
      rentMonths: (map['rentMonths'] as num?)?.toInt() ?? 0,
      reservationId: _nullableString(map['reservationId']),
      method: PaymentMethod.fromValue(map['method'] as String?),
      proofUrl: _nullableString(map['proofUrl']),
      status: PaymentStatus.fromValue(map['status'] as String?),
      createdAt: AppHelpers.parseDate(map['createdAt']) ?? DateTime.now(),
      verifiedAt: AppHelpers.parseDate(map['verifiedAt']),
      verifiedBy: _nullableString(map['verifiedBy']),
      reviewedAt: AppHelpers.parseDate(map['reviewedAt']),
      rejectionReason: _nullableString(map['rejectionReason']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'roomId': roomId,
      if (houseId.trim().isNotEmpty) 'houseId': houseId.trim(),
      if (ownerId.trim().isNotEmpty) 'ownerId': ownerId.trim(),
      'tenantId': tenantId,
      ...tenantSnapshot.toMap(),
      'amount': amount,
      'month': month.trim(),
      'paymentType': paymentType.value,
      if (paymentTypeNeedsReview) 'paymentTypeNeedsReview': true,
      if (rentAmount != null) 'rentAmount': rentAmount,
      if (depositAmount != null) 'depositAmount': depositAmount,
      if (rentMonths > 0) 'rentMonths': rentMonths,
      if (reservationId != null && reservationId!.trim().isNotEmpty)
        'reservationId': reservationId!.trim(),
      'method': method.value,
      'proofUrl': proofUrl,
      'status': status.value,
      'createdAt': Timestamp.fromDate(createdAt),
      if (verifiedAt != null) 'verifiedAt': Timestamp.fromDate(verifiedAt!),
      if (verifiedBy != null) 'verifiedBy': verifiedBy,
      if (reviewedAt != null) 'reviewedAt': Timestamp.fromDate(reviewedAt!),
      if (rejectionReason != null && rejectionReason!.trim().isNotEmpty)
        'rejectionReason': rejectionReason!.trim(),
    };
  }

  Payment copyWith({
    String? id,
    String? roomId,
    String? houseId,
    String? ownerId,
    String? tenantId,
    TenantSnapshot? tenantSnapshot,
    double? amount,
    String? month,
    PaymentType? paymentType,
    bool? paymentTypeNeedsReview,
    double? rentAmount,
    double? depositAmount,
    int? rentMonths,
    String? reservationId,
    PaymentMethod? method,
    String? proofUrl,
    PaymentStatus? status,
    DateTime? createdAt,
    DateTime? verifiedAt,
    String? verifiedBy,
    DateTime? reviewedAt,
    String? rejectionReason,
    bool clearVerified = false,
    bool clearReview = false,
  }) {
    return Payment(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      houseId: houseId ?? this.houseId,
      ownerId: ownerId ?? this.ownerId,
      tenantId: tenantId ?? this.tenantId,
      tenantSnapshot: tenantSnapshot ?? this.tenantSnapshot,
      amount: amount ?? this.amount,
      month: month ?? this.month,
      paymentType: paymentType ?? this.paymentType,
      paymentTypeNeedsReview:
          paymentTypeNeedsReview ?? this.paymentTypeNeedsReview,
      rentAmount: rentAmount ?? this.rentAmount,
      depositAmount: depositAmount ?? this.depositAmount,
      rentMonths: rentMonths ?? this.rentMonths,
      reservationId: reservationId ?? this.reservationId,
      method: method ?? this.method,
      proofUrl: proofUrl ?? this.proofUrl,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      verifiedAt: clearVerified ? null : (verifiedAt ?? this.verifiedAt),
      verifiedBy: clearVerified ? null : (verifiedBy ?? this.verifiedBy),
      reviewedAt: clearReview ? null : (reviewedAt ?? this.reviewedAt),
      rejectionReason: clearReview
          ? null
          : (rejectionReason ?? this.rejectionReason),
    );
  }
}

String? _nullableString(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}
