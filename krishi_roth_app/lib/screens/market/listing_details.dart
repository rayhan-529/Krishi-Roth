import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../auth/login_screen.dart';
import '../farmer/listing_form.dart';
import '../routes.dart';
import '../shared/messages_screen.dart';
import '../shared/offers.dart';

/// One crop listing: photos, seller, recent market prices, offer form and contact.
class ListingDetailsScreen extends StatefulWidget {
  const ListingDetailsScreen({super.key, required this.id});
  final int id;

  @override
  State<ListingDetailsScreen> createState() => _ListingDetailsScreenState();
}

class _ListingDetailsScreenState extends State<ListingDetailsScreen> {
  Key _key = UniqueKey();

  void _reload() => setState(() => _key = UniqueKey());

  @override
  Widget build(BuildContext context) {
    return FetchBuilder(
      key: _key,
      fetch: () => Api.get('/listings/${widget.id}'),
      builder: (context, res, reload) => _Details(listing: res.map, onChanged: _reload),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.listing, required this.onChanged});
  final Map<String, dynamic> listing;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l = listing;
    final lang = context.lang;
    final auth = context.watch<AuthController>();
    final isOwner = auth.loggedIn && auth.userId == toInt(l['farmer_id']);
    final isBuyer = auth.isBuyer;
    final images = asMapList(l['images']);
    final myOffers = asMapList(l['my_offers']);
    final pendingOffer = myOffers.where((o) => o['status'] == 'pending').firstOrNull;
    final prices = asMapList(l['market_prices']);
    final unit = label('unit', l['unit'], lang);
    final active = l['status'] == 'active';

