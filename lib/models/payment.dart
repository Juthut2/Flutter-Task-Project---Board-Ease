import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/helpers.dart';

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

class Payment {
  const Payment({
    this.id = '',
    required this.roomId,
    required this.tenantId,
    required this.amount,
    required this.month,
    this.method = PaymentMethod.online,
    this.proofUrl,
    required this.status,
    required this.createdAt,
    this.verifiedAt,
    this.verifiedBy,
  });

  final String id;
  final String roomId;
  final String tenantId;
  final double amount;
  final String month;
  final PaymentMethod method;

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
      tenantId: (map['tenantId'] as String?)?.trim() ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      month: (map['month'] as String?)?.trim() ?? '',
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
      'tenantId': tenantId,
      'amount': amount,
      'month': month.trim(),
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
    String? tenantId,
    double? amount,
    String? month,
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
      tenantId: tenantId ?? this.tenantId,
      amount: amount ?? this.amount,
      month: month ?? this.month,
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
