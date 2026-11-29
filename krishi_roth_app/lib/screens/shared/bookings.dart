import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/value_labels.dart';
import '../../widgets/review_sheet.dart';
import '../../widgets/ui.dart';
import '../farmer/my_listings.dart' show StatusTabs;
import '../home_shell.dart';
import '../routes.dart';

const bookingIcons = {
  'labour': Icons.groups_rounded,
  'harvester': Icons.grass_rounded,
  'tractor': Icons.agriculture_rounded,
  'transport': Icons.local_shipping_rounded,
};

/// Booking history: requests I sent (farmers/buyers) or received (providers).
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key, this.isTab = false});
  final bool isTab;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  String _status = '';
  Key _key = UniqueKey();

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final auth = context.watch<AuthController>();
    final isProvider = auth.isProvider;
    final as = isProvider ? 'provider' : 'requester';
    return Scaffold(
      appBar: kAppBar(context, isProvider ? context.tr('বুকিং অনুরোধ', 'Booking requests') : context.tr('আমার বুকিং', 'My bookings')),
      body: Column(children: [
        StatusTabs(
          tabs: [('', context.tr('সব', 'All')), for (final o in labelOptions('bookingStatus', lang)) (o.key, o.value)],
          active: _status,
          onChanged: (s) => setState(() => _status = s),
        ),
        Expanded(
          child: PagedList(
            key: ValueKey('$_status$_key'),
            fetch: (page) => Api.get('/bookings', {'as': as, 'status': _status, 'page': page}),
            itemBuilder: (context, b, _) {
              final mine = toInt(b['requester_id']) == auth.userId;
              final name = [
                label('bookingType', b['booking_type'], lang),
                if ((b['machine_name'] ?? '').toString().isNotEmpty) b['machine_name'],
                if ((b['vehicle_name'] ?? '').toString().isNotEmpty) b['vehicle_name'],
              ].join(': ');
              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.all(12),
                  leading: CircleAvatar(backgroundColor: KColors.greenSoft, child: Icon(bookingIcons[b['booking_type']] ?? Icons.event, color: KColors.green)),
                  title: Row(children: [Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700))), StatusBadge('bookingStatus', b['status'])]),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${date(b['start_date'], lang)} – ${date(b['end_date'], lang)} (${context.tr('${fmtNum(b['days'], lang)} দিন', '${fmtNum(b['days'], lang)} days')}) · ${pick(b, 'work_district', lang)}'),
                    Text(
                      '${mine ? '${context.tr('সেবাদাতা', 'Provider')}: ${b['provider_name']}' : '${context.tr('অনুরোধকারী', 'Requested by')}: ${b['requester_name']}'}'
                      '${b['estimated_total'] != null ? ' · ${context.tr('আনুমানিক', 'Est.')} ${money(b['estimated_total'], lang)}' : ''}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ]),
                  onTap: () async {
                    await push(context, BookingDetailsScreen(id: toInt(b['id'])));
                    setState(() => _key = UniqueKey());
                  },
                ),
              );
            },
            empty: EmptyView(icon: Icons.event_note_outlined, title: context.tr('কোনো বুকিং নেই', 'No bookings')),
          ),
        ),
      ]),
    );
  }
}

