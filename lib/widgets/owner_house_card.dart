import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/boarding_house_provider.dart';
import '../screens/owner/owner_house_form_screen.dart';
import '../screens/owner/owner_houses_screen.dart';

/// Owner account card that summarises the selected house and opens the
/// multi-house manager.
class OwnerHouseCard extends StatelessWidget {
  const OwnerHouseCard({super.key});

  void _openOnboarding(BuildContext context) {
    final user = context.read<AuthProvider>().user;
    if (user == null) return;
    final house = context.read<BoardingHouseProvider>().house;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OwnerHouseFormScreen(
          ownerId: user.uid,
          house: house,
          isOnboarding: true,
        ),
      ),
    );
  }

  void _openManager(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const OwnerHousesScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final provider = context.watch<BoardingHouseProvider>();
    final house = provider.house;
    final needsSetup = provider.needsSetup;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.storefront_outlined, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Boarding house',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (house != null)
                  TextButton(
                    onPressed: needsSetup
                        ? () => _openOnboarding(context)
                        : () => _openManager(context),
                    child: Text(needsSetup ? 'Finish setup' : 'Manage houses'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if (provider.isLoading && house == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              )
            else if (provider.errorMessage != null &&
                house == null) ...<Widget>[
              Text(
                provider.errorMessage!,
                style: textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: provider.retry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ] else if (house == null) ...<Widget>[
              Text(
                'Add your house name, address, and rent policies to finish '
                'onboarding.',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => _openOnboarding(context),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Set up boarding house'),
              ),
            ] else ...<Widget>[
              Text(
                house.name.isEmpty ? 'Unnamed boarding house' : house.name,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                house.fullAddress.isEmpty
                    ? 'Address not set'
                    : house.fullAddress,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Due on day ${house.rules.dueDay} \u2022 '
                '${_monthLabel(house.rules.advanceMonths, 'advance')} \u2022 '
                '${_monthLabel(house.rules.depositMonths, 'deposit')}',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _monthLabel(int months, String noun) {
    if (months == 0) return 'no $noun';
    return '$months month${months == 1 ? '' : 's'} $noun';
  }
}
