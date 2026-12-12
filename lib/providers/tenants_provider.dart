import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/room.dart';
import '../models/tenant_snapshot.dart';

/// Owner-facing tenant directory built from the tenant snapshots stored on the
/// owner's rooms.
///
/// Owners must not read `users/{uid}` documents, so this provider never talks
/// to Firestore directly. It is fed by [RoomsProvider] through a
/// `ChangeNotifierProxyProvider` in `app.dart`.
class TenantsProvider extends ChangeNotifier {
  TenantsProvider();

  List<AppUser> _tenants = const <AppUser>[];
  List<String> _signature = const <String>[];
  bool _disposed = false;

  List<AppUser> get tenants => _tenants;

  /// The directory is always derived from rooms, so it owns no separate
  /// loading or error state. Screens read those from [RoomsProvider].
  bool get isLoading => false;

  String? get errorMessage => null;

  /// Rebuilds the directory whenever the owner's room list changes.
  void syncFromRooms(List<Room> rooms) {
    final byId = <String, AppUser>{};
    for (final room in rooms) {
      final tenantId = room.tenantId?.trim() ?? '';
      if (tenantId.isEmpty) continue;
      final snapshot = room.tenantSnapshot;
      final existing = byId[tenantId];
      if (existing == null ||
          (existing.name.trim().isEmpty && snapshot.name.trim().isNotEmpty)) {
        byId[tenantId] = _fromSnapshot(tenantId, snapshot);
      }
    }

    final next = byId.values.toList()
      ..sort((a, b) {
        final aName = a.name.trim().toLowerCase();
        final bName = b.name.trim().toLowerCase();
        if (aName.isEmpty != bName.isEmpty) return aName.isEmpty ? 1 : -1;
        return aName.compareTo(bName);
      });

    final signature = next
        .map(
          (tenant) =>
              '${tenant.uid}|${tenant.name}|${tenant.phone}|'
              '${tenant.photoUrl ?? ''}',
        )
        .toList();
    if (listEquals(signature, _signature)) return;

    _signature = signature;
    _tenants = List<AppUser>.unmodifiable(next);
    _safeNotify();
  }

  AppUser? tenantById(String uid) {
    for (final tenant in _tenants) {
      if (tenant.uid == uid) return tenant;
    }
    return null;
  }

  /// Drops cached identities without notifying listeners.
  ///
  /// Called when an owner shell is disposed so a different owner can never see
  /// the previous owner's tenant directory before the new room stream arrives.
  void reset() {
    _tenants = const <AppUser>[];
    _signature = const <String>[];
  }

  /// Returns the best display identity for a tenant record.
  ///
  /// The live room directory wins when the tenant still occupies one of the
  /// owner's rooms. Otherwise the snapshot stored on the record is used, so a
  /// former tenant's name still appears without reading their account.
  AppUser? tenantFor(
    String tenantId, [
    TenantSnapshot snapshot = const TenantSnapshot(),
  ]) {
    final known = tenantById(tenantId);
    if (known != null) return known;
    if (snapshot.isEmpty) return null;
    return _fromSnapshot(tenantId, snapshot);
  }

  AppUser _fromSnapshot(String uid, TenantSnapshot snapshot) {
    return AppUser(
      uid: uid,
      name: snapshot.name,
      email: '',
      phone: snapshot.phone,
      role: UserRole.tenant,
      // Snapshots carry no account creation date; the UI does not show one.
      createdAt: DateTime.fromMillisecondsSinceEpoch(0),
      photoUrl: snapshot.photoUrl,
    );
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
