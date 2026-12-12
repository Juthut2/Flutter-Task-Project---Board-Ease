import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../models/boarding_house.dart';
import '../../providers/auth_provider.dart';
import '../../providers/tenant_houses_provider.dart';
import '../../providers/tenant_rooms_provider.dart';
import '../../widgets/complete_profile_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/load_more_button.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/tenant_house_card.dart';
import '../shared/profile_screen.dart';
import 'tenant_house_detail_screen.dart';

/// Tenant directory of boarding houses. Opening a house shows its rooms.
class BrowseHousesScreen extends StatefulWidget {
  const BrowseHousesScreen({super.key});

  @override
  State<BrowseHousesScreen> createState() => _BrowseHousesScreenState();
}

class _BrowseHousesScreenState extends State<BrowseHousesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  int _visibleCount = AppConstants.pageSize;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<BoardingHouse> _visible(List<BoardingHouse> houses) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return houses;
    return houses
        .where(
          (house) =>
              house.name.toLowerCase().contains(query) ||
              house.city.toLowerCase().contains(query) ||
              house.barangay.toLowerCase().contains(query),
        )
        .toList();
  }

  void _openHouse(BoardingHouse house) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TenantHouseDetailScreen(houseId: house.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final housesProvider = context.watch<TenantHousesProvider>();
    final roomsProvider = context.watch<TenantRoomsProvider>();
    final houses = _visible(housesProvider.houses);
    final visible = houses.take(_visibleCount).toList();
    final remaining = houses.length - visible.length;
    final error = housesProvider.errorMessage ?? roomsProvider.errorMessage;
    final loading = housesProvider.isLoading && housesProvider.houses.isEmpty;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search by house, city, or barangay',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _query = '';
                          _visibleCount = AppConstants.pageSize;
                        });
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
            onChanged: (value) => setState(() {
              _query = value;
              _visibleCount = AppConstants.pageSize;
            }),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              housesProvider.retry();
              roomsProvider.retry();
              await Future<void>.delayed(const Duration(milliseconds: 600));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: <Widget>[
                if (user != null && !user.hasCompleteProfile) ...<Widget>[
                  CompleteProfileBanner(
                    onComplete: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const ProfileScreen(startInEditMode: true),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (error != null)
                  ErrorView(
                    message: error,
                    onRetry: () {
                      housesProvider.retry();
                      roomsProvider.retry();
                    },
                  )
                else if (loading)
                  const LoadingView(message: 'Finding boarding houses...')
                else if (houses.isEmpty)
                  EmptyState(
                    icon: housesProvider.houses.isEmpty
                        ? Icons.apartment_outlined
                        : Icons.search_off_rounded,
                    title: housesProvider.houses.isEmpty
                        ? 'No boarding houses yet'
                        : 'No houses match your search',
                    message: housesProvider.houses.isEmpty
                        ? 'Boarding houses will appear here once owners publish '
                              'them.'
                        : 'Try a different house name, city, or barangay.',
                  )
                else
                  for (final house in visible) ...<Widget>[
                    TenantHouseCard(
                      house: house,
                      availableRooms: roomsProvider.availableRooms
                          .where((room) => room.effectiveHouseId == house.id)
                          .length,
                      onTap: () => _openHouse(house),
                    ),
                    const SizedBox(height: 12),
                  ],
                if (remaining > 0)
                  LoadMoreButton(
                    remaining: remaining,
                    onPressed: () =>
                        setState(() => _visibleCount += AppConstants.pageSize),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
