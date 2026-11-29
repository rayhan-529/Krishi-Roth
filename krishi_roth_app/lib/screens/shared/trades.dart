import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/delivery_map.dart';
import '../../widgets/review_sheet.dart';
import '../../widgets/ui.dart';
import '../farmer/my_listings.dart' show StatusTabs;
import '../home_shell.dart';
import '../routes.dart';
import 'wallet_screen.dart';

/// Transaction history for farmers and buyers.
class TradesScreen extends StatefulWidget {
  const TradesScreen({super.key});

  @override
  State<TradesScreen> createState() => _TradesScreenState();
}

class _TradesScreenState extends State<TradesScreen> {
  String _status = '';
  Key _key = UniqueKey();

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final me = context.watch<AuthController>().userId;
    return Scaffold(
      appBar: kAppBar(context, context.tr('লেনদেনের ইতিহাস', 'Transaction history')),
      body: Column(children: [
        StatusTabs(
          tabs: [('', context.tr('সব', 'All')), for (final o in labelOptions('tradeStatus', lang)) (o.key, o.value)],
          active: _status,
          onChanged: (s) => setState(() => _status = s),
        ),
        Expanded(
          child: PagedList(
            key: ValueKey('$_status$_key'),
            fetch: (page) => Api.get('/trades', {'status': _status, 'page': page}),
            itemBuilder: (context, t, _) {
              final isBuyer = me == toInt(t['buyer_id']);
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () async {
                    await push(context, TradeDetailsScreen(id: toInt(t['id'])));
                    setState(() => _key = UniqueKey());
                  },
                  child: Row(children: [
                    SizedBox(width: 80, height: 92, child: NetImage(t['cover_image'], iconSize: 26)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text('${pick(t, 'crop', lang)}  #${fmtNum(t['id'], lang, maxFraction: 0)}', style: const TextStyle(fontWeight: FontWeight.w700))),
                            StatusBadge('tradeStatus', t['status']),
                          ]),
                          const SizedBox(height: 4),
                          Text('${fmtNum(t['quantity'], lang)} ${label('unit', t['unit'], lang)} × ${money(t['price_per_unit'], lang)} = ${money(t['total_amount'], lang)}', style: const TextStyle(fontSize: 13)),
                          Text(
                            '${isBuyer ? context.tr('কৃষক', 'Farmer') : context.tr('ক্রেতা', 'Buyer')}: ${isBuyer ? t['farmer_name'] : t['buyer_name']} · ${date(t['updated_at'], lang)}',
                            style: const TextStyle(fontSize: 12, color: KColors.muted),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              );
            },
            empty: EmptyView(
              icon: Icons.handshake_outlined,
              title: context.tr('কোনো লেনদেন নেই', 'No transactions'),
              text: context.tr('প্রস্তাব গৃহীত হলে লেনদেন এখানে দেখা যাবে।', 'Trades appear here when an offer is accepted.'),
            ),
          ),
        ),
      ]),
    );
  }
}

const _steps = ['payment_pending', 'payment_confirmed', 'delivery_pending', 'completed'];

/// One trade: progress steps, the next action for this user, history, contacts and review.
class TradeDetailsScreen extends StatefulWidget {
  const TradeDetailsScreen({super.key, required this.id});
  final int id;

  @override
  State<TradeDetailsScreen> createState() => _TradeDetailsScreenState();
}