    return Scaffold(
      appBar: AppBar(
        title: Text(pick(l, 'crop', lang)),
        actions: [
          if (isOwner)
            IconButton(
              tooltip: context.tr('সম্পাদনা', 'Edit'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                await push(context, ListingFormScreen(id: toInt(l['id'])));
                onChanged();
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        SizedBox(
          height: 240,
          child: images.isEmpty
              ? const NetImage(null, iconSize: 64)
              : PageView(children: [for (final img in images) NetImage(img['image_path'])]),
        ),
        if (images.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Center(child: Text(context.tr('← সরিয়ে আরও ছবি দেখুন →', '← swipe for more photos →'), style: const TextStyle(fontSize: 12, color: KColors.muted))),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: pick(l, 'crop', lang), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              if ((l['variety'] ?? '').toString().isNotEmpty) TextSpan(text: '  (${l['variety']})', style: const TextStyle(color: KColors.muted)),
            ])),
            Text('${pick(l, 'category', lang)} · ${(l['upazila'] ?? '').toString().isNotEmpty ? '${l['upazila']}, ' : ''}${pick(l, 'district', lang)}',
                style: const TextStyle(color: KColors.muted)),
            const SizedBox(height: 12),
            SectionCard(
              title: context.tr('বিস্তারিত', 'Details'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                DetailRows([
                  (
                    context.tr('দাম', 'Price'),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: money(l['price_per_unit'], lang), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: KColors.green)),
                      TextSpan(text: ' / $unit ${toBool(l['is_negotiable']) ? '(${context.tr('আলোচনাযোগ্য', 'negotiable')})' : ''}'),
                    ])),
                  ),
                  (context.tr('বিক্রির জন্য আছে', 'Available'), Text('${fmtNum(l['quantity_available'], lang)} / ${fmtNum(l['quantity'], lang)} $unit')),
                  if (l['min_order_quantity'] != null) (context.tr('সর্বনিম্ন অর্ডার', 'Minimum order'), Text('${fmtNum(l['min_order_quantity'], lang)} $unit')),
                  (context.tr('ফসল কাটার তারিখ', 'Harvest date'), Text(date(l['harvest_date'], lang))),
                  (context.tr('অবস্থা', 'Status'), Align(alignment: Alignment.centerLeft, child: StatusBadge('listingStatus', l['status']))),
                ]),
                if ((l['description'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(l['description'].toString())),
              ]),
            ),
            SectionCard(
              title: context.tr('বিক্রেতা', 'Seller'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  UserAvatar(src: l['farmer_photo'], name: l['farmer_name']?.toString(), size: 48),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(child: Text(l['farmer_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                        const SizedBox(width: 4),
                        VerifiedBadge(l['farmer_verification']),
                      ]),
                      Stars(value: l['farmer_rating'], count: l['farmer_review_count']),
                    ]),
                  ),
                ]),
                if (isBuyer && active) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: Text(context.tr('কৃষককে বার্তা পাঠান', 'Message the farmer')),
                    onPressed: () => _messageFarmer(context, l),
                  ),
                ],
              ]),
            ),
            SectionCard(
              title: context.tr('ক্রয় প্রস্তাব', 'Purchase offer'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (isOwner) ...[
                  Text(context.tr('এই বিজ্ঞাপনে ${fmtNum(l['pending_offers'] ?? 0, lang)}টি প্রস্তাব অপেক্ষায় আছে।',
                      '${fmtNum(l['pending_offers'] ?? 0, lang)} offer(s) waiting on this listing.')),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: () => push(context, const OffersScreen()), child: Text(context.tr('প্রস্তাবগুলো দেখুন', 'View offers'))),
                ] else if (!auth.loggedIn) ...[
                  Text(context.tr('প্রস্তাব দিতে ক্রেতা হিসেবে লগইন করুন।', 'Log in as a buyer to make an offer.')),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: () => push(context, const LoginScreen()), child: Text(context.tr('লগইন', 'Log in'))),
                ] else if (!isBuyer)
                  InfoBox(context.tr('শুধু ক্রেতা অ্যাকাউন্ট থেকে প্রস্তাব দেওয়া যায়।', 'Only buyer accounts can make offers.'))
                else if (!active)
                  InfoBox(context.tr('এই ফসলটি এখন বিক্রির জন্য নেই।', 'This crop is not available for sale now.'), tone: Tone.amber)
                else if (pendingOffer != null) ...[
                  InfoBox(
                    '${context.tr('আপনার প্রস্তাব অপেক্ষায় আছে', 'Your offer is waiting')}: ${fmtNum(pendingOffer['quantity'], lang)} × ${money(pendingOffer['offered_price_per_unit'], lang)} = ${money(pendingOffer['total_amount'], lang)}',
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      if (!await confirmDialog(context, message: context.trr('প্রস্তাবটি প্রত্যাহার করবেন?', 'Withdraw this offer?'))) return;
                      if (!context.mounted) return;
                      final res = await runAction(context, () => Api.patch('/offers/${pendingOffer['id']}/withdraw'));
                      if (res != null) onChanged();
                    },
                    child: Text(context.tr('প্রস্তাব প্রত্যাহার করুন', 'Withdraw offer')),
                  ),
                ] else
                  _OfferForm(listing: l, onDone: onChanged),
                if (myOffers.isNotEmpty) ...[
                  const Divider(height: 24),
                  for (final o in myOffers)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(child: Text('${fmtNum(o['quantity'], lang)} × ${money(o['offered_price_per_unit'], lang)}')),
                        StatusBadge('offerStatus', o['status']),
                      ]),
                    ),
                ],
              ]),
            ),
            SectionCard(
              title: context.tr('এই ফসলের সাম্প্রতিক বাজারদর', 'Recent market prices for this crop'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (prices.isEmpty)
                  Text(context.tr('এই ফসলের কোনো বাজারদর যোগ করা হয়নি।', 'No market prices added for this crop.'), style: const TextStyle(color: KColors.muted)),
                for (final p in prices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(p['market_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${pick(p, 'district', lang)} · ${date(p['price_date'], lang)}'),
                    trailing: Text('${money(p['min_price'], lang)} – ${money(p['max_price'], lang)}\n/${label('unit', p['unit'], lang)}', textAlign: TextAlign.right),
                  ),
                const PriceSourceNote(),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _messageFarmer(BuildContext context, Map<String, dynamic> l) async {
    final controller = TextEditingController();
    final body = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('কৃষককে বার্তা পাঠান', 'Message the farmer')),
        content: TextField(
          controller: controller,
          maxLines: 4,
          maxLength: 2000,
          autofocus: true,
          decoration: InputDecoration(hintText: ctx.tr('যেমন: ফসল কবে নেওয়া যাবে?', 'e.g. When can I collect the crop?')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('বাতিল', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: Text(ctx.tr('পাঠান', 'Send'))),
        ],
      ),
    );
    controller.dispose();
    if (body == null || body.isEmpty || !context.mounted) return;
    final res = await runAction(context, () => Api.post('/conversations', {'listing_id': l['id'], 'body': body}));
    if (res != null && context.mounted) push(context, ThreadScreen(id: toInt(res.map['conversation_id'])));
  }
}

