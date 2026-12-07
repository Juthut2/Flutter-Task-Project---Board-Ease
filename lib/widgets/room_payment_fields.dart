import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/validators.dart';
import '../models/room_payment_methods.dart';
import 'photo_upload_field.dart';
import 'section_header.dart';

/// Owner-facing editor for the payment options accepted for a room.
///
/// Every method is optional and can be enabled independently. Disabled methods
/// keep their entered values so the owner can turn them back on later.
class RoomPaymentFields extends StatefulWidget {
  const RoomPaymentFields({
    super.key,
    required this.initial,
    required this.onChanged,
  });

  final RoomPaymentMethods initial;
  final ValueChanged<RoomPaymentMethods> onChanged;

  @override
  State<RoomPaymentFields> createState() => _RoomPaymentFieldsState();
}

class _RoomPaymentFieldsState extends State<RoomPaymentFields> {
  late final TextEditingController _gcashName;
  late final TextEditingController _gcashMobile;
  late final TextEditingController _bankName;
  late final TextEditingController _bankAccountName;
  late final TextEditingController _bankAccountNumber;
  late final TextEditingController _bankInstructions;
  late final TextEditingController _cashInstructions;

  late bool _gcashEnabled;
  late bool _bankEnabled;
  late bool _cashEnabled;
  late String _gcashQrUrl;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _gcashEnabled = initial.gcash.enabled;
    _bankEnabled = initial.bank.enabled;
    _cashEnabled = initial.cash.enabled;
    _gcashQrUrl = initial.gcash.qrUrl;
    _gcashName = TextEditingController(text: initial.gcash.accountName);
    _gcashMobile = TextEditingController(text: initial.gcash.mobileNumber);
    _bankName = TextEditingController(text: initial.bank.bankName);
    _bankAccountName = TextEditingController(text: initial.bank.accountName);
    _bankAccountNumber = TextEditingController(
      text: initial.bank.accountNumber,
    );
    _bankInstructions = TextEditingController(text: initial.bank.instructions);
    _cashInstructions = TextEditingController(text: initial.cash.instructions);
  }

  @override
  void dispose() {
    _gcashName.dispose();
    _gcashMobile.dispose();
    _bankName.dispose();
    _bankAccountName.dispose();
    _bankAccountNumber.dispose();
    _bankInstructions.dispose();
    _cashInstructions.dispose();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(
      RoomPaymentMethods(
        gcash: GcashPaymentInfo(
          enabled: _gcashEnabled,
          accountName: _gcashName.text,
          mobileNumber: _gcashMobile.text,
          qrUrl: _gcashQrUrl,
        ),
        bank: BankPaymentInfo(
          enabled: _bankEnabled,
          bankName: _bankName.text,
          accountName: _bankAccountName.text,
          accountNumber: _bankAccountNumber.text,
          instructions: _bankInstructions.text,
        ),
        cash: CashPaymentInfo(
          enabled: _cashEnabled,
          instructions: _cashInstructions.text,
        ),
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
          title: 'Payment information',
          subtitle: 'Tell tenants how they can pay their rent',
        ),
        const SizedBox(height: 8),
        Text(
          'Enable one or more options. Tenants see these instructions before '
          'they upload proof of payment.',
          style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        _MethodCard(
          icon: Icons.account_balance_wallet_outlined,
          title: 'GCash',
          subtitle: 'Send money to your GCash account',
          value: _gcashEnabled,
          onChanged: (value) {
            setState(() => _gcashEnabled = value);
            _emit();
          },
          children: <Widget>[
            TextFormField(
              controller: _gcashName,
              textCapitalization: TextCapitalization.words,
              maxLength: AppConstants.maxPaymentNameLength,
              decoration: const InputDecoration(
                labelText: 'Account name',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (value) => Validators.required(
                value,
                field: 'GCash account name',
                maxLength: AppConstants.maxPaymentNameLength,
              ),
              onChanged: (_) => _emit(),
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _gcashMobile,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'GCash mobile number',
                hintText: '09171234567',
                prefixIcon: Icon(Icons.smartphone_outlined),
              ),
              validator: Validators.phone,
              onChanged: (_) => _emit(),
            ),
            const SizedBox(height: 16),
            Text(
              'GCash QR code (optional)',
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            PhotoUploadField(
              url: _gcashQrUrl.isEmpty ? null : _gcashQrUrl,
              onChanged: (value) {
                setState(() => _gcashQrUrl = value ?? '');
                _emit();
              },
              emptyLabel: 'Upload GCash QR',
              helperText:
                  'Tenants can scan this code instead of typing your '
                  'number. JPG, PNG, WebP, or HEIC. Maximum 5 MB.',
              fit: BoxFit.contain,
              height: 180,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _MethodCard(
          icon: Icons.account_balance_outlined,
          title: 'Bank transfer',
          subtitle: 'Accept transfers to your bank account',
          value: _bankEnabled,
          onChanged: (value) {
            setState(() => _bankEnabled = value);
            _emit();
          },
          children: <Widget>[
            TextFormField(
              controller: _bankName,
              textCapitalization: TextCapitalization.words,
              maxLength: AppConstants.maxPaymentNameLength,
              decoration: const InputDecoration(
                labelText: 'Bank name',
                hintText: 'e.g. BPI, BDO, Metrobank',
                prefixIcon: Icon(Icons.account_balance_outlined),
              ),
              validator: (value) => Validators.required(
                value,
                field: 'Bank name',
                maxLength: AppConstants.maxPaymentNameLength,
              ),
              onChanged: (_) => _emit(),
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _bankAccountName,
              textCapitalization: TextCapitalization.words,
              maxLength: AppConstants.maxPaymentNameLength,
              decoration: const InputDecoration(
                labelText: 'Account name',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (value) => Validators.required(
                value,
                field: 'Bank account name',
                maxLength: AppConstants.maxPaymentNameLength,
              ),
              onChanged: (_) => _emit(),
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _bankAccountNumber,
              keyboardType: TextInputType.number,
              maxLength: AppConstants.maxPaymentAccountNumberLength,
              decoration: const InputDecoration(
                labelText: 'Account number',
                prefixIcon: Icon(Icons.numbers_rounded),
              ),
              validator: _validateAccountNumber,
              onChanged: (_) => _emit(),
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _bankInstructions,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 2,
              maxLength: AppConstants.maxPaymentInstructionsLength,
              decoration: const InputDecoration(
                labelText: 'Extra instructions (optional)',
                hintText: 'e.g. Send a screenshot after the transfer',
                alignLabelWithHint: true,
              ),
              validator: (value) => Validators.optionalText(
                value,
                maxLength: AppConstants.maxPaymentInstructionsLength,
              ),
              onChanged: (_) => _emit(),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _MethodCard(
          icon: Icons.payments_outlined,
          title: 'Cash',
          subtitle: 'Accept cash payments in person',
          value: _cashEnabled,
          onChanged: (value) {
            setState(() => _cashEnabled = value);
            _emit();
          },
          children: <Widget>[
            TextFormField(
              controller: _cashInstructions,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 2,
              maxLength: AppConstants.maxPaymentInstructionsLength,
              decoration: const InputDecoration(
                labelText: 'Cash instructions (optional)',
                hintText: 'e.g. Hand cash to the owner every 5th of the month',
                alignLabelWithHint: true,
              ),
              validator: (value) => Validators.optionalText(
                value,
                maxLength: AppConstants.maxPaymentInstructionsLength,
              ),
              onChanged: (_) => _emit(),
            ),
          ],
        ),
      ],
    );
  }

  String? _validateAccountNumber(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Account number is required';
    if (text.length > AppConstants.maxPaymentAccountNumberLength) {
      return 'Account number is too long';
    }
    if (!RegExp(r'^[0-9 -]+$').hasMatch(text)) {
      return 'Use numbers, spaces, or hyphens only';
    }
    return null;
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SwitchListTile(
              value: value,
              onChanged: onChanged,
              secondary: Icon(icon),
              title: Text(title),
              subtitle: Text(subtitle),
            ),
            if (value)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
