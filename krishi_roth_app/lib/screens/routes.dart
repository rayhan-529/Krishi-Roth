import 'package:material_ui/material_ui.dart';

import 'farmer/harvests.dart';
import 'farmer/my_listings.dart';
import 'farmer/notebooks.dart';
import 'market/listing_details.dart';
import 'market/market_prices.dart';
import 'market/marketplace.dart';
import 'services/services.dart';
import 'shared/bookings.dart';
import 'shared/chatbot_screen.dart';
import 'shared/crop_doctor_screen.dart';
import 'shared/messages_screen.dart';
import 'shared/notifications_screen.dart';
import 'shared/offers.dart';
import 'shared/trades.dart';
import 'shared/wallet_screen.dart';
import 'shared/weather_screen.dart';

Future<T?> push<T>(BuildContext context, Widget screen) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

/// Opens a web-style link from the API (notification links such as "/trades/12").
void openLink(BuildContext context, String? link) {
  if (link == null || link.isEmpty) return;
  final seg = Uri.tryParse(link)?.pathSegments ?? const [];
  if (seg.isEmpty) return;
  int? idAt(int i) => seg.length > i ? int.tryParse(seg[i]) : null;
  final sub = seg.length > 1 ? seg[1] : '';

  final Widget? screen = switch (seg[0]) {
    'trades' => idAt(1) != null ? TradeDetailsScreen(id: idAt(1)!) : const TradesScreen(),
    'listings' => idAt(1) != null ? ListingDetailsScreen(id: idAt(1)!) : null,
    'bookings' => idAt(1) != null ? BookingDetailsScreen(id: idAt(1)!) : const BookingsScreen(),
    'messages' => idAt(1) != null ? ThreadScreen(id: idAt(1)!) : const ConversationsScreen(),
    'offers' => const OffersScreen(),
    'wallet' => const WalletScreen(),
    'notifications' => const NotificationsScreen(),
    'market-prices' => const MarketPricesScreen(),
    'marketplace' => const MarketplaceScreen(),
    'chatbot' => const ChatbotScreen(),
    'weather' => const WeatherScreen(),
    'crop-doctor' => const CropDoctorScreen(),
    'services' => ServicesScreen(initial: sub.isEmpty ? 'labour' : sub),
    'farmer' => switch (sub) {
        'harvests' => const HarvestsScreen(),
        'notebooks' => idAt(2) != null ? NotebookEditorScreen(id: idAt(2)!) : const NotebooksScreen(),
        'listings' => const MyListingsScreen(),
        _ => null,
      },
    _ => null,
  };
  if (screen != null) push(context, screen);
}
