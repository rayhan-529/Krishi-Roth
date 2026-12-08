import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_config.dart';
import '../app_theme.dart';
import '../core/auth_controller.dart';
import '../core/language.dart';
import '../core/lookup_data.dart';
import '../core/unread_counter.dart';
import '../core/value_labels.dart';
import '../widgets/ui.dart';
import 'auth/login_screen.dart';
import 'auth/register_screen.dart';
import 'dashboard.dart';
import 'farmer/harvests.dart';
import 'farmer/my_listings.dart';
import 'farmer/notebooks.dart';
import 'market/market_prices.dart';
import 'market/marketplace.dart';
import 'routes.dart';
import 'services/services.dart';
import 'shared/bookings.dart';
import 'shared/chatbot_screen.dart';
import 'shared/crop_doctor_screen.dart';
import 'shared/messages_screen.dart';
import 'shared/notifications_screen.dart';
import 'shared/offers.dart';
import 'shared/profile.dart';
import 'shared/trades.dart';
import 'shared/wallet_screen.dart';
import 'shared/weather_screen.dart';

/// Waits for the saved session and reference data, then shows the app for the user's role.
class AppGate extends StatefulWidget {
  const AppGate({super.key});

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  bool? _wasLoggedIn;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final lookups = context.watch<Lookups>();

    if (auth.restoring || (!lookups.loaded && lookups.error == null)) return const SplashScreen();
    if (!lookups.loaded && lookups.error != null) {
      return Scaffold(body: SafeArea(child: ErrorView(error: lookups.error!, onRetry: lookups.load)));
    }

    if (_wasLoggedIn != auth.loggedIn) {
      _wasLoggedIn = auth.loggedIn;
      final unread = context.read<UnreadCounter>();
      WidgetsBinding.instance.addPostFrameCallback((_) => auth.loggedIn ? unread.start() : unread.stop());
    }

    // A new shell per role so tabs reset after login/logout.
    return HomeShell(key: ValueKey(auth.role ?? 'guest'));
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KColors.greenDeep,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const BrandMark(size: 72),
          const SizedBox(height: 16),
          Text(context.tr('কৃষি রথ', 'Krishi Roth'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(context.tr('কৃষকের পাশে, বাংলার কৃষির উন্নয়নে', 'Beside every farmer, growing Bangladesh'), style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 28),
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)),
          const SizedBox(height: 12),
          Text(context.tr('প্রথমবার সার্ভার চালু হতে এক মিনিট লাগতে পারে।', 'The server may take a minute to wake up the first time.'),
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ]),
      ),
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) {
    // The round Krishi Roth logo (same as the website and launcher icon).
    return Image.asset('assets/images/logo.png', width: size, height: size, filterQuality: FilterQuality.medium);
  }
}

class _Tab {
  const _Tab(this.icon, this.bn, this.en, this.screen);
  final IconData icon;
  final String bn;
  final String en;
  final Widget screen;
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  List<_Tab> _tabs(AuthController auth) {
    const more = _Tab(Icons.menu_rounded, 'আরও', 'More', MoreScreen());
    const prices = _Tab(Icons.trending_up_rounded, 'বাজারদর', 'Prices', MarketPricesScreen());
    const market = _Tab(Icons.storefront_rounded, 'বাজার', 'Market', MarketplaceScreen());
    const ai = _Tab(Icons.auto_awesome_rounded, 'এআই', 'AI', ChatbotScreen());
    const home = _Tab(Icons.dashboard_rounded, 'হোম', 'Home', DashboardScreen());
    if (!auth.loggedIn) return const [market, prices, _Tab(Icons.agriculture_rounded, 'সেবা', 'Services', ServicesScreen()), ai, more];
    if (auth.isProvider) return const [home, _Tab(Icons.event_note_rounded, 'বুকিং', 'Bookings', BookingsScreen()), prices, ai, more];
    if (auth.isAdmin) return const [home, prices, market, more];
    return const [home, market, prices, ai, more];
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs(context.watch<AuthController>());
    final index = _index.clamp(0, tabs.length - 1);
    return Scaffold(
      body: IndexedStack(index: index, children: [for (final t in tabs) t.screen]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [for (final t in tabs) NavigationDestination(icon: Icon(t.icon), label: context.tr(t.bn, t.en))],
      ),
    );
  }
}

/// App bar with the language switch and the notification bell.
PreferredSizeWidget kAppBar(BuildContext context, String title, {List<Widget> actions = const [], bool showLogo = false}) {
  return AppBar(
    title: showLogo
        ? Row(mainAxisSize: MainAxisSize.min, children: [const BrandMark(size: 36), const SizedBox(width: 10), Text(title)])
        : Text(title),
    actions: [...actions, const LangButton(), const BellButton()],
  );
}

