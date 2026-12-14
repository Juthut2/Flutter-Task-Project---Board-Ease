import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../models/review.dart';
import '../../providers/auth_provider.dart';
import '../../providers/reviews_provider.dart';
import '../../services/review_service.dart';

/// Tenant form that creates or updates a house/room review.
class ReviewFormScreen extends StatefulWidget {
  const ReviewFormScreen({
    super.key,
    required this.targetType,
    required this.houseId,
    this.roomId,
    required this.ownerId,
    required this.reservationId,
    required this.title,
    this.subtitle,
    this.existing,
  });

  final ReviewTarget targetType;
  final String houseId;
  final String? roomId;
  final String ownerId;
  final String reservationId;
  final String title;
  final String? subtitle;
  final Review? existing;

  @override
  State<ReviewFormScreen> createState() => _ReviewFormScreenState();
}

class _ReviewFormScreenState extends State<ReviewFormScreen> {
  late final TextEditingController _commentController;
  late int _stars;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _stars = widget.existing?.stars ?? 0;
    _commentController = TextEditingController(
      text: widget.existing?.comment ?? '',
    );
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final user = context.read<AuthProvider>().user;
    if (user == null) return;
    if (_stars == 0) {
      AppHelpers.showSnackBar(
        context,
        'Choose a star rating from 1 to 5.',
        isError: true,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<ReviewsProvider>().submit(
        targetType: widget.targetType,
        houseId: widget.houseId,
        roomId: widget.roomId,
        ownerId: widget.ownerId,
        tenantId: user.uid,
        tenantName: user.name,
        reservationId: widget.reservationId,
        stars: _stars,
        comment: _commentController.text,
      );
      if (!mounted) return;
      AppHelpers.showSnackBar(
        context,
        widget.existing == null
            ? 'Review posted. Thank you!'
            : 'Review updated.',
      );
      Navigator.of(context).pop(true);
    } on ReviewFailure catch (error) {
      if (!mounted) return;
      AppHelpers.showSnackBar(context, error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      AppHelpers.showSnackBar(
        context,
        'Could not save your review. Please try again.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Write a review' : 'Edit review'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    widget.title,
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.subtitle!,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    widget.targetType == ReviewTarget.house
                        ? 'Rate your experience with this boarding house.'
                        : 'Rate this room based on your stay.',
                    style: textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text('Your rating', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              for (var star = 1; star <= 5; star++)
                IconButton(
                  tooltip: '$star ${star == 1 ? 'star' : 'stars'}',
                  onPressed: _busy ? null : () => setState(() => _stars = star),
                  icon: Icon(
                    star <= _stars
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 34,
                    color: const Color(0xFFF59E0B),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _commentController,
            enabled: !_busy,
            maxLength: 500,
            minLines: 4,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Comment (optional)',
              hintText: 'Share what future tenants should know.',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.rate_review_outlined),
            label: Text(_busy ? 'Saving...' : 'Submit review'),
          ),
          const SizedBox(height: 10),
          Text(
            'Reviews are tied to your approved rental and cannot be edited by '
            'the owner.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