class PriceSourceNote extends StatelessWidget {
  const PriceSourceNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        context.tr('দাম অ্যাডমিনের দেওয়া; এটি সরকারি লাইভ তথ্য নয়।', 'Prices are entered by administrators; this is not a live government feed.'),
        style: const TextStyle(fontSize: 12, color: KColors.muted),
      ),
    );
  }
}

class _OfferForm extends StatefulWidget {
  const _OfferForm({required this.listing, required this.onDone});
  final Map<String, dynamic> listing;
  final VoidCallback onDone;

  @override
  State<_OfferForm> createState() => _OfferFormState();
}

class _OfferFormState extends State<_OfferForm> {
  late final _qty = TextEditingController(text: _clean(widget.listing['min_order_quantity']));
  late final _price = TextEditingController(text: _clean(widget.listing['price_per_unit']));
  final _message = TextEditingController();
  bool _busy = false;
  Map<String, String> _errors = {};

  static String _clean(dynamic v) {
    final n = toNum(v);
    if (n == null) return '';
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _errors = {};
    });
    try {
      final res = await Api.post('/listings/${widget.listing['id']}/offers', {
        'quantity': _qty.text.trim(),
        'offered_price_per_unit': _price.text.trim(),
        'message': _message.text.trim(),
      });
      if (!mounted) return;
      showToast(context, res.message);
      widget.onDone();
    } on ApiException catch (e) {
      setState(() => _errors = e.errors);
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.listing;
    final lang = context.lang;
    final unit = label('unit', l['unit'], lang);
    final negotiable = toBool(l['is_negotiable']);
    final total = (toNum(_qty.text) ?? 0) * (toNum(_price.text) ?? 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KTextField(
        controller: _qty,
        label: '${context.tr('পরিমাণ', 'Quantity')} ($unit)',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        helper: '${context.tr('সর্বোচ্চ', 'Max')}: ${fmtNum(l['quantity_available'], lang)}${l['min_order_quantity'] != null ? ' · ${context.tr('সর্বনিম্ন', 'Min')}: ${fmtNum(l['min_order_quantity'], lang)}' : ''}',
        error: _errors['quantity'],
        onChanged: (_) => setState(() {}),
      ),
      KTextField(
        controller: _price,
        label: '${context.tr('প্রস্তাবিত দাম', 'Your price')} (৳/$unit)',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        enabled: negotiable,
        helper: negotiable ? context.tr('দাম আলোচনাযোগ্য', 'Price is negotiable') : context.tr('নির্ধারিত দাম', 'Fixed price'),
        error: _errors['offered_price_per_unit'],
        onChanged: (_) => setState(() {}),
      ),
      KTextField(controller: _message, label: context.tr('কৃষকের জন্য বার্তা (ঐচ্ছিক)', 'Message to the farmer (optional)'), maxLines: 3, maxLength: 1000),
      Text.rich(TextSpan(children: [
        TextSpan(text: '${context.tr('মোট', 'Total')}: '),
        TextSpan(text: money(total, lang), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      ])),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : Text(context.tr('প্রস্তাব পাঠান', 'Send offer')),
      ),
    ]);
  }
}
