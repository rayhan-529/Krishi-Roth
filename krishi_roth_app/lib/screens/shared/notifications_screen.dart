import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/unread_counter.dart';
import '../../widgets/ui.dart';
import '../farmer/my_listings.dart' show StatusTabs;
import '../routes.dart';

const _icons = {
  'offer_new': Icons.mark_email_unread_outlined,
  'offer_accepted': Icons.check_circle_outline,
  'offer_rejected': Icons.cancel_outlined,
  'booking_new': Icons.move_to_inbox_outlined,
  'booking_status': Icons.event_outlined,
  'harvest_reminder': Icons.alarm,
  'market_price': Icons.bar_chart,
  'trade_update': Icons.handshake_outlined,
  'announcement': Icons.campaign_outlined,
  'verification': Icons.verified_user_outlined,
  'message': Icons.chat_bubble_outline,
  'review': Icons.star_outline,
};

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _unreadOnly = false;
  Key _key = UniqueKey();
  final _readIds = <int>{};
  final _deletedIds = <int>{};

  Future<void> _markRead(Map<String, dynamic> n) async {
    final id = toInt(n['id']);
    if (toBool(n['is_read']) || _readIds.contains(id)) return;
    setState(() => _readIds.add(id));
    try {
      await Api.patch('/notifications/$id/read');
    } catch (_) {}
    if (mounted) context.read<UnreadCounter>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('নোটিফিকেশন', 'Notifications')),
        actions: [
          IconButton(
            tooltip: context.tr('সব পড়া হয়েছে', 'Mark all read'),
            icon: const Icon(Icons.done_all),
            onPressed: () async {
              final res = await runAction(context, () => Api.patch('/notifications/read-all'));
              if (res != null && context.mounted) {
                context.read<UnreadCounter>().refresh();
                setState(() => _key = UniqueKey());
              }
            },
          ),
        ],
      ),
      body: Column(children: [
        StatusTabs(
          tabs: [('all', context.tr('সব', 'All')), ('unread', context.tr('অপঠিত', 'Unread'))],
          active: _unreadOnly ? 'unread' : 'all',
          onChanged: (k) => setState(() => _unreadOnly = k == 'unread'),
        ),
        Expanded(
          child: PagedList(
            key: ValueKey('$_unreadOnly$_key'),
            fetch: (page) => Api.get('/notifications', {'unread_only': _unreadOnly, 'page': page}),
            itemBuilder: (context, n, _) {
              final id = toInt(n['id']);
              if (_deletedIds.contains(id)) return const SizedBox.shrink();
              final lang = context.lang;
              final read = toBool(n['is_read']) || _readIds.contains(id);
              return Dismissible(
                key: ValueKey('n$id'),
                direction: DismissDirection.endToStart,
                background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: KColors.red)),
                onDismissed: (_) {
                  setState(() => _deletedIds.add(id));
                  final unread = context.read<UnreadCounter>();
                  Api.delete('/notifications/$id').then((_) => unread.refresh()).catchError((_) {});
                },
                child: Card(
                  color: read ? Colors.white : KColors.greenSoft,
                  child: ListTile(
                    leading: Icon(_icons[n['type']] ?? Icons.notifications_none, color: KColors.green),
                    title: Text(n['title']?.toString() ?? '', style: TextStyle(fontWeight: read ? FontWeight.w500 : FontWeight.w700)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if ((n['body'] ?? '').toString().isNotEmpty) Text(n['body'].toString()),
                      Text(timeAgo(n['created_at'], lang), style: const TextStyle(fontSize: 11, color: KColors.muted)),
                    ]),
                    onTap: () {
                      _markRead(n);
                      openLink(context, n['link']?.toString());
                    },
                  ),
                ),
              );
            },
            empty: EmptyView(icon: Icons.notifications_none, title: context.tr('কোনো নোটিফিকেশন নেই', 'No notifications')),
          ),
        ),
      ]),
    );
  }
}
