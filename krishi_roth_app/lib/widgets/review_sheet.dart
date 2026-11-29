import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';
import '../core/language.dart';
import 'ui.dart';

/// 1–5 star rating after a completed trade or booking. Returns true when sent.
Future<bool> showReviewSheet(BuildContext context, {int? tradeId, int? bookingId, required String otherName}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReviewSheet(tradeId: tradeId, bookingId: bookingId, otherName: otherName),
  );
  return sent == true;
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({this.tradeId, this.bookingId, required this.otherName});
  final int? tradeId;
  final int? bookingId;
  final String otherName;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  int _rating = 0;
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final res = await Api.post('/reviews', {
        if (widget.tradeId != null) 'trade_id': widget.tradeId,
        if (widget.bookingId != null) 'booking_id': widget.bookingId,
        'rating': _rating,
        'comment': _comment.text.trim(),
      });
      if (!mounted) return;
      showToast(context, res.message);
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.tr('${widget.otherName}-কে রেটিং দিন', 'Rate ${widget.otherName}'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                iconSize: 40,
                onPressed: () => setState(() => _rating = i),
                icon: Icon(_rating >= i ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFF59E0B)),
              ),
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: _comment,
            maxLines: 3,
            maxLength: 1000,
            decoration: InputDecoration(labelText: context.tr('মন্তব্য (ঐচ্ছিক)', 'Comment (optional)')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy || _rating == 0 ? null : _submit,
            child: Text(context.tr('রিভিউ পাঠান', 'Submit review')),
          ),
        ]),
      ),
    );
  }
}
