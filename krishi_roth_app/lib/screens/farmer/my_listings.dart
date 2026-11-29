import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/value_labels.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';
import '../market/listing_details.dart';
import '../routes.dart';
import 'listing_form.dart';

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  String _status = '';
  Key _key = UniqueKey();

  void _reload() => setState(() => _key = UniqueKey());

  Future<void> _newListing() async {
    await push(context, const ListingFormScreen());
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final tabs = [
      ('', context.tr('সব', 'All')),
      for (final s in ['active', 'reserved', 'sold', 'expired']) (s, label('listingStatus', s, lang)),
    ];
    return Scaffold(
      appBar: kAppBar(context, context.tr('আমার ফসলের বিজ্ঞাপন', 'My crop listings')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newListing,
        icon: const Icon(Icons.add),
        label: Text(context.tr('নতুন বিজ্ঞাপন', 'New listing')),
      ),
      body: Column(children: [
        StatusTabs(tabs: tabs, active: _status, onChanged: (s) => setState(() => _status = s)),
        Expanded(
          child: PagedList(
            key: ValueKey('$_status$_key'),
            fetch: (page) => Api.get('/listings/mine', {'status': _status, 'page': page}),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
            itemBuilder: (context, l, reload) => _MyListingTile(listing: l, onChanged: _reload),
            empty: EmptyView(
              icon: Icons.sell_outlined,
              title: context.tr('কোনো বিজ্ঞাপন নেই', 'No listings'),
              text: context.tr('আপনার ফসলের প্রথম বিজ্ঞাপন দিন, ক্রেতারা সরাসরি প্রস্তাব পাঠাবেন।', 'Post your first crop and buyers will send offers directly.'),
              action: FilledButton(onPressed: _newListing, child: Text(context.tr('বিজ্ঞাপন দিন', 'Create listing'))),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Horizontal chips used as status tabs on list screens.
class StatusTabs extends StatelessWidget {
  const StatusTabs({super.key, required this.tabs, required this.active, required this.onChanged});
  final List<(String, String)> tabs;
  final String active;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          for (final (key, text) in tabs)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(text),
                selected: active == key,
                showCheckmark: false,
                selectedColor: KColors.greenSoft,
                onSelected: (_) => onChanged(key),
              ),
            ),
        ],
      ),
    );
  }
}

class _MyListingTile extends StatelessWidget {
  const _MyListingTile({required this.listing, required this.onChanged});
  final Map<String, dynamic> listing;
  final VoidCallback onChanged;

  Future<void> _status(BuildContext context, String next) async {
    final res = await runAction(context, () => Api.patch('/listings/${listing['id']}/status', {'status': next}));
    if (res != null) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l = listing;
    final lang = context.lang;
    final unit = label('unit', l['unit'], lang);
    final status = l['status']?.toString();
    final pending = toInt(l['pending_offers']);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        InkWell(
          onTap: () async {
            await push(context, ListingDetailsScreen(id: toInt(l['id'])));
            onChanged();
          },
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 90, height: 90, child: NetImage(l['cover_image'], iconSize: 26)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    '${pick(l, 'crop', lang)}${(l['variety'] ?? '').toString().isNotEmpty ? ' (${l['variety']})' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    StatusBadge('listingStatus', status),
                    if (pending > 0) Pill(context.tr('${fmtNum(pending, lang)}টি নতুন প্রস্তাব', '${fmtNum(pending, lang)} new offers'), tone: Tone.amber),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    '${money(l['price_per_unit'], lang)}/$unit · ${context.tr('বাকি', 'Left')}: ${fmtNum(l['quantity_available'], lang)}/${fmtNum(l['quantity'], lang)} $unit',
                    style: const TextStyle(fontSize: 12, color: KColors.muted),
                  ),
                  Text('${pick(l, 'district', lang)} · ${date(l['created_at'], lang)}', style: const TextStyle(fontSize: 12, color: KColors.muted)),
                ]),
              ),
            ),
          ]),
        ),
        const Divider(height: 1),
        OverflowBar(alignment: MainAxisAlignment.end, children: [
          if (['active', 'reserved', 'expired'].contains(status))
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(context.tr('সম্পাদনা', 'Edit')),
              onPressed: () async {
                await push(context, ListingFormScreen(id: toInt(l['id'])));
                onChanged();
              },
            ),
          if (status == 'active')
            TextButton.icon(
              icon: const Icon(Icons.check, size: 18),
              label: Text(context.tr('বিক্রি হয়েছে', 'Mark sold')),
              onPressed: () async {
                if (await confirmDialog(context,
                    danger: false,
                    message: context.trr('ফসলটি বিক্রি হয়েছে হিসেবে চিহ্নিত করবেন? অপেক্ষমাণ প্রস্তাবগুলো বন্ধ হয়ে যাবে।', 'Mark this crop as sold? Pending offers will be closed.'))) {
                  if (context.mounted) await _status(context, 'sold');
                }
              },
            ),
          if (status == 'expired' && (toNum(l['quantity_available']) ?? 0) > 0)
            TextButton(onPressed: () => _status(context, 'active'), child: Text(context.tr('আবার চালু', 'Re-open'))),
          IconButton(
            tooltip: context.tr('মুছুন', 'Delete'),
            icon: const Icon(Icons.delete_outline, color: KColors.red),
            onPressed: () async {
              if (!await confirmDialog(context,
                  message: context.trr('বিজ্ঞাপনটি মুছে ফেলবেন? এটি আর বাজারে দেখা যাবে না।', 'Delete this listing? It will no longer appear in the marketplace.'))) {
                return;
              }
              if (!context.mounted) return;
              final res = await runAction(context, () => Api.delete('/listings/${l['id']}'));
              if (res != null) onChanged();
            },
          ),
        ]),
      ]),
    );
  }
}