class LangButton extends StatelessWidget {
  const LangButton({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LangController>();
    return TextButton(onPressed: lang.toggle, child: Text(lang.isEn ? 'বাং' : 'EN', style: const TextStyle(fontWeight: FontWeight.w700)));
  }
}

class BellButton extends StatelessWidget {
  const BellButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<AuthController>().loggedIn) return const SizedBox.shrink();
    final unread = context.watch<UnreadCounter>();
    return IconButton(
      tooltip: context.tr('নোটিফিকেশন', 'Notifications'),
      onPressed: () async {
        await push(context, const NotificationsScreen());
        unread.refresh();
      },
      icon: Badge(
        isLabelVisible: unread.notifications > 0,
        label: Text('${unread.notifications > 99 ? '99+' : unread.notifications}'),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}

class _MenuItem {
  const _MenuItem(this.icon, this.bn, this.en, this.build, {this.badge = 0});
  final IconData icon;
  final String bn;
  final String en;
  final Widget Function() build;
  final int badge;
}

/// Full menu for the role (mirrors utils/nav.js MENUS) plus account actions.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  List<_MenuItem> _items(AuthController auth, UnreadCounter unread) {
    final services = [
      _MenuItem(Icons.groups_rounded, 'শ্রমিক', 'Labour', () => const ServicesScreen(initial: 'labour')),
      _MenuItem(Icons.grass_rounded, 'হারভেস্টার', 'Harvester', () => const ServicesScreen(initial: 'harvester')),
      _MenuItem(Icons.agriculture_rounded, 'ট্রাক্টর', 'Tractor', () => const ServicesScreen(initial: 'tractor')),
      _MenuItem(Icons.local_shipping_rounded, 'পরিবহন', 'Transport', () => const ServicesScreen(initial: 'transport')),
    ];
    final messages = _MenuItem(Icons.chat_bubble_outline_rounded, 'বার্তা', 'Messages', () => const ConversationsScreen(), badge: unread.messages);
    final weather = _MenuItem(Icons.wb_sunny_outlined, 'আবহাওয়া', 'Weather', () => const WeatherScreen());
    final cropDoctor = _MenuItem(Icons.local_hospital_outlined, 'ফসলের ডাক্তার', 'Crop doctor', () => const CropDoctorScreen());
    if (!auth.loggedIn) return [weather, ...services];
    switch (auth.role) {
      case 'farmer':
        return [
          _MenuItem(Icons.sell_rounded, 'আমার ফসল', 'My Crops', () => const MyListingsScreen()),
          _MenuItem(Icons.inbox_rounded, 'ক্রয় প্রস্তাব', 'Offers', () => const OffersScreen()),
          _MenuItem(Icons.handshake_rounded, 'লেনদেন', 'Transactions', () => const TradesScreen()),
          _MenuItem(Icons.account_balance_wallet_rounded, 'ওয়ালেট', 'Wallet', () => const WalletScreen()),
          _MenuItem(Icons.spa_rounded, 'ফসল ব্যবস্থাপনা', 'Harvests', () => const HarvestsScreen()),
          _MenuItem(Icons.menu_book_rounded, 'খরচের খাতা', 'Expense Notebook', () => const NotebooksScreen()),
          cropDoctor,
          weather,
          _MenuItem(Icons.event_note_rounded, 'বুকিং', 'Bookings', () => const BookingsScreen()),
          messages,
          ...services,
        ];
      case 'buyer':
        return [
          _MenuItem(Icons.inbox_rounded, 'আমার প্রস্তাব', 'My Offers', () => const OffersScreen()),
          _MenuItem(Icons.handshake_rounded, 'লেনদেন', 'Transactions', () => const TradesScreen()),
          _MenuItem(Icons.account_balance_wallet_rounded, 'ওয়ালেট', 'Wallet', () => const WalletScreen()),
          messages,
          weather,
          _MenuItem(Icons.local_shipping_rounded, 'পরিবহন', 'Transport', () => const ServicesScreen(initial: 'transport')),
          _MenuItem(Icons.event_note_rounded, 'বুকিং', 'Bookings', () => const BookingsScreen()),
        ];
      case 'admin':
        return [weather];
      default: // service providers
        return [_MenuItem(Icons.build_circle_outlined, 'আমার সেবা', 'My Services', () => const MyServicesNotice()), weather, cropDoctor, ...services];
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final lang = context.watch<LangController>();
    final items = _items(auth, context.watch<UnreadCounter>());
    final user = auth.user;

    return Scaffold(
      appBar: AppBar(title: Text(lang.tr('মেনু', 'Menu'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        if (user != null)
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(12),
              leading: UserAvatar(src: user['profile_photo'], name: user['name']?.toString(), size: 48),
              title: Row(children: [
                Flexible(child: Text(user['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                const SizedBox(width: 4),
                VerifiedBadge(user['verification_status']),
              ]),
              subtitle: Text(label('role', user['role'], lang.lang)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push(context, const ProfileScreen()),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(lang.tr('লগইন করে ফসল বিক্রি করুন, প্রস্তাব দিন ও সেবা বুক করুন।', 'Log in to sell crops, make offers and book services.')),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => push(context, const LoginScreen()), child: Text(lang.tr('লগইন', 'Login'))),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => push(context, const RegisterScreen()), child: Text(lang.tr('নিবন্ধন করুন', 'Sign up'))),
              ]),
            ),
          ),
        if (auth.isAdmin)
          InfoBox(lang.tr('অ্যাডমিন প্যানেলের পুরো কাজ (ব্যবহারকারী, যাচাই, বাজারদর, অভিযোগ ইত্যাদি) আপাতত ওয়েবসাইটে করুন।',
              'Use the website for the full admin panel (users, verifications, prices, complaints, etc.) for now.')),
        if (items.isNotEmpty)
          Card(
            child: Column(children: [
              for (final item in items)
                ListTile(
                  leading: Icon(item.icon, color: KColors.green),
                  title: Text(lang.tr(item.bn, item.en)),
                  trailing: item.badge > 0 ? Badge(label: Text('${item.badge}')) : const Icon(Icons.chevron_right, color: KColors.muted),
                  onTap: () => push(context, item.build()),
                ),
            ]),
          ),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.translate_rounded, color: KColors.green),
              title: Text(lang.tr('ভাষা', 'Language')),
              trailing: SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'bn', label: Text('বাংলা')), ButtonSegment(value: 'en', label: Text('EN'))],
                selected: {lang.lang},
                showSelectedIcon: false,
                onSelectionChanged: (s) => lang.setLang(s.first),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded, color: KColors.green),
              title: Text(lang.tr('আমাদের সম্পর্কে', 'About')),
              onTap: () => push(context, const AboutScreen()),
            ),
            if (auth.loggedIn)
              ListTile(
                leading: const Icon(Icons.logout_rounded, color: KColors.red),
                title: Text(lang.tr('লগআউট', 'Log out'), style: const TextStyle(color: KColors.red)),
                onTap: () async {
                  if (await confirmDialog(context, message: lang.tr('লগআউট করবেন?', 'Log out?'))) await auth.logout();
                },
              ),
          ]),
        ),
      ]),
    );
  }
}

