import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';
import '../models/boarding_house.dart';
import 'data_errors.dart';

/// A safe, user-facing boarding house data failure.
class BoardingHouseFailure implements Exception {
  const BoardingHouseFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Loads and saves the boarding houses owned by an owner.
///
/// A house has its own auto-generated document ID. [BoardingHouse.ownerId] is
/// the Firebase Auth UID of its owner, and one owner may have many houses.
class BoardingHouseService {
  BoardingHouseService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _houses =>
      _firestore.collection(AppConstants.boardingHousesCollection);

  /// Live houses owned by [ownerId], newest first.
  Stream<List<BoardingHouse>> watchOwnerHouses(String ownerId) {
    return _houses.where('ownerId', isEqualTo: ownerId).snapshots().map((
      snapshot,
    ) {
      final houses = snapshot.docs
          .where((doc) => doc.data()['archived'] != true)
          .map((doc) => BoardingHouse.fromMap(doc.id, doc.data()))
          .toList();
      _sortByCreated(houses);
      return houses;
    });
  }

  /// Live public directory of active boarding houses for signed-in tenants.
  Stream<List<BoardingHouse>> watchHouses() {
    return _houses.snapshots().map((snapshot) {
      final houses = snapshot.docs
          .map((doc) => BoardingHouse.fromMap(doc.id, doc.data()))
          .where((house) => house.isVisibleToTenants)
          .toList();
      houses.sort((a, b) {
        final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return byName == 0 ? a.id.compareTo(b.id) : byName;
      });
      return houses;
    });
  }

  /// Creates a house with a new auto-generated document ID.
  Future<BoardingHouse> createHouse(BoardingHouse house) async {
    if (house.ownerId.trim().isEmpty) {
      throw const BoardingHouseFailure(
        'This boarding house could not be identified.',
      );
    }
    final reference = _houses.doc();
    final now = DateTime.now();
    final saved = house.copyWith(id: reference.id, updatedAt: now);
    try {
      await reference.set(saved.toMap());
      return saved;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw const BoardingHouseFailure(
          'The updated security rules are not published yet. Ask the project '
          'owner to publish the multi-house rules, then retry.',
        );
      }
      throw BoardingHouseFailure(friendlyDataMessage(error));
    } catch (error) {
      throw BoardingHouseFailure(friendlyDataMessage(error));
    }
  }

  /// Creates the house when it has no ID yet, otherwise updates it.
  ///
  /// Callers must pass the existing [BoardingHouse.createdAt] when editing so
  /// the security rules can confirm the creation time never changes.
  Future<BoardingHouse> saveHouse(BoardingHouse house) async {
    if (house.ownerId.trim().isEmpty) {
      throw const BoardingHouseFailure(
        'This boarding house could not be identified.',
      );
    }
    if (house.id.trim().isEmpty) return createHouse(house);
    final saved = house.copyWith(updatedAt: DateTime.now());
    try {
      await _houses.doc(house.id).set(saved.toMap());
      return saved;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw const BoardingHouseFailure(
          'The updated security rules are not published yet. Ask the project '
          'owner to publish the multi-house rules, then retry.',
        );
      }
      throw BoardingHouseFailure(friendlyDataMessage(error));
    } catch (error) {
      throw BoardingHouseFailure(friendlyDataMessage(error));
    }
  }

  void _sortByCreated(List<BoardingHouse> houses) {
    houses.sort((a, b) {
      final byCreated = b.createdAt.compareTo(a.createdAt);
      return byCreated == 0 ? a.name.compareTo(b.name) : byCreated;
    });
  }
}
