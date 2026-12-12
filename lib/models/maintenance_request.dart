import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/helpers.dart';
import 'tenant_snapshot.dart';

enum MaintenanceStatus {
  pending('pending', 'Pending'),
  inProgress('in_progress', 'In Progress'),
  resolved('resolved', 'Resolved');

  const MaintenanceStatus(this.value, this.label);

  final String value;
  final String label;

  static MaintenanceStatus fromValue(String? value) {
    return values.firstWhere(
      (status) => status.value == value,
      orElse: () => MaintenanceStatus.pending,
    );
  }
}

class MaintenanceRequest {
  const MaintenanceRequest({
    this.id = '',
    required this.roomId,
    this.houseId = '',
    this.ownerId = '',
    required this.tenantId,
    this.tenantSnapshot = const TenantSnapshot(),
    required this.title,
    required this.description,
    this.photoUrl,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String roomId;
  final String houseId;
  final String ownerId;
  final String tenantId;
  final TenantSnapshot tenantSnapshot;
  final String title;
  final String description;
  final String? photoUrl;
  final MaintenanceStatus status;
  final DateTime createdAt;

  String get tenantName => tenantSnapshot.name;

  String get tenantPhone => tenantSnapshot.phone;

  String? get tenantPhotoUrl => tenantSnapshot.photoUrl;

  factory MaintenanceRequest.fromMap(String id, Map<String, dynamic> map) {
    final photo = (map['photoUrl'] as String?)?.trim();
    return MaintenanceRequest(
      id: id,
      roomId: (map['roomId'] as String?)?.trim() ?? '',
      houseId: (map['houseId'] as String?)?.trim() ?? '',
      ownerId: (map['ownerId'] as String?)?.trim() ?? '',
      tenantId: (map['tenantId'] as String?)?.trim() ?? '',
      tenantSnapshot: TenantSnapshot.fromMap(map),
      title: (map['title'] as String?)?.trim() ?? '',
      description: (map['description'] as String?)?.trim() ?? '',
      photoUrl: photo == null || photo.isEmpty ? null : photo,
      status: MaintenanceStatus.fromValue(map['status'] as String?),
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
      'title': title.trim(),
      'description': description.trim(),
      'photoUrl': photoUrl,
      'status': status.value,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  MaintenanceRequest copyWith({
    String? id,
    String? roomId,
    String? houseId,
    String? ownerId,
    String? tenantId,
    TenantSnapshot? tenantSnapshot,
    String? title,
    String? description,
    String? photoUrl,
    bool clearPhoto = false,
    MaintenanceStatus? status,
    DateTime? createdAt,
  }) {
    return MaintenanceRequest(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      houseId: houseId ?? this.houseId,
      ownerId: ownerId ?? this.ownerId,
      tenantId: tenantId ?? this.tenantId,
      tenantSnapshot: tenantSnapshot ?? this.tenantSnapshot,
      title: title ?? this.title,
      description: description ?? this.description,
      photoUrl: clearPhoto ? null : (photoUrl ?? this.photoUrl),
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
