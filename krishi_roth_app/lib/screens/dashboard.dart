import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_theme.dart';
import '../core/api_client.dart';
import '../core/auth_controller.dart';
import '../core/formatting.dart';
import '../core/language.dart';
import '../core/value_labels.dart';
import '../widgets/ui.dart';
import 'farmer/harvests.dart';
import 'farmer/listing_form.dart';
import 'farmer/my_listings.dart';
import 'farmer/notebooks.dart';
import 'home_shell.dart';
import 'market/listing_details.dart' show PriceSourceNote;
import 'market/market_prices.dart';
import 'market/marketplace.dart';
import 'routes.dart';
import 'services/services.dart';
import 'shared/bookings.dart';
import 'shared/notifications_screen.dart';
import 'shared/offers.dart';
import 'shared/trades.dart';
import 'shared/wallet_screen.dart';
import 'shared/weather_screen.dart';

/// Role-specific home (FarmerDashboard / BuyerDashboard / ProviderDashboard / AdminDashboard).
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Key _key = UniqueKey();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final name = auth.user?['name']?.toString() ?? '';
    return Scaffold(
      appBar: kAppBar(context, context.tr('কৃষি রথ', 'Krishi Roth'), showLogo: true),
      body: FetchBuilder(
        key: _key,
        fetch: () => Api.get(auth.isAdmin ? '/admin/stats' : '/dashboard'),
        builder: (context, res, reload) {
          final d = res.map;
          return RefreshIndicator(
            onRefresh: () async => setState(() => _key = UniqueKey()),
            child: ListView(padding: const EdgeInsets.all(12), children: [
              _Banner(title: context.tr('স্বাগতম, $name', 'Welcome, $name'), subtitle: label('role', auth.role, context.lang)),
              const SizedBox(height: 12),
              if (auth.isFarmer) const WeatherMiniCard(),
              if (auth.isFarmer) ..._farmer(context, d),
              if (auth.isBuyer) ..._buyer(context, d),
              if (auth.isProvider) ..._provider(context, d, auth.role!),
              if (auth.isAdmin) ..._admin(context, d),
              _RecentNotifications(items: asMapList(d['recent_notifications'])),
            ]),
          );
        },
      ),
    );
  }

  Widget _grid(List<Widget> tiles) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.55,
        children: tiles,
      );

  List<Widget> _farmer(BuildContext context, Map<String, dynamic> d) {
    final lang = context.lang;
    final c = asMap(d['counts']);
    final offers = asMapList(d['pending_offers']);
    final upcoming = asMapList(d['upcoming_harvests']);
    final prices = asMapList(d['market_prices']);
    return [
      _QuickLinks(links: [
        (Icons.add_circle_outline, 'ফসল বিক্রির বিজ্ঞাপন', 'Sell a crop', () => const ListingFormScreen()),
        (Icons.calculate_outlined, 'খরচ লিখুন', 'Add expenses', () => const NotebooksScreen()),
        (Icons.spa_outlined, 'ফসলের রেকর্ড', 'Harvest records', () => const HarvestsScreen()),
        (Icons.groups_outlined, 'শ্রমিক খুঁজুন', 'Find labour', () => const ServicesScreen(initial: 'labour')),
        (Icons.agriculture_outlined, 'যন্ত্র ভাড়া', 'Rent machinery', () => const ServicesScreen(initial: 'harvester')),
        (Icons.account_balance_wallet_outlined, 'ওয়ালেট', 'Wallet', () => const WalletScreen()),
      ]),
      _grid([
        StatTile(
          icon: Icons.sell_outlined,
          label: context.tr('ফসলের বিজ্ঞাপন', 'Crop listings'),
          value: fmtNum(c['total_listings'] ?? 0, lang),
          hint: context.tr('${fmtNum(c['active_listings'] ?? 0, lang)}টি সক্রিয়', '${fmtNum(c['active_listings'] ?? 0, lang)} active'),
          onTap: () => push(context, const MyListingsScreen()),
        ),
        StatTile(icon: Icons.inbox_outlined, color: KColors.amber, label: context.tr('অপেক্ষমাণ প্রস্তাব', 'Pending offers'), value: fmtNum(c['pending_offers'] ?? 0, lang), onTap: () => push(context, const OffersScreen())),
        StatTile(
          icon: Icons.handshake_outlined,
          color: KColors.blue,
          label: context.tr('চলমান লেনদেন', 'Active trades'),
          value: fmtNum(c['active_trades'] ?? 0, lang),
          hint: '${context.tr('মোট বিক্রি', 'Total sales')}: ${money(c['total_sales'] ?? 0, lang)}',
          onTap: () => push(context, const TradesScreen()),
        ),
        StatTile(icon: Icons.event_note_outlined, color: KColors.muted, label: context.tr('চলমান বুকিং', 'Active bookings'), value: fmtNum(c['active_bookings'] ?? 0, lang), onTap: () => push(context, const BookingsScreen())),
        StatTile(
          icon: Icons.spa_outlined,
          label: context.tr('ফসলের রেকর্ড', 'Harvest records'),
          value: fmtNum(c['total_harvests'] ?? 0, lang),
          hint: context.tr('${fmtNum(c['ongoing_harvests'] ?? 0, lang)}টি চলমান', '${fmtNum(c['ongoing_harvests'] ?? 0, lang)} ongoing'),
          onTap: () => push(context, const HarvestsScreen()),
        ),
        StatTile(icon: Icons.calculate_outlined, color: KColors.red, label: context.tr('মোট উৎপাদন খরচ', 'Total production cost'), value: money(c['total_expenses'] ?? 0, lang), onTap: () => push(context, const NotebooksScreen())),
      ]),
      const SizedBox(height: 12),
      SectionCard(
        title: context.tr('আসন্ন ফসল কাটা', 'Upcoming harvests'),
        child: upcoming.isEmpty
            ? Text(context.tr('কোনো আসন্ন ফসল নেই।', 'No upcoming harvests.'), style: const TextStyle(color: KColors.muted))
            : Column(children: [
                for (final h in upcoming)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(pick(h, 'crop', lang), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${h['field_name'] ?? ''} · ${date(h['expected_harvest_date'], lang)}'),
                    trailing: toInt(h['days_to_harvest']) < 0
                        ? StatusBadge('harvestStatus', h['status'])
                        : Pill(context.tr('${fmtNum(h['days_to_harvest'], lang)} দিন বাকি', '${fmtNum(h['days_to_harvest'], lang)} days left'), tone: Tone.amber),
                  ),
              ]),
      ),
      SectionCard(
        title: context.tr('অপেক্ষমাণ ক্রয় প্রস্তাব', 'Pending purchase offers'),
        action: TextButton(onPressed: () => push(context, const OffersScreen()), child: Text(context.tr('সব →', 'All →'))),
        child: offers.isEmpty
            ? Text(context.tr('এখন কোনো প্রস্তাব অপেক্ষায় নেই।', 'No offers waiting right now.'), style: const TextStyle(color: KColors.muted))
            : Column(children: [
                for (final o in offers)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(pick(o, 'crop', lang), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${o['buyer_name'] ?? ''} · ${timeAgo(o['created_at'], lang)}'),
                    trailing: Text('${fmtNum(o['quantity'], lang)} ${label('unit', o['unit'], lang)}\n× ${money(o['offered_price_per_unit'], lang)}', textAlign: TextAlign.right),
                    onTap: () => push(context, const OffersScreen()),
                  ),
              ]),
      ),
      SectionCard(
        title: context.tr('মাসিক খরচ (শেষ ৬ মাস)', 'Monthly expenses (last 6 months)'),
        child: BarList(
          items: [for (final m in asMapList(d['monthly_expenses'])) (monthLabel(m['month'], lang), toNum(m['value']) ?? 0)],
          format: (v) => money(v, lang),
          emptyText: context.tr('এখনো কোনো খরচ লেখা হয়নি।', 'No expenses recorded yet.'),
        ),
      ),
      SectionCard(
        title: context.tr('খরচের খাত', 'Expenses by category'),
        child: BarList(
          items: [for (final e in asMapList(d['expense_by_category'])) (pick(e, 'category', lang), toNum(e['total']) ?? 0)],
          format: (v) => money(v, lang),
          emptyText: context.tr('এখনো কোনো খরচ নেই।', 'No expenses yet.'),
        ),
      ),
      _LatestPrices(prices: prices),
    ];
  }

  List<Widget> _buyer(BuildContext context, Map<String, dynamic> d) {
    final lang = context.lang;
    final c = asMap(d['counts']);
    final listings = asMapList(d['new_listings']);
    final trades = asMapList(d['recent_trades']);
    return [
      _QuickLinks(links: [
        (Icons.storefront_outlined, 'ফসল খুঁজুন', 'Browse crops', () => const MarketplaceScreen()),
        (Icons.inbox_outlined, 'আমার প্রস্তাব', 'My offers', () => const OffersScreen()),
        (Icons.handshake_outlined, 'লেনদেন', 'Transactions', () => const TradesScreen()),
        (Icons.account_balance_wallet_outlined, 'ওয়ালেট', 'Wallet', () => const WalletScreen()),
        (Icons.local_shipping_outlined, 'পরিবহন বুক করুন', 'Book transport', () => const ServicesScreen(initial: 'transport')),
        (Icons.trending_up, 'বাজারদর', 'Market prices', () => const MarketPricesScreen()),
      ]),
      _grid([
        StatTile(icon: Icons.inbox_outlined, color: KColors.amber, label: context.tr('অপেক্ষমাণ প্রস্তাব', 'Pending offers'), value: fmtNum(c['pending_offers'] ?? 0, lang), onTap: () => push(context, const OffersScreen())),
        StatTile(icon: Icons.handshake_outlined, color: KColors.blue, label: context.tr('চলমান লেনদেন', 'Active trades'), value: fmtNum(c['active_trades'] ?? 0, lang), onTap: () => push(context, const TradesScreen())),
        StatTile(
          icon: Icons.check_circle_outline,
          label: context.tr('সম্পন্ন কেনাকাটা', 'Completed purchases'),
          value: fmtNum(c['completed_trades'] ?? 0, lang),
          hint: money(c['total_purchases'] ?? 0, lang),
          onTap: () => push(context, const TradesScreen()),
        ),
        StatTile(icon: Icons.local_shipping_outlined, color: KColors.muted, label: context.tr('চলমান বুকিং', 'Active bookings'), value: fmtNum(c['active_bookings'] ?? 0, lang), onTap: () => push(context, const BookingsScreen())),
      ]),
      const SizedBox(height: 12),
      SectionCard(
        title: context.tr('নতুন ফসল', 'New crops'),
        action: TextButton(onPressed: () => push(context, const MarketplaceScreen()), child: Text(context.tr('সব →', 'All →'))),
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 4),
        child: listings.isEmpty
            ? Text(context.tr('এখন কোনো ফসল নেই।', 'No crops right now.'), style: const TextStyle(color: KColors.muted))
            : Column(children: [for (final l in listings) ListingCard(listing: l)]),
      ),
      SectionCard(
        title: context.tr('সাম্প্রতিক লেনদেন', 'Recent transactions'),
        child: trades.isEmpty
            ? Text(context.tr('কোনো লেনদেন নেই।', 'No transactions.'), style: const TextStyle(color: KColors.muted))
            : Column(children: [
                for (final t in trades)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(pick(t, 'crop', lang), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${t['farmer_name'] ?? ''} · ${fmtNum(t['quantity'], lang)} ${label('unit', t['unit'], lang)} · ${money(t['total_amount'], lang)}'),
                    trailing: StatusBadge('tradeStatus', t['status']),
                    onTap: () => push(context, TradeDetailsScreen(id: toInt(t['id']))),
                  ),
              ]),
      ),
      SectionCard(
        title: context.tr('মাসিক কেনাকাটা', 'Monthly purchases'),
        child: BarList(
          items: [for (final m in asMapList(d['monthly_purchases'])) (monthLabel(m['month'], lang), toNum(m['value']) ?? 0)],
          format: (v) => money(v, lang),
          emptyText: context.tr('এখনো কোনো সম্পন্ন কেনাকাটা নেই।', 'No completed purchases yet.'),
        ),
      ),
    ];
  }

  List<Widget> _provider(BuildContext context, Map<String, dynamic> d, String role) {
    final lang = context.lang;
    final c = asMap(d['counts']);
    final s = asMap(d['services']);
    final rating = asMap(d['rating']);
    final requests = asMapList(d['open_requests']);
    String? setup;
    if (role == 'labour' && s['labour_profile'] == null) {
      setup = context.tr('কৃষকেরা আপনাকে খুঁজে পেতে আগে কাজের প্রোফাইল (দৈনিক মজুরি, এলাকা, দক্ষতা) তৈরি করুন।', 'Create your work profile (daily wage, area, skills) so farmers can find you.');
    }
    if (s['machinery'] is Map && toInt(asMap(s['machinery'])['total']) == 0) {
      setup = context.tr('আপনার যন্ত্রের তথ্য ও ভাড়া যোগ করুন, তাহলে কৃষকেরা বুক করতে পারবেন।', 'Add your machine and its rent so farmers can book it.');
    }
    if (s['vehicles'] is Map && toInt(asMap(s['vehicles'])['total']) == 0) {
      setup = context.tr('আপনার যানবাহনের তথ্য ও ভাড়া যোগ করুন।', 'Add your vehicle and its charges.');
    }
    return [
      if (setup != null) InfoBox('$setup ${context.tr('(আপাতত ওয়েবসাইটের "আমার সেবা" পাতা থেকে)', '(for now from "My Services" on the website)')}', tone: Tone.amber),
      _grid([
        StatTile(icon: Icons.move_to_inbox_outlined, color: KColors.amber, label: context.tr('নতুন অনুরোধ', 'New requests'), value: fmtNum(c['pending'] ?? 0, lang), onTap: () => push(context, const BookingsScreen())),
        StatTile(
          icon: Icons.event_available_outlined,
          color: KColors.blue,
          label: context.tr('গৃহীত / চলমান', 'Accepted / in progress'),
          value: fmtNum(toInt(c['accepted']) + toInt(c['in_progress']), lang),
          onTap: () => push(context, const BookingsScreen()),
        ),
        StatTile(
          icon: Icons.check_circle_outline,
          label: context.tr('সম্পন্ন কাজ', 'Completed jobs'),
          value: fmtNum(c['completed'] ?? 0, lang),
          hint: '${context.tr('আনুমানিক আয়', 'Est. earnings')}: ${money(c['completed_value'] ?? 0, lang)}',
        ),
        StatTile(icon: Icons.star_outline, color: const Color(0xFFF59E0B), label: context.tr('রেটিং', 'Rating'), value: fmtNum(rating['average_rating'] ?? 0, lang, maxFraction: 1), hint: context.tr('${fmtNum(rating['review_count'] ?? 0, lang)}টি রিভিউ', '${fmtNum(rating['review_count'] ?? 0, lang)} reviews')),
      ]),
      const SizedBox(height: 12),
      SectionCard(
        title: context.tr('চলমান অনুরোধ ও কাজ', 'Open requests and jobs'),
        action: TextButton(onPressed: () => push(context, const BookingsScreen()), child: Text(context.tr('সব →', 'All →'))),
        child: requests.isEmpty
            ? Text(context.tr('এখন কোনো অনুরোধ নেই।', 'No open requests right now.'), style: const TextStyle(color: KColors.muted))
            : Column(children: [
                for (final b in requests)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(b['requester_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${label('bookingType', b['booking_type'], lang)} · ${pick(b, 'work_district', lang)} · ${date(b['start_date'], lang)}'),
                    trailing: StatusBadge('bookingStatus', b['status']),
                    onTap: () => push(context, BookingDetailsScreen(id: toInt(b['id']))),
                  ),
              ]),
      ),
      SectionCard(
        title: context.tr('মাসিক সম্পন্ন কাজ', 'Completed jobs per month'),
        child: BarList(
          items: [for (final m in asMapList(d['monthly_jobs'])) (monthLabel(m['month'], lang), toNum(m['value']) ?? 0)],
          format: (v) => fmtNum(v, lang),
          emptyText: context.tr('এখনো কোনো সম্পন্ন কাজ নেই।', 'No completed jobs yet.'),
        ),
      ),
    ];
  }

  List<Widget> _admin(BuildContext context, Map<String, dynamic> d) {
    final lang = context.lang;
    final c = asMap(d['counts']);
    StatTile tile(IconData icon, String bn, String en, String key, [Color color = KColors.green]) =>
        StatTile(icon: icon, color: color, label: context.tr(bn, en), value: fmtNum(c[key] ?? 0, lang));
    return [
      InfoBox(context.tr('পুরো অ্যাডমিন প্যানেল (ব্যবহারকারী, যাচাই, বাজারদর, অভিযোগ) আপাতত ওয়েবসাইটে ব্যবহার করুন।', 'Use the website for the full admin panel (users, verifications, prices, complaints) for now.')),
      _grid([
        tile(Icons.people_outline, 'মোট ব্যবহারকারী', 'Total users', 'total_users'),
        tile(Icons.spa_outlined, 'কৃষক', 'Farmers', 'farmers'),
        tile(Icons.shopping_cart_outlined, 'ক্রেতা', 'Buyers', 'buyers', KColors.blue),
        tile(Icons.agriculture_outlined, 'সেবাদাতা', 'Service providers', 'service_providers', KColors.muted),
        tile(Icons.sell_outlined, 'ফসলের বিজ্ঞাপন', 'Crop listings', 'total_listings'),
        tile(Icons.handshake_outlined, 'লেনদেন', 'Transactions', 'total_trades', KColors.blue),
        tile(Icons.event_note_outlined, 'বুকিং', 'Bookings', 'total_bookings', KColors.muted),
        tile(Icons.verified_user_outlined, 'যাচাইয়ের অপেক্ষায়', 'Pending verifications', 'pending_verifications', KColors.amber),
        tile(Icons.report_outlined, 'খোলা অভিযোগ', 'Open complaints', 'open_complaints', KColors.red),
        tile(Icons.bar_chart, 'বাজারদর', 'Market prices', 'market_prices'),
      ]),
      const SizedBox(height: 12),
      SectionCard(
        title: context.tr('নতুন নিবন্ধন (শেষ ৬ মাস)', 'New registrations (last 6 months)'),
        child: BarList(
          items: [for (final m in asMapList(d['monthly_registrations'])) (monthLabel(m['month'], lang), toNum(m['value']) ?? 0)],
          format: (v) => fmtNum(v, lang),
          emptyText: context.tr('কোনো তথ্য নেই।', 'No data.'),
        ),
      ),
      SectionCard(
        title: context.tr('ভূমিকা অনুযায়ী ব্যবহারকারী', 'Users by role'),
        child: BarList(
          items: [for (final r in asMapList(d['users_by_role'])) (pick(r, 'name', lang), toNum(r['total']) ?? 0)],
          format: (v) => fmtNum(v, lang),
          emptyText: '—',
        ),
      ),
    ];
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [KColors.greenDeep, KColors.green]),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            Text(subtitle, style: const TextStyle(color: Colors.white70)),
          ]),
        ),
        const Icon(Icons.agriculture_rounded, color: KColors.leaf, size: 40),
      ]),
    );
  }
}