class BookingDetailsScreen extends StatefulWidget {
  const BookingDetailsScreen({super.key, required this.id});
  final int id;

  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen> {
  Map<String, dynamic>? _b;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Api.get('/bookings/${widget.id}');
      if (mounted) setState(() => _b = res.map);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String action, [String? note]) async {
    setState(() => _busy = true);
    final res = await runAction(context, () => Api.patch('/bookings/${widget.id}', {'action': action, if (note != null) 'note': note}));
    if (res != null) await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _confirmAct(String action, String message) async {
    if (await confirmDialog(context, message: message, danger: false)) await _act(action);
  }

  Future<void> _reasonAct(String action, String title) async {
    final reason = await reasonDialog(context, title: title, reasonLabel: context.trr('কারণ', 'Reason'));
    if (reason != null) await _act(action, reason);
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _b == null) return Scaffold(appBar: AppBar(), body: ErrorView(error: _error!, onRetry: _load));
    if (_b == null) return Scaffold(appBar: AppBar(), body: const Loader());
    final b = _b!;
    final lang = context.lang;
    final auth = context.watch<AuthController>();
    final isProvider = toInt(b['provider_id']) == auth.userId;
    final isRequester = toInt(b['requester_id']) == auth.userId;
    final status = b['status']?.toString() ?? '';
    final other = isProvider
        ? (name: b['requester_name'], photo: b['requester_photo'], verification: b['requester_verification'], phone: b['requester_phone'], role: context.tr('অনুরোধকারী', 'Requested by'))
        : (name: b['provider_name'], photo: b['provider_photo'], verification: b['provider_verification'], phone: b['provider_phone'], role: context.tr('সেবাদাতা', 'Provider'));
    final otherName = other.name?.toString() ?? '';

    final actions = <Widget>[
      if (isProvider && status == 'pending') ...[
        FilledButton(onPressed: _busy ? null : () => _confirmAct('accept', context.trr('এই তারিখে কাজটি নেবেন?', 'Accept this job for these dates?')), child: Text(context.tr('গ্রহণ করুন', 'Accept'))),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: KColors.red),
          onPressed: _busy ? null : () => _reasonAct('reject', context.trr('অনুরোধটি বাতিল করবেন?', 'Reject this request?')),
          child: Text(context.tr('প্রত্যাখ্যান', 'Reject')),
        ),
      ],
      if (isProvider && status == 'accepted')
        FilledButton(onPressed: _busy ? null : () => _confirmAct('start', context.trr('কাজ শুরু হয়েছে?', 'Has the work started?')), child: Text(context.tr('কাজ শুরু', 'Start work'))),
      if ((isProvider || isRequester) && ['accepted', 'in_progress'].contains(status))
        FilledButton(onPressed: _busy ? null : () => _confirmAct('complete', context.trr('কাজটি শেষ হয়েছে?', 'Is the work finished?')), child: Text(context.tr('কাজ সম্পন্ন', 'Mark completed'))),
      if ((isRequester && ['pending', 'accepted'].contains(status)) || (isProvider && status == 'accepted'))
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: KColors.red),
          onPressed: _busy ? null : () => _reasonAct('cancel', context.trr('বুকিং বাতিল করবেন?', 'Cancel this booking?')),
          child: Text(context.tr('বাতিল করুন', 'Cancel booking')),
        ),
      if (toBool(b['can_review']))
        FilledButton.icon(
          icon: const Icon(Icons.star_outline),
          label: Text(context.tr('রেটিং দিন', 'Rate')),
          onPressed: () async {
            if (await showReviewSheet(context, bookingId: toInt(b['id']), otherName: otherName)) _load();
          },
        ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text('${context.tr('বুকিং', 'Booking')} #${fmtNum(b['id'], lang, maxFraction: 0)}')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Row(children: [
            Icon(bookingIcons[b['booking_type']] ?? Icons.event, color: KColors.green),
            const SizedBox(width: 8),
            Expanded(child: Text(label('bookingType', b['booking_type'], lang), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            StatusBadge('bookingStatus', status),
          ]),
          const SizedBox(height: 12),
          SectionCard(
            title: context.tr('বিবরণ', 'Details'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              DetailRows([
                if (b['machine_name'] != null) (context.tr('যন্ত্র', 'Machine'), Text(b['machine_name'].toString())),
                if (b['vehicle_name'] != null) (context.tr('যানবাহন', 'Vehicle'), Text('${b['vehicle_name']} (${label('vehicleType', b['vehicle_type'], lang)})')),
                (context.tr('তারিখ', 'Dates'), Text('${date(b['start_date'], lang)} – ${date(b['end_date'], lang)} (${context.tr('${fmtNum(b['days'], lang)} দিন', '${fmtNum(b['days'], lang)} days')})')),
                (
                  context.tr('কাজের এলাকা', 'Work area'),
                  Text([b['work_address'], b['work_upazila'], pick(b, 'work_district', lang)].where((s) => s != null && s.toString().isNotEmpty).join(', ')),
                ),
                if ((b['destination'] ?? '').toString().isNotEmpty) (context.tr('গন্তব্য', 'Destination'), Text(b['destination'].toString())),
                if (b['work_size'] != null) (context.tr('কাজের পরিমাণ', 'Work size'), Text('${fmtNum(b['work_size'], lang)} ${b['work_size_unit'] ?? ''}')),
                (context.tr('দর', 'Rate'), Text('${money(b['quoted_price'], lang)} ${label('machinePrice', b['price_unit'], lang)}')),
                if (b['estimated_total'] != null) (context.tr('আনুমানিক মোট', 'Estimated total'), Text(money(b['estimated_total'], lang), style: const TextStyle(fontWeight: FontWeight.w800))),
                (context.tr('অনুরোধের সময়', 'Requested'), Text(dateTime(b['created_at'], lang))),
              ]),
              if ((b['requester_note'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('“${b['requester_note']}”', style: const TextStyle(fontStyle: FontStyle.italic))),
              if ((b['provider_note'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${context.tr('সেবাদাতার নোট', 'Provider note')}: ${b['provider_note']}')),
              const SizedBox(height: 8),
              Text(
                context.tr('দাম আনুমানিক; চূড়ান্ত দাম দুই পক্ষ মিলে ঠিক করবেন। কৃষি রথ টাকা লেনদেন করে না।', 'The price is an estimate; both sides agree the final amount. Krishi Roth does not handle money.'),
                style: const TextStyle(fontSize: 12, color: KColors.muted),
              ),
            ]),
          ),
          if (actions.isNotEmpty || status == 'completed')
            SectionCard(
              title: context.tr('কাজ', 'Actions'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (status == 'completed') InfoBox(context.tr('বুকিং সম্পন্ন হয়েছে।', 'This booking is complete.'), tone: Tone.green, icon: Icons.check_circle_outline),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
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
                const SizedBox(height: 8),
                if ((other.phone ?? '').toString().isNotEmpty)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.phone_outlined),
                    label: Text(other.phone.toString()),
                    onPressed: () => launchUrl(Uri(scheme: 'tel', path: other.phone.toString())),
                  )
                else
                  Text(context.tr('বুকিং গৃহীত হলে ফোন নম্বর দেখা যাবে।', 'The phone number is shown once the booking is accepted.'), style: const TextStyle(fontSize: 12, color: KColors.muted)),
              ]),
            ),
          for (final r in asMapList(b['reviews']))
            SectionCard(
              title: context.tr('রিভিউ', 'Review'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Stars(value: r['rating'], count: 1),
                if ((r['comment'] ?? '').toString().isNotEmpty) Text(r['comment'].toString()),
              ]),
            ),
        ]),
      ),
    );
  }
}