class _TradeDetailsScreenState extends State<TradeDetailsScreen> {
  Map<String, dynamic>? _t;
  Object? _error;
  bool _busy = false;
  String _deliveryMethod = 'farmer_delivery';
  String _deliveryDate = '';
  final _address = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await Api.get('/trades/${widget.id}');
      if (mounted) setState(() => _t = res.map);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String action, [Map<String, dynamic> extra = const {}]) async {
    setState(() => _busy = true);
    final res = await runAction(context, () => Api.patch('/trades/${widget.id}', {'action': action, ...extra}));
    if (res != null) await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _withReason(String action, String title, String message, String reasonLabel) async {
    final reason = await reasonDialog(context, title: title, message: message, reasonLabel: reasonLabel);
    if (reason != null) await _act(action, {'reason': reason});
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _t == null) return Scaffold(appBar: AppBar(), body: ErrorView(error: _error!, onRetry: _load));
    if (_t == null) return Scaffold(appBar: AppBar(), body: const Loader());

    final t = _t!;
    final lang = context.lang;
    final auth = context.watch<AuthController>();
    final me = auth.userId;
    final isBuyer = me == toInt(t['buyer_id']);
    final isFarmer = me == toInt(t['farmer_id']);
    final status = t['status']?.toString() ?? '';
    final unit = label('unit', t['unit'], lang);
    final other = isBuyer
        ? (name: t['farmer_name'], photo: t['farmer_photo'], verification: t['farmer_verification'], phone: t['farmer_phone'], email: t['farmer_email'], role: context.tr('কৃষক', 'Farmer'))
        : (name: t['buyer_name'], photo: t['buyer_photo'], verification: t['buyer_verification'], phone: t['buyer_phone'], email: t['buyer_email'], role: context.tr('ক্রেতা', 'Buyer'));
    final otherName = other.name?.toString() ?? '';
    final escrowAmount = money(t['escrow_amount'] ?? t['total_amount'], lang);

    return Scaffold(
      appBar: AppBar(title: Text('${context.tr('লেনদেন', 'Trade')} #${fmtNum(t['id'], lang, maxFraction: 0)}')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Row(children: [
            Expanded(child: Text(pick(t, 'crop', lang), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            StatusBadge('tradeStatus', status),
          ]),
          const SizedBox(height: 10),
          _SafeTradeBox(trade: t, isBuyer: isBuyer, isFarmer: isFarmer),
          if (!['cancelled', 'disputed'].contains(status)) _Progress(status: status),
          SectionCard(
            title: context.tr('পরবর্তী ধাপ', 'Next step'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (status == 'payment_pending' && isBuyer) _PayFromWallet(trade: t, busy: _busy, onPay: () => _act('pay_escrow')),
              if (status == 'payment_pending' && isFarmer)
                Text(context.tr('ক্রেতা সেফ ট্রেডে টাকা জমা দিলে আপনাকে জানানো হবে। টাকা জমা হওয়ার আগে ফসল পাঠাবেন না।', 'You will be notified when the buyer pays into Safe Trade. Do not send the crop before that.')),
              if (status == 'payment_confirmed' && isFarmer) ...[
                Text(context.tr('ফসল পাঠানোর তথ্য দিন।', 'Enter the delivery details.')),
                const SizedBox(height: 10),
                SelectField(label: context.tr('ডেলিভারি পদ্ধতি', 'Delivery method'), value: _deliveryMethod, options: labelOptions('deliveryMethod', lang), onChanged: (v) => setState(() => _deliveryMethod = v)),
                DateField(label: context.tr('সম্ভাব্য তারিখ', 'Expected date'), value: _deliveryDate, onChanged: (v) => setState(() => _deliveryDate = v)),
                KTextField(controller: _address, label: context.tr('ডেলিভারির ঠিকানা', 'Delivery address'), maxLength: 255),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _act('start_delivery', {
                            'delivery_method': _deliveryMethod,
                            'delivery_address': _address.text.trim(),
                            'expected_delivery_date': _deliveryDate,
                          }),
                  child: Text(context.tr('ফসল পাঠানো শুরু', 'Start delivery')),
                ),
              ],
              if (status == 'payment_confirmed' && isBuyer) Text(context.tr('কৃষক ফসল পাঠানোর প্রস্তুতি নিচ্ছেন।', 'The farmer is preparing the delivery.')),
              if (status == 'delivery_pending' && isBuyer) ...[
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (await confirmDialog(context,
                              danger: false,
                              message: context.trr(
                                'আপনি কি ফসল ঠিকঠাক পেয়েছেন? নিশ্চিত করলে সেফ ট্রেডের $escrowAmount কৃষককে দেওয়া হবে। এটা আর ফেরানো যাবে না।',
                                'Did you receive the crop in good order? Confirming pays $escrowAmount from Safe Trade to the farmer. This cannot be undone.',
                              ))) {
                            await _act('confirm_receipt');
                          }
                        },
                  child: Text(context.tr('ফসল পেয়েছি, টাকা ছেড়ে দিন', 'I received the crop, release payment')),
                ),
                if (t['auto_release_at'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      context.tr('সমস্যা থাকলে ${dateTime(t['auto_release_at'], lang)}-এর আগে অভিযোগ করুন। তা না হলে টাকা স্বয়ংক্রিয়ভাবে কৃষকের কাছে যাবে।',
                          'If something is wrong, report it before ${dateTime(t['auto_release_at'], lang)}. Otherwise the money is released to the farmer automatically.'),
                      style: const TextStyle(fontSize: 12, color: KColors.muted),
                    ),
                  ),
              ],
              if (status == 'delivery_pending' && isFarmer) Text(context.tr('ক্রেতার প্রাপ্তি নিশ্চিতকরণের অপেক্ষায়।', 'Waiting for the buyer to confirm receipt.')),
              if (status == 'completed') ...[
                InfoBox(context.tr('লেনদেন সম্পন্ন হয়েছে।', 'This trade is complete.'), tone: Tone.green, icon: Icons.check_circle_outline),
                if (toBool(t['can_review']))
                  FilledButton.icon(
                    icon: const Icon(Icons.star_outline),
                    label: Text(context.tr('$otherName-কে রেটিং দিন', 'Rate $otherName')),
                    onPressed: () async {
                      if (await showReviewSheet(context, tradeId: toInt(t['id']), otherName: otherName)) _load();
                    },
                  ),
              ],
              if (status == 'cancelled') InfoBox('${context.tr('লেনদেনটি বাতিল হয়েছে', 'This trade was cancelled')}: ${t['cancel_reason'] ?? ''}', tone: Tone.amber),
              if (status == 'disputed') InfoBox(context.tr('এই লেনদেনে অভিযোগ চলছে। অ্যাডমিন সিদ্ধান্ত দেবেন।', 'This trade is under dispute. An administrator will decide.'), tone: Tone.amber),
              if (isBuyer || isFarmer)
                Wrap(spacing: 8, children: [
                  if (status == 'payment_pending' || (status == 'payment_confirmed' && isFarmer))
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: KColors.red),
                      onPressed: _busy
                          ? null
                          : () => _withReason(
                                'cancel',
                                context.trr('লেনদেন বাতিল', 'Cancel trade'),
                                t['escrow_status'] == 'held'
                                    ? context.trr('লেনদেন বাতিল করবেন? ক্রেতার জমা দেওয়া টাকা তাঁর ওয়ালেটে ফেরত যাবে।', "Cancel this trade? The buyer's money goes back to their wallet.")
                                    : context.trr('লেনদেন বাতিল করবেন? ফসলের পরিমাণ আবার বিজ্ঞাপনে ফিরে যাবে।', 'Cancel this trade? The quantity goes back to the listing.'),
                                context.trr('কারণ', 'Reason'),
                              ),
                      child: Text(context.tr('লেনদেন বাতিল', 'Cancel trade')),
                    ),
                  if (['payment_pending', 'payment_confirmed', 'delivery_pending'].contains(status))
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _withReason(
                                'dispute',
                                context.trr('অভিযোগ করুন', 'Open a dispute'),
                                context.trr('সমস্যা হলে অভিযোগ করুন। অ্যাডমিন দুই পক্ষের কথা শুনে সিদ্ধান্ত দেবেন।', 'If there is a problem, open a dispute. An administrator will decide.'),
                                context.trr('কী সমস্যা হয়েছে', 'What went wrong'),
                              ),
                      child: Text(context.tr('অভিযোগ করুন', 'Report a problem')),
                    ),
                ]),
            ]),
          ),
          if (status != 'cancelled' && (isBuyer || isFarmer))
            DeliveryMap(key: ValueKey('map-$status'), trade: t, me: me),
          SectionCard(
            title: context.tr('লেনদেনের বিবরণ', 'Trade details'),
            child: DetailRows([
              (context.tr('ফসল', 'Crop'), Text('${pick(t, 'crop', lang)} ${(t['variety'] ?? '').toString().isNotEmpty ? '(${t['variety']})' : ''}')),
              (context.tr('পরিমাণ', 'Quantity'), Text('${fmtNum(t['quantity'], lang)} $unit')),
              (context.tr('দর', 'Rate'), Text('${money(t['price_per_unit'], lang)}/$unit')),
              (context.tr('মোট', 'Total'), Text(money(t['total_amount'], lang), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: KColors.green))),
              (context.tr('ফসলের এলাকা', 'Crop location'), Text('${(t['upazila'] ?? '').toString().isNotEmpty ? '${t['upazila']}, ' : ''}${pick(t, 'district', lang)}')),
              if (t['payment_method'] != null)
                (context.tr('মূল্য পরিশোধ', 'Payment'), Text('${label('paymentMethod', t['payment_method'], lang)} ${t['payment_reference'] != null ? '(${t['payment_reference']})' : ''}')),
              if (t['delivery_method'] != null)
                (context.tr('ডেলিভারি', 'Delivery'), Text('${label('deliveryMethod', t['delivery_method'], lang)}${t['expected_delivery_date'] != null ? ' · ${date(t['expected_delivery_date'], lang)}' : ''}')),
              if ((t['delivery_address'] ?? '').toString().isNotEmpty) (context.tr('ঠিকানা', 'Address'), Text(t['delivery_address'].toString())),
              (context.tr('শুরু', 'Started'), Text(dateTime(t['created_at'], lang))),
            ]),
          ),
          if (!auth.isAdmin)
            SectionCard(
              title: other.role,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  UserAvatar(src: other.photo, name: otherName, size: 44),
                  const SizedBox(width: 10),
                  Expanded(child: Text(otherName, style: const TextStyle(fontWeight: FontWeight.w700))),
                  VerifiedBadge(other.verification),
                ]),
                if ((other.phone ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.phone_outlined),
                    label: Text(other.phone.toString()),
                    onPressed: () => launchUrl(Uri(scheme: 'tel', path: other.phone.toString())),
                  ),
                ],
                if ((other.email ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(other.email.toString(), style: const TextStyle(color: KColors.muted))),
              ]),
            ),
          SectionCard(
            title: context.tr('ইতিহাস', 'History'),
            child: Column(children: [
              for (final h in asMapList(t['history']))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.radio_button_checked, size: 18, color: KColors.green),
                  title: Text(label('tradeStatus', h['to_status'], lang), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${dateTime(h['created_at'], lang)} · ${h['changed_by_name'] ?? ''}${(h['note'] ?? '').toString().isNotEmpty ? '\n${h['note']}' : ''}'),
                ),
            ]),
          ),
          for (final r in asMapList(t['reviews']))
            SectionCard(
              title: context.tr('রিভিউ', 'Review'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Stars(value: r['rating'], count: 1),
                Text(toInt(r['reviewer_id']) == me ? context.tr('আপনার রিভিউ', 'Your review') : otherName, style: const TextStyle(fontSize: 12, color: KColors.muted)),
                if ((r['comment'] ?? '').toString().isNotEmpty) Text(r['comment'].toString()),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final current = _steps.indexOf(status);
    final steps = [
      (label('offerStatus', 'accepted', lang), true),
      for (var i = 0; i < _steps.length; i++) (label('tradeStatus', _steps[i], lang), current >= i && current != -1),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Row(children: [
          for (final (text, done) in steps)
            Expanded(
              child: Column(children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: done ? KColors.green : KColors.greySoft,
                  child: done ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                ),
                const SizedBox(height: 4),
                Text(text, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 10, color: done ? KColors.text : KColors.muted)),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Where the money is right now, in one glance.
class _SafeTradeBox extends StatelessWidget {
  const _SafeTradeBox({required this.trade, required this.isBuyer, required this.isFarmer});
  final Map<String, dynamic> trade;
  final bool isBuyer;
  final bool isFarmer;

  @override
  Widget build(BuildContext context) {
    final t = trade;
    final lang = context.lang;
    final amount = money(t['escrow_amount'] ?? t['total_amount'], lang);
    final escrow = t['escrow_status']?.toString();
    String? text;
    if (escrow == 'held') {
      text = isFarmer
          ? context.tr('ক্রেতার $amount কৃষি রথে নিরাপদে জমা আছে। ক্রেতা ফসল পেয়েছেন নিশ্চিত করলে টাকা আপনার ওয়ালেটে আসবে।', "The buyer's $amount is held safely by Krishi Roth. It reaches your wallet when the buyer confirms receipt.")
          : context.tr('আপনার $amount কৃষি রথে নিরাপদে জমা আছে। ফসল হাতে পেয়ে নিশ্চিত করলে তবেই কৃষক টাকা পাবেন।', 'Your $amount is held safely by Krishi Roth. The farmer is paid only after you confirm receipt.');
    } else if (escrow == 'released') {
      text = context.tr('$amount কৃষকের ওয়ালেটে দেওয়া হয়েছে।', "$amount was paid to the farmer's wallet.");
    } else if (escrow == 'refunded') {
      text = context.tr('$amount ক্রেতার ওয়ালেটে ফেরত দেওয়া হয়েছে।', "$amount was refunded to the buyer's wallet.");
    } else if (t['status'] == 'payment_pending') {
      text = isBuyer
          ? context.tr('ওয়ালেট থেকে টাকা দিন। টাকা কৃষি রথে জমা থাকবে, ফসল পেলে তবেই কৃষক পাবেন।', 'Pay from your wallet. Krishi Roth holds the money and pays the farmer only after you receive the crop.')
          : context.tr('ক্রেতার টাকা জমা দেওয়ার অপেক্ষায়।', 'Waiting for the buyer to pay into Safe Trade.');
    }
    if (text == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: KColors.greenSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: KColors.green.withValues(alpha: 0.3))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.shield_outlined, color: KColors.green),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${context.tr('সেফ ট্রেড', 'Safe Trade')} · ${label('escrowStatus', escrow ?? 'none', lang)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(text),
          ]),
        ),
      ]),
    );
  }
}

