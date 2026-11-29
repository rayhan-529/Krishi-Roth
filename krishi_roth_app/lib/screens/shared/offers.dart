import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/value_labels.dart';
import '../../widgets/ui.dart';
import '../farmer/my_listings.dart' show StatusTabs;
import '../home_shell.dart';
import '../market/listing_details.dart';
import '../routes.dart';
import 'trades.dart';

/// Purchase offers: farmers see offers received, buyers see offers sent.
class OffersScreen extends StatefulWidget {
  const OffersScreen({super.key});

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  String _status = 'pending';
  Key _key = UniqueKey();

  void _reload() => setState(() => _key = UniqueKey());

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final isFarmer = context.watch<AuthController>().isFarmer;
    return Scaffold(
      appBar: kAppBar(context, isFarmer ? context.tr('ক্রয় প্রস্তাব', 'Purchase offers') : context.tr('আমার প্রস্তাব', 'My offers')),
      body: Column(children: [
        StatusTabs(
          tabs: [for (final o in labelOptions('offerStatus', lang)) (o.key, o.value), ('', context.tr('সব', 'All'))],
          active: _status,
          onChanged: (s) => setState(() => _status = s),
        ),
        Expanded(
          child: PagedList(
            key: ValueKey('$_status$_key'),
            fetch: (page) => Api.get('/offers', {'status': _status, 'page': page}),
            itemBuilder: (context, o, _) => _OfferCard(offer: o, isFarmer: isFarmer, onChanged: _reload),
            empty: EmptyView(icon: Icons.inbox_outlined, title: context.tr('কোনো প্রস্তাব নেই', 'No offers')),
          ),
        ),
      ]),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.isFarmer, required this.onChanged});
  final Map<String, dynamic> offer;
  final bool isFarmer;
  final VoidCallback onChanged;

  Future<void> _act(BuildContext context, String action, [String? note]) async {
    final res = await runAction(context, () => Api.patch('/offers/${offer['id']}/$action', note != null ? {'farmer_note': note} : {}));
    if (res != null) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final lang = context.lang;
    final unit = label('unit', o['unit'], lang);
    final diff = (toNum(o['offered_price_per_unit']) ?? 0) - (toNum(o['listing_price']) ?? 0);
    final pending = o['status'] == 'pending';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: InkWell(
                onTap: () => push(context, ListingDetailsScreen(id: toInt(o['listing_id']))),
                child: Text(
                  '${pick(o, 'crop', lang)}${(o['variety'] ?? '').toString().isNotEmpty ? ' (${o['variety']})' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: KColors.green),
                ),
              ),
            ),
            StatusBadge('offerStatus', o['status']),
          ]),
          const SizedBox(height: 6),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${fmtNum(o['quantity'], lang)} $unit', style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' × ${money(o['offered_price_per_unit'], lang)} = '),
            TextSpan(text: money(o['total_amount'], lang), style: const TextStyle(fontWeight: FontWeight.w800)),
          ])),
          if (diff != 0)
            Text('(${context.tr('বিজ্ঞাপনের দাম', 'listed')} ${money(o['listing_price'], lang)})',
                style: TextStyle(fontSize: 12, color: diff < 0 ? KColors.red : KColors.green)),
          const SizedBox(height: 4),
          Row(children: [
            Text(isFarmer ? '${context.tr('ক্রেতা', 'Buyer')}: ' : '${context.tr('কৃষক', 'Farmer')}: ', style: const TextStyle(fontSize: 12, color: KColors.muted)),
            Flexible(child: Text((isFarmer ? o['buyer_name'] : o['farmer_name'])?.toString() ?? '', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
            const SizedBox(width: 3),
            VerifiedBadge(isFarmer ? o['buyer_verification'] : o['farmer_verification'], size: 14),
            Text(' · ${timeAgo(o['created_at'], lang)}', style: const TextStyle(fontSize: 12, color: KColors.muted)),
          ]),
          if ((o['message'] ?? '').toString().isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('“${o['message']}”', style: const TextStyle(fontStyle: FontStyle.italic))),
          if ((o['farmer_note'] ?? '').toString().isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('${context.tr('কৃষকের উত্তর', "Farmer's note")}: ${o['farmer_note']}', style: const TextStyle(fontSize: 13))),
          if (o['trade_id'] != null || pending) const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            if (o['trade_id'] != null)
              FilledButton.tonal(onPressed: () => push(context, TradeDetailsScreen(id: toInt(o['trade_id']))), child: Text(context.tr('লেনদেন দেখুন', 'Open trade'))),
            if (isFarmer && pending) ...[
              FilledButton(
                onPressed: () async {
                  if (await confirmDialog(context,
                      danger: false,
                      title: context.trr('প্রস্তাব গ্রহণ', 'Accept offer'),
                      message: context.trr(
                        '${fmtNum(o['quantity'], lang)} $unit ${money(o['total_amount'], lang)}-এ বিক্রি করতে রাজি? গ্রহণ করলে লেনদেন শুরু হবে।',
                        'Sell ${fmtNum(o['quantity'], lang)} $unit for ${money(o['total_amount'], lang)}? Accepting starts the trade.',
                      ))) {
                    if (context.mounted) await _act(context, 'accept');
                  }
                },
                child: Text(context.tr('গ্রহণ করুন', 'Accept')),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: KColors.red),
                onPressed: () async {
                  final reason = await reasonDialog(context,
                      title: context.trr('প্রস্তাব বাতিল', 'Reject offer'),
                      message: context.trr('এই প্রস্তাবটি বাতিল করবেন?', 'Reject this offer?'),
                      reasonLabel: context.trr('ক্রেতাকে কারণ জানান', 'Tell the buyer why'),
                      required: false);
                  if (reason != null && context.mounted) await _act(context, 'reject', reason.isEmpty ? null : reason);
                },
                child: Text(context.tr('বাতিল', 'Reject')),
              ),
            ],
            if (!isFarmer && pending)
              OutlinedButton(
                onPressed: () async {
                  if (await confirmDialog(context, message: context.trr('প্রস্তাবটি প্রত্যাহার করবেন?', 'Withdraw this offer?'))) {
                    if (context.mounted) await _act(context, 'withdraw');
                  }
                },
                child: Text(context.tr('প্রত্যাহার', 'Withdraw')),
              ),
          ]),
        ]),
      ),
    );
  }
}
