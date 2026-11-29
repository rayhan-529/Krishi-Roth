import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/lookup_data.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../auth/login_screen.dart';
import '../farmer/my_listings.dart' show StatusTabs;
import '../home_shell.dart';
import '../routes.dart';
import '../shared/bookings.dart';

/// Labour, harvester, tractor and transport search with booking (FR-08, FR-09).
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key, this.initial = 'labour', this.isTab = false});
  final String initial;
  final bool isTab;

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  late String _type = widget.initial;
  Map<String, dynamic> _filters = {'division_id': '', 'district_id': '', 'available_only': true, 'sort': 'rating'};

  @override
  Widget build(BuildContext context) {
    final lk = context.watch<Lookups>();
    final lang = context.lang;
    final path = switch (_type) { 'labour' => '/labour', 'transport' => '/transport', _ => '/machinery' };
    final params = {..._filters, if (_type == 'harvester' || _type == 'tractor') 'type': _type};
    return Scaffold(
      appBar: kAppBar(context, context.tr('শ্রমিক, যন্ত্র ও পরিবহন', 'Labour, machinery & transport')),
      body: Column(children: [
        StatusTabs(
          tabs: [for (final t in ['labour', 'harvester', 'tractor', 'transport']) (t, label('bookingType', t, lang))],
          active: _type,
          onChanged: (t) => setState(() => _type = t),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Expanded(
              child: PickerField(
                label: context.tr('জেলা', 'District'),
                value: '${_filters['district_id']}',
                placeholder: context.tr('সব জেলা', 'All districts'),
                options: [for (final d in lk.districtsOf(null, lang)) MapEntry('${d['id']}', Lookups.name(d, lang))],
                onChanged: (v) => setState(() => _filters = {..._filters, 'district_id': v}),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FilterChip(
                label: Text(context.tr('শুধু উপলব্ধ', 'Available')),
                selected: _filters['available_only'] == true,
                onSelected: (v) => setState(() => _filters = {..._filters, 'available_only': v}),
              ),
            ),
          ]),
        ),
        Expanded(
          child: PagedList(
            key: ValueKey('$_type${jsonEncode(_filters)}'),
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            fetch: (page) => Api.get(path, {...params, 'page': page}),
            itemBuilder: (context, row, _) => _ServiceCard(type: _type, row: row),
            empty: EmptyView(
              icon: Icons.search_off,
              title: _type == 'labour'
                  ? context.tr('কোনো শ্রমিক পাওয়া যায়নি', 'No workers found')
                  : _type == 'transport'
                      ? context.tr('কোনো যানবাহন পাওয়া যায়নি', 'No vehicles found')
                      : context.tr('কোনো যন্ত্র পাওয়া যায়নি', 'No machines found'),
              text: context.tr('অন্য জেলা বা ফিল্টার দিয়ে খুঁজুন।', 'Try another district or filter.'),
            ),
          ),
        ),
      ]),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.type, required this.row});
  final String type;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final r = row;
    final lang = context.lang;
    final isLabour = type == 'labour';
    final isTransport = type == 'transport';
    final title = r['name']?.toString() ?? '';
    final subtitle = isLabour
        ? (r['skills'] ?? '').toString()
        : isTransport
            ? '${label('vehicleType', r['vehicle_type'], lang)} · ${context.tr('ধারণক্ষমতা', 'Capacity')} ${fmtNum(r['capacity'], lang)} ${label('unit', r['capacity_unit'], lang)}'
            : [r['brand'], r['model'], if (r['horsepower'] != null) '${fmtNum(r['horsepower'], lang)} HP'].where((s) => s != null && s.toString().isNotEmpty).join(' · ');
    final price = isLabour ? r['daily_wage'] : isTransport ? r['price'] : r['rental_price'];
    final priceUnit = isLabour ? 'per_day' : r['price_unit'];
    final ownerName = (isLabour ? r['name'] : r['owner_name'])?.toString() ?? '';
    final available = toBool(r['is_available']);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 100,
            height: 110,
            child: NetImage(isLabour ? r['profile_photo'] : r['cover_image'], fallback: bookingIcons[type] ?? Icons.agriculture, iconSize: 36),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                  if (!available) Pill(context.tr('এখন ব্যস্ত', 'Busy now')),
                ]),
                if (subtitle.isNotEmpty) Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: KColors.muted)),
                Text.rich(TextSpan(children: [
                  TextSpan(text: money(price, lang), style: const TextStyle(fontWeight: FontWeight.w800, color: KColors.green, fontSize: 15)),
                  TextSpan(text: ' ${label('machinePrice', priceUnit, lang)}', style: const TextStyle(fontSize: 12, color: KColors.muted)),
                ])),
                Text('${(r['upazila'] ?? '').toString().isNotEmpty ? '${r['upazila']}, ' : ''}${pick(r, 'district', lang)}', style: const TextStyle(fontSize: 12, color: KColors.muted)),
                if (isLabour) Text('${context.tr('অভিজ্ঞতা', 'Experience')}: ${fmtNum(r['experience_years'], lang)} ${context.tr('বছর', 'years')}', style: const TextStyle(fontSize: 12)),
              ]),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Row(children: [
            UserAvatar(src: isLabour ? r['profile_photo'] : r['owner_photo'], name: ownerName, size: 30),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(ownerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                  const SizedBox(width: 3),
                  VerifiedBadge(isLabour ? r['verification_status'] : r['owner_verification'], size: 14),
                ]),
                Stars(value: r['average_rating'], count: r['review_count'], size: 12),
              ]),
            ),
            FilledButton(
              onPressed: available ? () => _book(context) : null,
              child: Text(context.tr('বুক করুন', 'Book now')),
            ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _book(BuildContext context) async {
    final auth = context.read<AuthController>();
    final allowed = auth.isFarmer || (type == 'transport' && auth.isBuyer);
    if (!auth.loggedIn) {
      push(context, const LoginScreen());
      return;
    }
    if (!allowed) {
      showToast(context, context.trr('এই সেবাটি কৃষক অ্যাকাউন্ট থেকে বুক করা যায়।', 'This service can be booked from a farmer account.'), error: true);
      return;
    }
    final id = await push<int>(context, BookingFormScreen(type: type, target: row));
    if (id != null && context.mounted) push(context, BookingDetailsScreen(id: id));
  }
}

