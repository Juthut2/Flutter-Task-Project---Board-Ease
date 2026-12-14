import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';

/// Keyboard-safe dialog that collects the reason retained with a rejection.
class PaymentRejectionDialog extends StatefulWidget {
  const PaymentRejectionDialog({super.key});

  @override
  State<PaymentRejectionDialog> createState() => _PaymentRejectionDialogState();
}

class _PaymentRejectionDialogState extends State<PaymentRejectionDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _validationMessage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _controller.text.trim();
    if (reason.isEmpty) {
      setState(() => _validationMessage = 'Enter a reason to continue.');
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      title: const Text('Reason for rejection'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'The tenant can correct and resubmit the payment. This reason is '
            'kept in the payment history.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: AppConstants.maxRejectionReasonLength,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) {
              if (_validationMessage != null) {
                setState(() => _validationMessage = null);
              }
            },
            decoration: InputDecoration(
              labelText: 'Reason',
              hintText: 'For example: the proof is blurry or unreadable.',
              errorText: _validationMessage,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Reject payment')),
      ],
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowButtonSpacing: 8,
    );
  }
}
