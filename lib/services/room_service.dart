import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/constants.dart';
import '../models/room.dart';
import 'data_errors.dart';

/// A safe, user-facing room data failure.
class RoomFailure implements Exception {
  const RoomFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class RoomService {
  RoomService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _rooms =>
      _firestore.collection(AppConstants.roomsCollection);

  /// Live rooms for one boarding house owned by the signed-in owner.
  ///
  /// The `ownerId` filter is required by the room read rule and is backed by
  /// the `rooms(ownerId, houseId)` composite index in `firestore.indexes.json`.
  Stream<List<Room>> watchHouseRooms(String houseId) {
    final ownerId = _auth.currentUser?.uid ?? '';
    if (houseId.isEmpty || ownerId.isEmpty) {
      return Stream<List<Room>>.value(const <Room>[]);
    }
    return _rooms
        .where('ownerId', isEqualTo: ownerId)
        .where('houseId', isEqualTo: houseId)
        .snapshots()
        .map(_parse);
  }

  /// Live rooms for every house owned by [ownerId].
  ///
  /// Used by the finance "All houses" view. The query is a single equality
  /// filter on `ownerId`, which the security rules allow for the signed-in
  /// owner and which Firestore indexes automatically.
  Stream<List<Room>> watchOwnerRooms(String ownerId) {
    if (ownerId.trim().isEmpty) {
      return Stream<List<Room>>.value(const <Room>[]);
    }
    return _rooms.where('ownerId', isEqualTo: ownerId).snapshots().map(_parse);
  }

  /// Live room totals per house for the owner's house list.
  Stream<Map<String, int>> watchOwnerRoomCounts(String ownerId) {
    if (ownerId.trim().isEmpty) {
      return Stream<Map<String, int>>.value(const <String, int>{});
    }
    return _rooms.where('ownerId', isEqualTo: ownerId).snapshots().map((
      snapshot,
    ) {
      final counts = <String, int>{};
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final houseId =
            (data['houseId'] as String?)?.trim() ??
            (data['ownerId'] as String?)?.trim() ??
            '';
        if (houseId.isEmpty) continue;
        counts[houseId] = (counts[houseId] ?? 0) + 1;
      }
      return counts;
    });
  }

  /// Available rooms that any signed-in tenant may browse.
  Stream<List<Room>> watchAvailableRooms() {
    return _rooms
        .where('status', isEqualTo: 'available')
        .snapshots()
        .map(_parse);
  }

  /// The rooms currently assigned to [tenantId].
  ///
  /// Occupied rooms carry tenant snapshots, so the room rule only exposes them
  /// to their own tenant, their owner, and administrators.
  Stream<List<Room>> watchTenantRooms(String tenantId) {
    if (tenantId.trim().isEmpty) {
      return Stream<List<Room>>.value(const <Room>[]);
    }
    return _rooms
        .where('tenantId', isEqualTo: tenantId)
        .snapshots()
        .map(_parse);
  }

  /// Live room directory without a filter.
  ///
  /// Retained for administrator tooling; tenant screens must use
  /// [watchAvailableRooms] and [watchTenantRooms] so the room read rule can
  /// prove each document is allowed.
  Stream<List<Room>> watchAllRooms() {
    return _rooms.snapshots().map(_parse);
  }

  List<Room> _parse(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final rooms = snapshot.docs
        .map((doc) => Room.fromMap(doc.id, doc.data()))
        .toList();
    rooms.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return rooms;
  }

  Future<void> createRoom(Room room) async {
    if (room.houseId.trim().isEmpty) {
      throw const RoomFailure('Choose the boarding house for this room.');
    }
    if (room.ownerId.trim().isEmpty) {
      throw const RoomFailure('This room could not be identified.');
    }
    try {
      await _rooms.add(room.toMap());
    } catch (error) {
      throw RoomFailure(friendlyDataMessage(error));
    }
  }

  Future<void> updateRoom(Room room) async {
    if (room.id.isEmpty) {
      throw const RoomFailure('This room could not be identified.');
    }
    try {
      await _rooms.doc(room.id).update(room.toMap());
    } catch (error) {
      throw RoomFailure(friendlyDataMessage(error));
    }
  }

  Future<void> deleteRoom(String roomId) async {
    if (roomId.isEmpty) {
      throw const RoomFailure('This room could not be identified.');
    }
    try {
      await _rooms.doc(roomId).delete();
    } catch (error) {
      throw RoomFailure(friendlyDataMessage(error));
    }
  }
}