/// Booking request form (mirrors BookingModal.jsx). Pops with the new booking id.
class BookingFormScreen extends StatefulWidget {
  const BookingFormScreen({super.key, required this.type, required this.target});
  final String type;
  final Map<String, dynamic> target;

  @override
  State<BookingFormScreen> createState() => _BookingFormScreenState();
}

class _BookingFormScreenState extends State<BookingFormScreen> {
  String _start = todayBD(1);
  String _end = todayBD(1);
  String _districtId = '';
  final _upazila = TextEditingController();
  final _address = TextEditingController();
  final _destination = TextEditingController();
  final _size = TextEditingController();
  late final _sizeUnit = TextEditingController(text: widget.type == 'transport' ? 'kg' : 'bigha');
  final _note = TextEditingController();
  bool _busy = false;
  Map<String, String> _errors = {};

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthController>().user;
    if (user != null) {
      _districtId = user['district_id'] == null ? '' : '${user['district_id']}';
      _upazila.text = (user['upazila'] ?? '').toString();
    }
  }

  @override
  void dispose() {
    for (final c in [_upazila, _address, _destination, _size, _sizeUnit, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _errors = {};
    });
    final t = widget.target;
    final payload = <String, dynamic>{
      'booking_type': widget.type,
      if (widget.type == 'labour') 'labour_id': t['user_id'],
      if (widget.type == 'transport') 'transport_vehicle_id': t['id'],
      if (widget.type == 'harvester' || widget.type == 'tractor') 'machinery_id': t['id'],
      'start_date': _start,
      'end_date': _end,
      'work_district_id': _districtId,
      'work_upazila': _upazila.text.trim(),
      'work_address': _address.text.trim(),
      'destination': _destination.text.trim(),
      'work_size': _size.text.trim(),
      'work_size_unit': _sizeUnit.text.trim(),
      'requester_note': _note.text.trim(),
    };
    try {
      final res = await Api.post('/bookings', payload);
      if (!mounted) return;
      showToast(context, res.message);
      Navigator.pop(context, toInt(res.map['id']));
    } on ApiException catch (e) {
      setState(() => _errors = e.errors);
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final t = widget.target;
    final transport = widget.type == 'transport';
    final price = widget.type == 'labour' ? t['daily_wage'] : transport ? t['price'] : t['rental_price'];
    final unit = widget.type == 'labour' ? 'per_day' : t['price_unit'];
    return Scaffold(
      appBar: AppBar(title: Text('${context.tr('বুকিং অনুরোধ', 'Booking request')}: ${t['name'] ?? ''}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        InfoBox('${context.tr('দাম', 'Price')}: ${money(price, lang)} ${label('machinePrice', unit, lang)}', tone: Tone.green, icon: Icons.sell_outlined),
        Row(children: [
          Expanded(child: DateField(label: context.tr('শুরুর তারিখ', 'Start date'), value: _start, clearable: false, first: DateTime.now(), error: _errors['start_date'], onChanged: (v) => setState(() {
                _start = v;
                if (_end.compareTo(v) < 0) _end = v;
              }))),
          const SizedBox(width: 8),
          Expanded(child: DateField(label: context.tr('শেষ তারিখ', 'End date'), value: _end, clearable: false, first: DateTime.tryParse(_start), error: _errors['end_date'], onChanged: (v) => setState(() => _end = v))),
        ]),
        LocationFields(districtId: _districtId, onDistrict: (v) => setState(() => _districtId = v), upazila: _upazila, districtError: _errors['work_district_id']),
        KTextField(controller: _address, label: transport ? context.tr('মাল তোলার ঠিকানা', 'Pickup address') : context.tr('কাজের ঠিকানা/গ্রাম', 'Work address / village'), maxLength: 255, error: _errors['work_address']),
        if (transport) KTextField(controller: _destination, label: context.tr('কোথায় যাবে', 'Destination'), maxLength: 255, error: _errors['destination']),
        Row(children: [
          Expanded(
            child: KTextField(
              controller: _size,
              label: transport ? context.tr('মালের পরিমাণ', 'Load size') : context.tr('জমি/কাজের পরিমাণ', 'Land / work size'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              error: _errors['work_size'],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: KTextField(controller: _sizeUnit, label: context.tr('একক', 'Unit'), maxLength: 20, helper: context.tr('যেমন: বিঘা, কেজি', 'e.g. bigha, kg'))),
        ]),
        KTextField(controller: _note, label: context.tr('বিস্তারিত (ঐচ্ছিক)', 'Details (optional)'), maxLines: 3, maxLength: 2000),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : Text(context.tr('অনুরোধ পাঠান', 'Send request')),
        ),
      ]),
    );
  }
}
