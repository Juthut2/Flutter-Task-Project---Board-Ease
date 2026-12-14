import 'package:material_ui/material_ui.dart';

import '../models/boarding_house.dart';
import 'section_header.dart';

/// Owner editor for the boarding house money and schedule policy.
class HouseRulesFields extends StatefulWidget {
  const HouseRulesFields({
    super.key,
    required this.initial,
    required this.onChanged,
    this.enabled = true,
  });

  final HouseRules initial;
  final ValueChanged<HouseRules> onChanged;
  final bool enabled;

  @override
  State<HouseRulesFields> createState() => _HouseRulesFieldsState();
}

class _HouseRulesFieldsState extends State<HouseRulesFields> {
  late int _advanceMonths;
  late int _depositMonths;
  late int _dueDay;
  late int _graceDays;
  late final TextEditingController _lateFee;
  late final TextEditingController _policyNote;

  @override
  void initState() {
    super.initState();
    final rules = widget.initial;
    _advanceMonths = rules.advanceMonths;
    _depositMonths = rules.depositMonths;
    _dueDay = rules.dueDay;
    _graceDays = rules.graceDays;
    _lateFee = TextEditingController(text: _numberText(rules.lateFee));
    _policyNote = TextEditingController(text: rules.policyNote);
  }

  @override
  void dispose() {
    _lateFee.dispose();
    _policyNote.dispose();
    super.dispose();
  }

  String _numberText(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }

  void _emit() {
    widget.onChanged(
      HouseRules(
        advanceMonths: _advanceMonths,
        depositMonths: _depositMonths,
        dueDay: _dueDay,
        graceDays: _graceDays,
        lateFee: double.tryParse(_lateFee.text.replaceAll(',', '')) ?? 0,
        policyNote: _policyNote.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SectionHeader(
          title: 'House policies',
          subtitle: 'Set the rent terms tenants should expect',
        ),
        const SizedBox(height: 8),
        Text(
          'Advance rent and deposit are counted in months of rent. '
          'Move-in cost is the advance plus the deposit for the room.',
          style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        _ResponsiveFieldPair(
          first: DropdownButtonFormField<int>(
            initialValue: _advanceMonths,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Advance rent',
              prefixIcon: Icon(Icons.payments_outlined),
            ),
            items: _monthItems(emptyValue: 'No advance'),
            onChanged: widget.enabled
                ? (value) {
                    if (value == null) return;
                    setState(() => _advanceMonths = value);
                    _emit();
                  }
                : null,
          ),
          second: DropdownButtonFormField<int>(
            initialValue: _depositMonths,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Deposit',
              prefixIcon: Icon(Icons.savings_outlined),
            ),
            items: _monthItems(emptyValue: 'No deposit'),
            onChanged: widget.enabled
                ? (value) {
                    if (value == null) return;
                    setState(() => _depositMonths = value);
                    _emit();
                  }
                : null,
          ),
        ),
        const SizedBox(height: 12),
        _ResponsiveFieldPair(
          first: DropdownButtonFormField<int>(
            initialValue: _dueDay,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Rent due day',
              prefixIcon: Icon(Icons.event_outlined),
            ),
            items: <DropdownMenuItem<int>>[
              for (
                var day = HouseRules.minDueDay;
                day <= HouseRules.maxDueDay;
                day++
              )
                DropdownMenuItem<int>(
                  value: day,
                  child: Text(_ordinal(day), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: widget.enabled
                ? (value) {
                    if (value == null) return;
                    setState(() => _dueDay = value);
                    _emit();
                  }
                : null,
          ),
          second: DropdownButtonFormField<int>(
            initialValue: _graceDays,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Grace period',
              prefixIcon: Icon(Icons.schedule_outlined),
            ),
            items: <DropdownMenuItem<int>>[
              for (
                var days = HouseRules.minGraceDays;
                days <= HouseRules.maxGraceDays;
                days++
              )
                DropdownMenuItem<int>(
                  value: days,
                  child: Text(
                    days == 0 ? 'No grace period' : _days(days),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: widget.enabled
                ? (value) {
                    if (value == null) return;
                    setState(() => _graceDays = value);
                    _emit();
                  }
                : null,
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _lateFee,
          enabled: widget.enabled,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Late fee',
            hintText: '0',
            prefixText: '\u20B1 ',
            prefixIcon: Icon(Icons.receipt_long_outlined),
            helperText: 'Charged after the grace period ends.',
          ),
          validator: (value) => _validateLateFee(value),
          onChanged: (_) => _emit(),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _policyNote,
          enabled: widget.enabled,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 3,
          maxLength: HouseRules.maxPolicyNoteLength,
          decoration: const InputDecoration(
            labelText: 'Policy note (optional)',
            hintText: 'e.g. Keep the shared spaces quiet after 10 PM.',
            alignLabelWithHint: true,
          ),
          onChanged: (_) => _emit(),
        ),
      ],
    );
  }

  List<DropdownMenuItem<int>> _monthItems({required String emptyValue}) {
    return <DropdownMenuItem<int>>[
      DropdownMenuItem<int>(
        value: 0,
        child: Text(emptyValue, overflow: TextOverflow.ellipsis),
      ),
      for (var months = 1; months <= HouseRules.maxPolicyMonths; months++)
        DropdownMenuItem<int>(
          value: months,
          child: Text(
            months == 1 ? '1 month' : '$months months',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];
  }

  String? _validateLateFee(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Late fee is required';
    final parsed = double.tryParse(text.replaceAll(',', ''));
    if (parsed == null) return 'Enter a valid late fee';
    if (parsed < 0) return 'Late fee cannot be negative';
    if (parsed > 10000000) return 'Late fee is too large';
    return null;
  }

  String _days(int days) => days == 1 ? '1 day' : '$days days';

  String _ordinal(int day) {
    if (day >= 11 && day <= 13) return '${day}th';
    switch (day % 10) {
      case 1:
        return '${day}st';
      case 2:
        return '${day}nd';
      case 3:
        return '${day}rd';
      default:
        return '${day}th';
    }
  }
}

/// Stacks paired form fields on narrow screens so labels never clip.
class _ResponsiveFieldPair extends StatelessWidget {
  const _ResponsiveFieldPair({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[first, const SizedBox(height: 12), second],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: first),
            const SizedBox(width: 10),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}