/// Buyer's payment step: shows the wallet balance and pays the trade into escrow.
class _PayFromWallet extends StatelessWidget {
  const _PayFromWallet({required this.trade, required this.busy, required this.onPay});
  final Map<String, dynamic> trade;
  final bool busy;
  final Future<void> Function() onPay;

  @override
  Widget build(BuildContext context) {
    return FetchBuilder(
      inline: true,
      fetch: () => Api.get('/wallet'),
      builder: (context, res, reload) {
        final lang = context.lang;
        final available = toNum(asMap(res.map['wallet'])['available']) ?? 0;
        final total = toNum(trade['total_amount']) ?? 0;
        final enough = available >= total;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: Text(context.tr('দিতে হবে', 'To pay'))), Text(money(total, lang), style: const TextStyle(fontWeight: FontWeight.w800))]),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: Text(context.tr('ওয়ালেটে আছে', 'Wallet balance'))),
            Text(money(available, lang), style: TextStyle(fontWeight: FontWeight.w800, color: enough ? KColors.green : KColors.red)),
          ]),
          const SizedBox(height: 10),
          if (enough)
            FilledButton.icon(
              icon: const Icon(Icons.shield_outlined),
              label: Text(context.tr('${money(total, lang)} সেফ ট্রেডে দিন', 'Pay ${money(total, lang)} with Safe Trade')),
              onPressed: busy
                  ? null
                  : () async {
                      if (await confirmDialog(context,
                          danger: false,
                          title: context.trr('সেফ ট্রেডে টাকা দিন', 'Pay into Safe Trade'),
                          confirmText: context.trr('হ্যাঁ, টাকা দিন', 'Yes, pay'),
                          message: context.trr(
                            '${money(total, lang)} আপনার ওয়ালেট থেকে কেটে কৃষি রথে জমা থাকবে। ফসল পেয়ে নিশ্চিত করলে কৃষক পাবেন।',
                            '${money(total, lang)} will be taken from your wallet and held by Krishi Roth. The farmer gets it after you confirm receipt.',
                          ))) {
                        await onPay();
                      }
                    },
            )
          else ...[
            InfoBox(context.tr('আরও ${money(total - available, lang)} দরকার।', 'You need ${money(total - available, lang)} more.'), tone: Tone.amber),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(context.tr('ব্যালেন্স যোগ করুন', 'Add balance')),
              onPressed: () async {
                await push(context, const WalletScreen());
                reload();
              },
            ),
          ],
        ]);
      },
    );
  }
}
