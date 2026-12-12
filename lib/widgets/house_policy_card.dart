import 'package:material_ui/material_ui.dart';

import '../core/helpers.dart';
import '../models/boarding_house.dart';

/// Shared read-only summary of a boarding house's money and schedule rules.
class HousePolicyCard extends StatelessWidget {
  const HousePolicyCard({super.key, required this.rules});

  final HouseRules rules;

  static String _months(int value) {
    if (value == 0) return 'None';
    return '$value ${value == 1 ? 'month' : 'months'}';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final lines = <String>[
      'Advance: ${_months(rules.advanceMonths)}',
      'Deposit: ${_months(rules.depositMonths)}',
      'Rent due on day ${rules.dueDay} of the month',
      if (rules.graceDays > 0)
        '${rules.graceDays}-day grace period before a late fee',
      if (rules.lateFee > 0)
        'Late fee: ${AppHelpers.formatCurrency(rules.lateFee)}',
      if (rules.policyNote.trim().isNotEmpty) rules.policyNote.trim(),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (var index = 0; index < lines.length; index++) ...<Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(lines[index], style: textTheme.bodySmall),
                  ),
                ],
              ),
              if (index < lines.length - 1) const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}
