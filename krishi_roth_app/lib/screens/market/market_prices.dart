import 'dart:async';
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
import 'listing_details.dart';

/// Crop market prices: latest price per crop and market, with search, filters and a comparison.
class MarketPricesScreen extends StatefulWidget {
  const MarketPricesScreen({super.key, this.isTab = false});
  final bool isTab;

  @override
  State<MarketPricesScreen> createState() => _MarketPricesScreenState();
}

class _MarketPricesScreenState extends State<MarketPricesScreen> {
  Map<String, String> _filters = {'q': '', 'category_id': '', 'crop_id': '', 'division_id': '', 'district_id': ''};
  String? _lastUpdated;
  Timer? _debounce;
  final _search = TextEditingController();

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _update(Map<String, String> changes) => setState(() => _filters = {..._filters, ...changes});

  @override
  Widget build(BuildContext context) {
    final lk = context.watch<Lookups>();
    final lang = context.lang;
    final crop = lk.crop(_filters['crop_id']);
    return Scaffold(
      appBar: kAppBar(context, context.tr('ফসলের বাজারদর', 'Crop market prices')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: context.tr('ফসল, জেলা বা বাজারের নাম (যেমন: আলু, রাজশাহী)', 'Crop, district or market (e.g. potato, Rajshahi)'),
            ),
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 500), () => _update({'q': v.trim()}));
            },
          ),
        ),
        Expanded(child: PagedList(
        key: ValueKey(jsonEncode(_filters)),
        fetch: (page) => Api.get('/market-prices', {..._filters, 'page': page}),
        onMeta: (meta) {
          final updated = meta['last_updated']?.toString();
          if (updated != _lastUpdated) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _lastUpdated = updated) : null);
        },
        header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: SelectField(
                label: context.tr('ধরন', 'Category'),
                value: _filters['category_id']!,
                placeholder: context.tr('সব ধরন', 'All categories'),
                options: [for (final c in lk.cropCategories) MapEntry('${c['id']}', Lookups.name(c, lang))],
                onChanged: (v) => _update({'category_id': v, 'crop_id': ''}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CropField(
                value: _filters['crop_id']!,
                categoryId: _filters['category_id'],
                placeholder: context.tr('সব ফসল', 'All crops'),
                onChanged: (v) => _update({'crop_id': v}),
              ),
            ),
          ]),
          Row(children: [
            Expanded(
              child: SelectField(
                label: context.tr('বিভাগ', 'Division'),
                value: _filters['division_id']!,
                placeholder: context.tr('সব বিভাগ', 'All divisions'),
                options: [for (final d in lk.divisions) MapEntry('${d['id']}', Lookups.name(d, lang))],
                onChanged: (v) => _update({'division_id': v, 'district_id': ''}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PickerField(
                label: context.tr('জেলা', 'District'),
                value: _filters['district_id']!,
                placeholder: context.tr('সব জেলা', 'All districts'),
                options: [for (final d in lk.districtsOf(_filters['division_id'], lang)) MapEntry('${d['id']}', Lookups.name(d, lang))],
                onChanged: (v) => _update({'district_id': v}),
              ),
            ),
          ]),
          if (_lastUpdated != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('${context.tr('সর্বশেষ হালনাগাদ', 'Last updated')}: ${dateTime(_lastUpdated, lang)}', style: const TextStyle(color: KColors.muted, fontSize: 12)),
            ),
          if (crop != null)
            SectionCard(
              title: '${context.tr('দাম তুলনা', 'Price comparison')}: ${Lookups.name(crop, lang)}',
              child: _Compare(cropId: _filters['crop_id']!),
            ),
          const PriceSourceNote(),
          const SizedBox(height: 8),
        ]),
        itemBuilder: (context, p, _) => _PriceTile(price: p, onPickCrop: (id) => _update({'crop_id': id})),
        empty: EmptyView(
          icon: Icons.bar_chart_rounded,
          title: context.tr('কোনো দাম পাওয়া যায়নি', 'No prices found'),
          text: context.tr('অন্য ফিল্টার দিয়ে খুঁজুন। অ্যাডমিন দাম যোগ করলে এখানে দেখা যাবে।', 'Try other filters. Prices appear here once an administrator adds them.'),
        ),
      )),
      ]),
    );
  }
}

class _PriceTile extends StatelessWidget {
  const _PriceTile({required this.price, required this.onPickCrop});
  final Map<String, dynamic> price;
  final ValueChanged<String> onPickCrop;

  @override
  Widget build(BuildContext context) {
    final p = price;
    final lang = context.lang;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onPickCrop('${p['crop_id']}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(pick(p, 'crop', lang), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                  if (p['source'] == 'sample') ...[const SizedBox(width: 6), Pill(context.tr('নমুনা', 'Sample'), tone: Tone.amber)],
                ]),
                Text(p['market_name']?.toString() ?? '', style: const TextStyle(fontSize: 13)),
                Text('${pick(p, 'district', lang)}, ${pick(p, 'division', lang)} · ${date(p['price_date'], lang)}', style: const TextStyle(fontSize: 12, color: KColors.muted)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(money(p['avg_price'], lang), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: KColors.green)),
              Text('${money(p['min_price'], lang)} – ${money(p['max_price'], lang)}', style: const TextStyle(fontSize: 12)),
              Text('/${label('unit', p['unit'], lang)}', style: const TextStyle(fontSize: 12, color: KColors.muted)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Compare extends StatelessWidget {
  const _Compare({required this.cropId});
  final String cropId;

  @override
  Widget build(BuildContext context) {
    return FetchBuilder(
      key: ValueKey(cropId),
      inline: true,
      fetch: () => Api.get('/market-prices/compare', {'crop_id': cropId}),
      builder: (context, res, _) {
        final lang = context.lang;
        final d = res.map;
        final markets = asMapList(d['markets']);
        final trend = asMapList(d['trend']);
        final summary = d['summary'] is Map ? asMap(d['summary']) : null;
        if (markets.isEmpty) return Text(context.tr('এই ফসলের কোনো দাম নেই।', 'No prices for this crop.'), style: const TextStyle(color: KColors.muted));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (summary != null)
            Wrap(spacing: 8, runSpacing: 8, children: [
              _mini(context.tr('সর্বনিম্ন গড়', 'Lowest average'), money(summary['lowest'], lang)),
              _mini(context.tr('সর্বোচ্চ গড়', 'Highest average'), money(summary['highest'], lang)),
              _mini(context.tr('সব বাজারের গড়', 'Average of markets'), money(summary['average'], lang)),
              _mini(context.tr('একক', 'Unit'), label('unit', d['unit'], lang)),
            ]),
          const SizedBox(height: 12),
          Text(context.tr('বাজার অনুযায়ী গড় দাম', 'Average price by market'), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          BarList(
            items: [for (final m in markets) (m['market_name']?.toString() ?? '', toNum(m['avg_price']) ?? 0)],
            format: (v) => money(v, lang),
            emptyText: '',
          ),
          if (trend.length > 1) ...[
            const SizedBox(height: 12),
            Text(context.tr('দামের প্রবণতা (তারিখ অনুযায়ী গড়)', 'Price trend (average by date)'), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            BarList(
              items: [for (final t in trend) (date(t['price_date'], lang), toNum(t['avg_price']) ?? 0)],
              format: (v) => money(v, lang),
              emptyText: '',
            ),
          ],
        ]);
      },
    );
  }

  Widget _mini(String label, String value) => Container(
        width: 140,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: KColors.greenSoft, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 11, color: KColors.muted)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}
