import 'app_user.dart';

/// Tenant details copied onto rooms, reservations, payments, and maintenance
/// requests so an owner can display them without reading the tenant's private
/// `users/{uid}` profile document.
///
/// These fields are stored as `tenantName`, `tenantPhone`, and
/// `tenantPhotoUrl` on the parent document. They are a display snapshot, not a
/// source of truth for authentication or account details.
class TenantSnapshot {
  const TenantSnapshot({this.name = '', this.phone = '', this.photoUrl});

  final String name;
  final String phone;
  final String? photoUrl;

  bool get hasName => name.trim().isNotEmpty;

  bool get isEmpty =>
      name.trim().isEmpty &&
      phone.trim().isEmpty &&
      (photoUrl == null || photoUrl!.trim().isEmpty);

  /// Builds the public display snapshot for a signed-in tenant.
  factory TenantSnapshot.fromUser(AppUser user) {
    return TenantSnapshot(
      name: user.name.trim(),
      phone: user.phone.trim(),
      photoUrl: _nullableString(user.photoUrl),
    );
  }

  factory TenantSnapshot.fromMap(Map<String, dynamic> map) {
    return TenantSnapshot(
      name: (map['tenantName'] as String?)?.trim() ?? '',
      phone: (map['tenantPhone'] as String?)?.trim() ?? '',
      photoUrl: _nullableString(map['tenantPhotoUrl']),
    );
  }

  /// Only writes the snapshot fields that actually have a value, so a new
  /// record never carries misleading empty snapshot strings.
  Map<String, dynamic> toMap() {
    final cleanName = name.trim();
    final cleanPhone = phone.trim();
    final cleanPhoto = photoUrl?.trim();
    return <String, dynamic>{
      if (cleanName.isNotEmpty) 'tenantName': cleanName,
      if (cleanPhone.isNotEmpty) 'tenantPhone': cleanPhone,
      if (cleanPhoto != null && cleanPhoto.isNotEmpty)
        'tenantPhotoUrl': cleanPhoto,
    };
  }

  TenantSnapshot copyWith({
    String? name,
    String? phone,
    String? photoUrl,
    bool clearPhoto = false,
  }) {
    return TenantSnapshot(
      name: name ?? this.name,
      phone: phone ?? this.phone,
      photoUrl: clearPhoto ? null : (photoUrl ?? this.photoUrl),
    );
  }
}

String? _nullableString(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}