class MyServicesNotice extends StatelessWidget {
  const MyServicesNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('আমার সেবা', 'My Services'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: InfoBox(context.tr(
          'সেবার প্রোফাইল, যন্ত্র ও যানবাহন যোগ/সম্পাদনা অ্যাপের পরের সংস্করণে আসছে। আপাতত ওয়েবসাইটের "আমার সেবা" পাতা ব্যবহার করুন। বুকিং অনুরোধ এই অ্যাপেই গ্রহণ করতে পারবেন।',
          'Adding and editing your work profile, machines and vehicles is coming in the next app version. For now use "My Services" on the website. You can already handle booking requests in this app.',
        )),
      ),
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('আমাদের সম্পর্কে', 'About'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Center(child: BrandMark(size: 64)),
        const SizedBox(height: 12),
        Center(child: Text(context.tr('কৃষি রথ', 'Krishi Roth'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
        const SizedBox(height: 12),
        Text(context.tr(
          'কৃষি রথ বাংলাদেশের কৃষকদের ন্যায্য দামে সরাসরি ক্রেতার কাছে ফসল বিক্রি, বাজারদর দেখা, ফসল ও খরচের হিসাব রাখা, শ্রমিক-যন্ত্র-পরিবহন খোঁজা এবং এআই সহায়কের কাছে প্রশ্ন করার সুযোগ দেয়।',
          'Krishi Roth helps Bangladeshi farmers sell crops directly to buyers at fair prices, check market prices, keep harvest and expense records, find labour, machinery and transport, and ask an AI assistant farming questions.',
        )),
        const SizedBox(height: 16),
        Text('${context.tr('সার্ভার', 'Server')}: ${AppConfig.apiUrl}', style: const TextStyle(color: KColors.muted, fontSize: 12)),
      ]),
    );
  }
}
