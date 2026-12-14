import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../core/tenant_rental.dart';
import '../../core/validators.dart';
import '../../models/boarding_house.dart';
import '../../models/payment.dart';
import '../../providers/tenant_payments_provider.dart';
import '../../services/payment_service.dart';
import '../../widgets/photo_upload_field.dart';
import '../../widgets/room_payment_instructions.dart';
import '../../widgets/success_dialog.dart';

/// Form for submitting a proof of payment for owner verification.
class SubmitPaymentScreen extends StatefulWidget {
  const SubmitPaymentScreen({
    super.key,
    required this.rental,
    this.house,
    this.payments = const <Payment>[],
    this.allowMoveIn = false,
  });

  final TenantRental rental;
  final BoardingHouse? house;
  final List<Payment> payments;
  final bool allowMoveIn;

  @override
  State<SubmitPaymentScreen> createState() => _SubmitPaymentScreenState();
}

class _SubmitPaymentScreenState extends State<SubmitPaymentScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late List<String> _months;
  late final List<PaymentMethod> _methods;
  late String _month;
  late PaymentMethod _method;
  PaymentType _paymentType = PaymentType.monthly;
  String? _proofUrl;
  bool _busy = false;

  HouseRules get _rules => widget.house?.rules ?? const HouseRules();

  double get _moveInRent =>
      _rules.advanceMonths * widget.rental.room.monthlyRate;

  double get _moveInDeposit =>
      _rules.depositMonths * widget.rental.room.monthlyRate;

  double get _moveInCost => _moveInRent + _moveInDeposit;

  String get _moveInMonth => _monthKey(widget.rental.reservation.moveInDate);

  @override
  void initState() {
    super.initState();
    _months = TenantRentalSummary.payableMonths(
      rental: widget.rental,
      payments: widget.payments,
    );
    _month = _months.contains(widget.rental.dueMonth)
        ? widget.rental.dueMonth
        : _months.first;
    final configured = widget.rental.room.paymentMethods;
    _methods = <PaymentMethod>[
      if (configured.gcash.enabled) PaymentMethod.gcash,
      if (configured.bank.enabled) PaymentMethod.bank,
      if (configured.cash.enabled) PaymentMethod.cash,
    ];
    // Keep older rooms usable even if the owner has not configured anything.
    if (_methods.isEmpty) _methods.add(PaymentMethod.online);
    _method = _methods.first;
    _amountController = TextEditingController(
      text: widget.rental.room.monthlyRate.toStringAsFixed(2),
    );
  }

  static String _monthKey(DateTime date) =>
      AppHelpers.monthKey(DateTime(date.year, date.month, 1));

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _changePaymentType(PaymentType? value) {
    if (value == null || value == _paymentType) return;
    setState(() {
      _paymentType = value;
      _months = value == PaymentType.moveIn
          ? <String>[_moveInMonth]
          : TenantRentalSummary.payableMonths(
              rental: widget.rental,
              payments: widget.payments,
            );
      _month = _months.contains(_month) ? _month : _months.first;
      _amountController.text =
          (value == PaymentType.moveIn
                  ? _moveInCost
                  : widget.rental.room.monthlyRate)
              .toStringAsFixed(2);
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final method = _method;
    final proofUrl = _proofUrl;
    if (method.requiresProof && (proofUrl == null || proofUrl.isEmpty)) {
      AppHelpers.showSnackBar(
        context,
        'Upload a proof of payment image first.',
        isError: true,
      );
      return;
    }

    final payments = context.read<TenantPaymentsProvider>().payments;
    final existing = payments.where(
      (payment) =>
          payment.roomId == widget.rental.room.id &&
          payment.month == _month &&
          payment.paymentType == _paymentType,
    );
    if (existing.any((payment) => payment.status == PaymentStatus.verified)) {
      AppHelpers.showSnackBar(
        context,
        'This month is already marked as paid.',
        isError: true,
      );
      return;
    }
    if (existing.any((payment) => payment.status == PaymentStatus.pending)) {
      AppHelpers.showSnackBar(
        context,
        'A payment for this month is already under review.',
        isError: true,
      );
      return;
    }

    final amount = double.tryParse(
      _amountController.text.trim().replaceAll(',', ''),
    );
    if (amount == null) return;

    setState(() => _busy = true);
    try {
      await context.read<TenantPaymentsProvider>().submit(
        roomId: widget.rental.room.id,
        houseId: widget.rental.room.effectiveHouseId,
        ownerId: widget.rental.room.ownerId,
        amount: amount,
        month: _month,
        paymentType: _paymentType,
        method: method,
        proofUrl: method.requiresProof ? proofUrl : null,
        rentAmount: _paymentType == PaymentType.moveIn ? _moveInRent : null,
        depositAmount: _paymentType == PaymentType.moveIn
            ? _moveInDeposit
            : null,
        rentMonths: _paymentType == PaymentType.moveIn
            ? _rules.advanceMonths
            : 0,
        reservationId: _paymentType == PaymentType.moveIn
            ? widget.rental.reservation.id
            : null,
      );
      if (!mounted) return;
      await SuccessDialog.show(
        context,
        title: method.isCash ? 'Cash payment submitted!' : 'Payment submitted!',
        message: method.isCash
            ? 'Your cash payment notification has been submitted. Your '
                  'payment will only be marked as paid after the owner '
                  'confirms receiving the money.'
            : 'Your proof is waiting for owner verification. Keep your '
                  'receipt until the payment shows as verified.',
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PaymentFailure catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppHelpers.showSnackBar(context, error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppHelpers.showSnackBar(
        context,
        'Could not submit your payment. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final room = widget.rental.room;
    final house = widget.house;
    return Scaffold(
      appBar: AppBar(title: const Text('Submit payment')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: <Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      room.name.isEmpty ? 'Your room' : room.name,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (house != null && house.name.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        house.name,
                        style: textTheme.bodyMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      'Monthly rent ${AppHelpers.formatCurrency(room.monthlyRate)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Move-in cost ${AppHelpers.formatCurrency(_moveInCost)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount paid',
                prefixText: '\u20B1 ',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
              validator: (value) => Validators.amount(value, field: 'Amount'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<PaymentType>(
              initialValue: _paymentType,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Payment type',
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items:
                  (widget.allowMoveIn && widget.rental.canPayMoveIn
                          ? PaymentType.values
                          : const <PaymentType>[PaymentType.monthly])
                      .map(
                        (type) => DropdownMenuItem<PaymentType>(
                          value: type,
                          child: Text(type.label),
                        ),
                      )
                      .toList(),
              onChanged: _busy ? null : _changePaymentType,
            ),
            if (_paymentType == PaymentType.moveIn) ...[
              const SizedBox(height: 10),
              Card(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Move-in payment is paid once during your rental '
                        'request. It is separate from monthly rent records.',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Advance rent: '
                        '${AppHelpers.formatCurrency(_moveInRent)} '
                        '(${_rules.advanceMonths} '
                        '${_rules.advanceMonths == 1 ? 'month' : 'months'})\n'
                        'Deposit: ${AppHelpers.formatCurrency(_moveInDeposit)} '
                        '(${_rules.depositMonths} '
                        '${_rules.depositMonths == 1 ? 'month' : 'months'})',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _month,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _paymentType == PaymentType.moveIn
                    ? 'Move-in month'
                    : 'Rent month',
                prefixIcon: const Icon(Icons.calendar_month_outlined),
              ),
              items: _months
                  .map(
                    (month) => DropdownMenuItem<String>(
                      value: month,
                      child: Text(AppHelpers.formatMonth(month)),
                    ),
                  )
                  .toList(),
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) setState(() => _month = value);
                    },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<PaymentMethod>(
              initialValue: _method,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Payment method',
                prefixIcon: Icon(Icons.account_balance_wallet_outlined),
              ),
              items: _methods
                  .map(
                    (method) => DropdownMenuItem<PaymentMethod>(
                      value: method,
                      child: Text(method.label),
                    ),
                  )
                  .toList(),
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) setState(() => _method = value);
                    },
            ),
            const SizedBox(height: 20),
            RoomPaymentInstructions(methods: room.paymentMethods),
            const SizedBox(height: 20),
            if (_method.isCash)
              Card(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(Icons.payments_outlined, color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'No proof is needed for cash. Your payment will only '
                          'be marked as paid after the owner confirms '
                          'receiving the money.',
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...<Widget>[
              Text(
                'Proof of payment',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              PhotoUploadField(
                url: _proofUrl,
                onChanged: (value) => setState(() => _proofUrl = value),
                emptyLabel: 'Upload proof of payment',
              ),
              const SizedBox(height: 16),
              Text(
                'The owner verifies every payment. Keep your receipt until it '
                'shows as verified in your payment history.',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _busy ? null : _submit,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _method.isCash
                          ? Icons.send_rounded
                          : Icons.upload_file_outlined,
                    ),
              label: Text(
                _busy
                    ? 'Submitting...'
                    : _method.isCash
                    ? 'Submit cash payment'
                    : 'Submit payment',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
