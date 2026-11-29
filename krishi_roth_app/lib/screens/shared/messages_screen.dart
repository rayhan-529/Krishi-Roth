import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/unread_counter.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';
import '../market/listing_details.dart';
import '../routes.dart';

/// Buyer <-> farmer conversations.
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  Key _key = UniqueKey();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: kAppBar(context, context.tr('বার্তা', 'Messages')),
      body: FetchBuilder(
        key: _key,
        fetch: () => Api.get('/conversations'),
        builder: (context, res, reload) {
          final lang = context.lang;
          final list = res.list;
          if (list.isEmpty) {
            return EmptyView(
              icon: Icons.chat_bubble_outline,
              title: context.tr('কোনো বার্তা নেই', 'No messages'),
              text: context.tr('ফসলের বিজ্ঞাপন থেকে কৃষককে বার্তা পাঠানো যায়।', 'You can message a farmer from a crop listing.'),
            );
          }
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final c = list[i];
                final unread = toInt(c['unread']);
                return ListTile(
                  tileColor: Colors.white,
                  leading: UserAvatar(src: c['other_photo'], name: c['other_name']?.toString()),
                  title: Text(c['other_name']?.toString() ?? '', style: TextStyle(fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w600)),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${pick(c, 'crop', lang)} · ${timeAgo(c['last_message_at'], lang)}', style: const TextStyle(fontSize: 12)),
                    Text(c['last_message']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontStyle: FontStyle.italic)),
                  ]),
                  trailing: unread > 0 ? Badge(label: Text('$unread')) : null,
                  onTap: () async {
                    final counter = context.read<UnreadCounter>();
                    await push(context, ThreadScreen(id: toInt(c['id'])));
                    setState(() => _key = UniqueKey());
                    counter.refresh();
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// One conversation; checks for replies every 20 seconds.
class ThreadScreen extends StatefulWidget {
  const ThreadScreen({super.key, required this.id});
  final int id;

  @override
  State<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends State<ThreadScreen> {
  Map<String, dynamic>? _conversation;
  List<Map<String, dynamic>> _messages = [];
  Object? _error;
  bool _busy = false;
  Timer? _timer;
  final _text = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await Api.get('/conversations/${widget.id}');
      if (!mounted) return;
      final before = _messages.length;
      setState(() {
        _conversation = asMap(res.map['conversation']);
        _messages = asMapList(res.map['messages']);
        _error = null;
      });
      if (_messages.length != before) _toEnd();
    } catch (e) {
      if (mounted && _conversation == null) setState(() => _error = e);
    }
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    setState(() => _busy = true);
    try {
      final res = await Api.post('/conversations/${widget.id}/messages', {'body': body});
      if (!mounted) return;
      setState(() {
        _messages = [..._messages, res.map];
        _text.clear();
      });
      _toEnd();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Scaffold(appBar: AppBar(), body: ErrorView(error: _error!, onRetry: _load));
    if (_conversation == null) return Scaffold(appBar: AppBar(), body: const Loader());
    final c = _conversation!;
    final lang = context.lang;
    final me = context.watch<AuthController>().userId;
    final otherName = (toInt(c['farmer_id']) == me ? c['buyer_name'] : c['farmer_name'])?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(otherName),
          if (c['listing_id'] != null)
            GestureDetector(
              onTap: () => push(context, ListingDetailsScreen(id: toInt(c['listing_id']))),
              child: Text(pick(c, 'crop', lang), style: const TextStyle(fontSize: 13, color: KColors.green)),
            ),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(12),
            itemCount: _messages.length,
            itemBuilder: (context, i) {
              final m = _messages[i];
              final mine = toInt(m['sender_id']) == me;
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: mine ? KColors.green : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: mine ? null : Border.all(color: KColors.border),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(m['body']?.toString() ?? '', style: TextStyle(color: mine ? Colors.white : KColors.text)),
                    const SizedBox(height: 2),
                    Text(timeAgo(m['created_at'], lang), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : KColors.muted)),
                  ]),
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            color: Colors.white,
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 2000,
                  decoration: InputDecoration(hintText: context.tr('বার্তা লিখুন...', 'Write a message...'), counterText: ''),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(onPressed: _busy ? null : _send, icon: const Icon(Icons.send)),
            ]),
          ),
        ),
      ]),
    );
  }
}
