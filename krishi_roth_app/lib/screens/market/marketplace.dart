import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/lookup_data.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';
import '../routes.dart';
import 'listing_details.dart';

/// One crop listing in a list.
class ListingCard extends StatelessWidget {
  const ListingCard({super.key, required this.listing});
  final Map<String, dynamic> listing;

  @override
  Widget build(BuildContext context) {
    final l = listing;
    final lang = context.lang;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => push(context, ListingDetailsScreen(id: toInt(l['id']))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 112, height: 124, child: NetImage(l['cover_image'])),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: pick(l, 'crop', lang), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    if ((l['variety'] ?? '').toString().isNotEmpty) TextSpan(text: ' (${l['variety']})', style: const TextStyle(color: KColors.muted, fontSize: 13)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text.rich(TextSpan(children: [
                  TextSpan(text: money(l['price_per_unit'], lang), style: const TextStyle(color: KColors.green, fontWeight: FontWeight.w800, fontSize: 16)),
                  TextSpan(text: ' / ${label('unit', l['unit'], lang)}', style: const TextStyle(color: KColors.muted, fontSize: 13)),
                ])),
                const SizedBox(height: 2),
                Row(children: [
                  const Icon(Icons.place_outlined, size: 14, color: KColors.muted),
                  Expanded(
                    child: Text(
                      '${(l['upazila'] ?? '').toString().isNotEmpty ? '${l['upazila']}, ' : ''}${pick(l, 'district', lang)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: KColors.muted, fontSize: 12),
                    ),
                  ),
                ]),
                Text('${context.tr('পরিমাণ', 'Available')}: ${fmtNum(l['quantity_available'], lang)} ${label('unit', l['unit'], lang)}', style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 2),
                Row(children: [
                  Flexible(child: Text(l['farmer_name']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                  const SizedBox(width: 3),
                  VerifiedBadge(l['farmer_verification'], size: 14),
                  const Spacer(),
                  Text(timeAgo(l['created_at'], lang), style: const TextStyle(fontSize: 11, color: KColors.muted)),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Farmer-to-market: browse and search crop listings.
class MarketplaceScreen extends StatefulWidget {
  const MarketplaceScreen({super.key, this.isTab = false});
  final bool isTab;

  @override
  State<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends State<MarketplaceScreen> {
  Map<String, dynamic> _filters = {
    'q': '',
    'category_id': '',
    'crop_id': '',
    'division_id': '',
    'district_id': '',
    'min_price': '',
    'max_price': '',
    'min_quantity': '',
    'verified_only': false,
    'sort': 'newest',
  };
  int _total = -1;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int get _activeFilters => _filters.entries.where((e) {
        if (e.key == 'q' || e.key == 'sort') return false;
        return e.value != '' && e.value != false;
      }).length;

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: _filters),
    );
    if (result != null) setState(() => _filters = result);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    return Scaffold(
      appBar: kAppBar(context, context.tr('ফসলের বাজার', 'Crop marketplace')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('ফসল বা জাতের নাম', 'Crop or variety')),
                onSubmitted: (v) => setState(() => _filters = {..._filters, 'q': v.trim()}),
              ),
            ),
            const SizedBox(width: 8),
            Badge(
              isLabelVisible: _activeFilters > 0,
              label: Text('$_activeFilters'),
              child: IconButton.filledTonal(onPressed: _openFilters, icon: const Icon(Icons.tune_rounded)),
            ),
          ]),
        ),
        if (_total >= 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(context.tr('${fmtNum(_total, lang)}টি বিজ্ঞাপন', '${fmtNum(_total, lang)} listings'), style: const TextStyle(color: KColors.muted)),
            ),
          ),
        Expanded(
          child: PagedList(
            key: ValueKey(jsonEncode(_filters)),
            fetch: (page) => Api.get('/listings', {..._filters, 'page': page}),
            onMeta: (meta) {
              final total = toInt(meta['total']);
              if (total != _total) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _total = total) : null);
            },
            itemBuilder: (context, l, _) => ListingCard(listing: l),
            empty: EmptyView(
              icon: Icons.grass_rounded,
              title: context.tr('কোনো ফসল পাওয়া যায়নি', 'No crops found'),
              text: context.tr('ফিল্টার বদলে আবার খুঁজুন।', 'Change the filters and search again.'),
            ),
          ),
        ),
      ]),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});
  final Map<String, dynamic> initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late Map<String, dynamic> f = {...widget.initial};
  late final _minPrice = TextEditingController(text: '${f['min_price']}');
  late final _maxPrice = TextEditingController(text: '${f['max_price']}');
  late final _minQty = TextEditingController(text: '${f['min_quantity']}');

  @override
  void dispose() {
    _minPrice.dispose();
    _maxPrice.dispose();
    _minQty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lk = context.watch<Lookups>();
    final lang = context.lang;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          Text(context.tr('ফিল্টার', 'Filters'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          SelectField(
            label: context.tr('ধরন', 'Category'),
            value: '${f['category_id']}',
            placeholder: context.tr('সব ধরন', 'All categories'),
            options: [for (final c in lk.cropCategories) MapEntry('${c['id']}', Lookups.name(c, lang))],
            onChanged: (v) => setState(() => f = {...f, 'category_id': v, 'crop_id': ''}),
          ),
          CropField(
            value: '${f['crop_id']}',
            categoryId: '${f['category_id']}',
            placeholder: context.tr('সব ফসল', 'All crops'),
            onChanged: (v) => setState(() => f = {...f, 'crop_id': v}),
          ),
          SelectField(
            label: context.tr('বিভাগ', 'Division'),
            value: '${f['division_id']}',
            placeholder: context.tr('সব বিভাগ', 'All divisions'),
            options: [for (final d in lk.divisions) MapEntry('${d['id']}', Lookups.name(d, lang))],
            onChanged: (v) => setState(() => f = {...f, 'division_id': v, 'district_id': ''}),
          ),
          PickerField(
            label: context.tr('জেলা', 'District'),
            value: '${f['district_id']}',
            placeholder: context.tr('সব জেলা', 'All districts'),
            options: [for (final d in lk.districtsOf(f['division_id'], lang)) MapEntry('${d['id']}', Lookups.name(d, lang))],
            onChanged: (v) => setState(() => f = {...f, 'district_id': v}),
          ),
          Row(children: [
            Expanded(child: KTextField(controller: _minPrice, label: context.tr('সর্বনিম্ন দাম (৳)', 'Min price (৳)'), keyboardType: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(child: KTextField(controller: _maxPrice, label: context.tr('সর্বোচ্চ দাম (৳)', 'Max price (৳)'), keyboardType: TextInputType.number)),
          ]),
          KTextField(controller: _minQty, label: context.tr('সর্বনিম্ন পরিমাণ', 'Min quantity'), keyboardType: TextInputType.number),
          SelectField(
            label: context.tr('সাজান', 'Sort by'),
            value: '${f['sort']}',
            options: [
              MapEntry('newest', context.tr('নতুন আগে', 'Newest')),
              MapEntry('price_asc', context.tr('কম দাম আগে', 'Lowest price')),
              MapEntry('price_desc', context.tr('বেশি দাম আগে', 'Highest price')),
              MapEntry('quantity_desc', context.tr('বেশি পরিমাণ আগে', 'Largest quantity')),
            ],
            onChanged: (v) => setState(() => f = {...f, 'sort': v}),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('শুধু যাচাইকৃত কৃষক', 'Verified farmers only')),
            value: f['verified_only'] == true,
            onChanged: (v) => setState(() => f = {...f, 'verified_only': v}),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, {
                  'q': f['q'], 'category_id': '', 'crop_id': '', 'division_id': '', 'district_id': '',
                  'min_price': '', 'max_price': '', 'min_quantity': '', 'verified_only': false, 'sort': 'newest',
                }),
                child: Text(context.tr('মুছুন', 'Clear')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.pop(context, {
                  ...f,
                  'min_price': _minPrice.text.trim(),
                  'max_price': _maxPrice.text.trim(),
                  'min_quantity': _minQty.text.trim(),
                }),
                child: Text(context.tr('প্রয়োগ করুন', 'Apply')),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
