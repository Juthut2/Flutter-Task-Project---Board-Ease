import 'package:cloud_firestore/cloud_firestore.dart';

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
  RoomService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _rooms =>
      _firestore.collection(AppConstants.roomsCollection);

  /// Live rooms for one boarding house. Each room stores its house document ID
  /// in `houseId`, so this query keeps one house's rooms separate from every
  /// other house owned by the same owner or by another owner.
  Stream<List<Room>> watchHouseRooms(String houseId) {
    return _rooms.where('houseId', isEqualTo: houseId).snapshots().map((
      snapshot,
    ) {
      final rooms = snapshot.docs
          .map((doc) => Room.fromMap(doc.id, doc.data()))
          .toList();
      rooms.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return rooms;
    });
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

  /// Live room directory for tenants, including occupied rooms so an active
  /// rental can still be displayed after its room leaves the browse list.
  Stream<List<Room>> watchAllRooms() {
    return _rooms.snapshots().map((snapshot) {
      final rooms = snapshot.docs
          .map((doc) => Room.fromMap(doc.id, doc.data()))
          .toList();
      rooms.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return rooms;
    });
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
