import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/helpers.dart';
import 'tenant_snapshot.dart';

enum ReservationStatus {
  pending('pending', 'Pending'),
  approved('approved', 'Approved'),
  declined('declined', 'Declined'),
  cancelled('cancelled', 'Cancelled');

  const ReservationStatus(this.value, this.label);

  final String value;
  final String label;

  static ReservationStatus fromValue(String? value) {
    return values.firstWhere(
      (status) => status.value == value,
      orElse: () => ReservationStatus.pending,
    );
  }
}

class Reservation {
  const Reservation({
    this.id = '',
    required this.roomId,
    this.houseId = '',
    this.ownerId = '',
    required this.tenantId,
    this.tenantSnapshot = const TenantSnapshot(),
    required this.status,
    required this.moveInDate,
    required this.createdAt,
  });

  final String id;
  final String roomId;
  final String houseId;
  final String ownerId;
  final String tenantId;
  final TenantSnapshot tenantSnapshot;
  final ReservationStatus status;
  final DateTime moveInDate;
  final DateTime createdAt;

  String get tenantName => tenantSnapshot.name;

  String get tenantPhone => tenantSnapshot.phone;

  String? get tenantPhotoUrl => tenantSnapshot.photoUrl;

  bool get isPending => status == ReservationStatus.pending;

  factory Reservation.fromMap(String id, Map<String, dynamic> map) {
    return Reservation(
      id: id,
      roomId: (map['roomId'] as String?)?.trim() ?? '',
      houseId: (map['houseId'] as String?)?.trim() ?? '',
      ownerId: (map['ownerId'] as String?)?.trim() ?? '',
      tenantId: (map['tenantId'] as String?)?.trim() ?? '',
      tenantSnapshot: TenantSnapshot.fromMap(map),
      status: ReservationStatus.fromValue(map['status'] as String?),
      moveInDate: AppHelpers.parseDate(map['moveInDate']) ?? DateTime.now(),
      createdAt: AppHelpers.parseDate(map['createdAt']) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'roomId': roomId,
      if (houseId.trim().isNotEmpty) 'houseId': houseId.trim(),
      if (ownerId.trim().isNotEmpty) 'ownerId': ownerId.trim(),
      'tenantId': tenantId,
      ...tenantSnapshot.toMap(),
      'status': status.value,
      'moveInDate': Timestamp.fromDate(moveInDate),
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  Reservation copyWith({
    String? id,
    String? roomId,
    String? houseId,
    String? ownerId,
    String? tenantId,
    TenantSnapshot? tenantSnapshot,
    ReservationStatus? status,
    DateTime? moveInDate,
    DateTime? createdAt,
  }) {
    return Reservation(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      houseId: houseId ?? this.houseId,
      ownerId: ownerId ?? this.ownerId,
      tenantId: tenantId ?? this.tenantId,
      tenantSnapshot: tenantSnapshot ?? this.tenantSnapshot,
      status: status ?? this.status,
      moveInDate: moveInDate ?? this.moveInDate,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
