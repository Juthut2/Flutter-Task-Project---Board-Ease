import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../models/app_user.dart';
import '../../providers/admin_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/user_avatar.dart';

/// Owners, tenants, and administrators on the platform.
class AdminPeopleScreen extends StatefulWidget {
  const AdminPeopleScreen({super.key});

  @override
  State<AdminPeopleScreen> createState() => _AdminPeopleScreenState();
}

class _AdminPeopleScreenState extends State<AdminPeopleScreen> {
  UserRole _filter = UserRole.owner;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    if (admin.isLoading && !admin.hasLoadedOnce) {
      return const Center(child: LoadingView(message: 'Loading accounts...'));
    }

    final all = switch (_filter) {
      UserRole.owner => admin.owners,
      UserRole.tenant => admin.tenants,
      UserRole.admin => admin.admins,
    };
    final users = [...all]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return RefreshIndicator(
      onRefresh: () async {
        admin.retry();
        await Future<void>.delayed(const Duration(milliseconds: 600));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: <Widget>[
          SectionHeader(
            title: 'Accounts',
            subtitle:
                '${admin.owners.length} owners · '
                '${admin.tenants.length} tenants · '
                '${admin.admins.length} admins',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              for (final role in UserRole.values)
                ChoiceChip(
                  label: Text(role.label),
                  selected: _filter == role,
                  onSelected: (_) => setState(() => _filter = role),
                ),
            ],
          ),
          if (admin.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            ErrorView(message: admin.errorMessage!, onRetry: admin.retry),
          ],
          const SizedBox(height: 16),
          if (users.isEmpty)
            EmptyState(
              icon: Icons.people_outline_rounded,
              title: 'No ${_filter.label.toLowerCase()} accounts',
              message: 'New accounts appear here after registration.',
            )
          else
            for (final user in users) ...<Widget>[
              _PersonCard(user: user),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final contact = <String>[
      if (user.email.trim().isNotEmpty) user.email.trim(),
      if (user.phone.trim().isNotEmpty) user.phone.trim(),
    ].join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            UserAvatar(
              name: user.name.isEmpty ? user.email : user.name,
              photoUrl: user.photoUrl,
              radius: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    user.name.isEmpty ? 'Unnamed account' : user.name,
                    softWrap: true,
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: StatusChip(
                      label: user.roleLabel,
                      color: switch (user.role) {
                        UserRole.owner => const Color(0xFF2563EB),
                        UserRole.tenant => const Color(0xFF7C3AED),
                        UserRole.admin => const Color(0xFF0F766E),
                      },
                      icon: switch (user.role) {
                        UserRole.owner => Icons.storefront_outlined,
                        UserRole.tenant => Icons.person_outline_rounded,
                        UserRole.admin => Icons.admin_panel_settings_outlined,
                      },
                    ),
                  ),
                  if (contact.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      contact,
                      softWrap: true,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    'Joined ${AppHelpers.formatDate(user.createdAt)}',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
