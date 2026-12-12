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
    this.method = PaymentMethod.online,
    this.proofUrl,
    required this.status,
    required this.createdAt,
    this.verifiedAt,
    this.verifiedBy,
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
  final PaymentMethod method;

  String get tenantName => tenantSnapshot.name;

  String get tenantPhone => tenantSnapshot.phone;

  String? get tenantPhotoUrl => tenantSnapshot.photoUrl;

  bool get isMoveIn => paymentType == PaymentType.moveIn;

  /// Cloudinary proof image. Null for cash payments.
  final String? proofUrl;
  final PaymentStatus status;
  final DateTime createdAt;
  final DateTime? verifiedAt;
  final String? verifiedBy;

  bool get hasProof => proofUrl != null && proofUrl!.isNotEmpty;

  bool get isCash => method.isCash;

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
      method: PaymentMethod.fromValue(map['method'] as String?),
      proofUrl: _nullableString(map['proofUrl']),
      status: PaymentStatus.fromValue(map['status'] as String?),
      createdAt: AppHelpers.parseDate(map['createdAt']) ?? DateTime.now(),
      verifiedAt: AppHelpers.parseDate(map['verifiedAt']),
      verifiedBy: _nullableString(map['verifiedBy']),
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
      'method': method.value,
      'proofUrl': proofUrl,
      'status': status.value,
      'createdAt': Timestamp.fromDate(createdAt),
      if (verifiedAt != null) 'verifiedAt': Timestamp.fromDate(verifiedAt!),
      if (verifiedBy != null) 'verifiedBy': verifiedBy,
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
    PaymentMethod? method,
    String? proofUrl,
    PaymentStatus? status,
    DateTime? createdAt,
    DateTime? verifiedAt,
    String? verifiedBy,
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
      method: method ?? this.method,
      proofUrl: proofUrl ?? this.proofUrl,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      verifiedBy: verifiedBy ?? this.verifiedBy,
    );
  }
}

String? _nullableString(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}