class _QuickLinks extends StatelessWidget {
  const _QuickLinks({required this.links});
  final List<(IconData, String, String, Widget Function())> links;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.15,
        children: [
          for (final (icon, bn, en, build) in links)
            Card(
              margin: EdgeInsets.zero,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => push(context, build()),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, color: KColors.green, size: 26),
                    const SizedBox(height: 6),
                    Text(context.tr(bn, en), textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LatestPrices extends StatelessWidget {
  const _LatestPrices({required this.prices});
  final List<Map<String, dynamic>> prices;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    return SectionCard(
      title: context.tr('সর্বশেষ বাজারদর', 'Latest market prices'),
      action: TextButton(onPressed: () => push(context, const MarketPricesScreen()), child: Text(context.tr('সব →', 'All →'))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (prices.isEmpty) Text(context.tr('এখনো বাজারদর নেই', 'No prices yet'), style: const TextStyle(color: KColors.muted)),
        for (final p in prices)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(pick(p, 'crop', lang), style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${p['market_name'] ?? ''}, ${pick(p, 'district', lang)} · ${date(p['price_date'], lang)}'),
            trailing: Text('${money(p['min_price'], lang)} – ${money(p['max_price'], lang)}\n/${label('unit', p['unit'], lang)}', textAlign: TextAlign.right),
          ),
        const PriceSourceNote(),
      ]),
    );
  }
}

class _RecentNotifications extends StatelessWidget {
  const _RecentNotifications({required this.items});
  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final lang = context.lang;
    return SectionCard(
      title: context.tr('সাম্প্রতিক নোটিফিকেশন', 'Recent notifications'),
      action: TextButton(onPressed: () => push(context, const NotificationsScreen()), child: Text(context.tr('সব →', 'All →'))),
      child: Column(children: [
        for (final n in items)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(toBool(n['is_read']) ? Icons.notifications_none : Icons.notifications_active, color: KColors.green, size: 20),
            title: Text(n['title']?.toString() ?? '', style: TextStyle(fontWeight: toBool(n['is_read']) ? FontWeight.w500 : FontWeight.w700)),
            subtitle: Text(timeAgo(n['created_at'], lang)),
            onTap: () => openLink(context, n['link']?.toString()),
          ),
      ]),
    );
  }
}

