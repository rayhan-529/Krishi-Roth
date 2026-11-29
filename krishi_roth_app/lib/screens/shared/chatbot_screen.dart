import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../widgets/ui.dart';
import '../auth/login_screen.dart';
import '../home_shell.dart';
import '../routes.dart';

const _examples = [
  ('ধানের পাতায় হলুদ দাগ কেন হচ্ছে?', 'Why are there yellow spots on rice leaves?'),
  ('ধানে কোন সার ব্যবহার করা উচিত?', 'Which fertilizer should I use for rice?'),
  ('ধান কখন কাটতে হবে?', 'When should I harvest rice?'),
  ('উৎপাদন খরচ কীভাবে কমানো যায়?', 'How can I reduce production costs?'),
  ('১ বিঘা জমিতে কত কেজি ধানের বীজ লাগে?', 'How much rice seed do I need for 1 bigha?'),
];

/// AI agricultural assistant with saved conversations.
class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({super.key});

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen> {
  bool? _configured;
  Object? _statusError;
  int? _activeId;
  final _messages = <Map<String, dynamic>>[];
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;
  bool _loadingThread = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    setState(() => _statusError = null);
    try {
      final res = await Api.get('/chatbot/status');
      if (mounted) setState(() => _configured = toBool(res.map['configured']));
    } catch (e) {
      if (mounted) setState(() => _statusError = e);
    }
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  void _newChat() => setState(() {
        _activeId = null;
        _messages.clear();
        _error = null;
      });

  Future<void> _open(int id) async {
    setState(() {
      _activeId = id;
      _error = null;
      _loadingThread = true;
    });
    try {
      final res = await Api.get('/chatbot/conversations/$id');
      if (!mounted) return;
      setState(() => _messages
        ..clear()
        ..addAll(asMapList(res.map['messages'])));
      _toEnd();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loadingThread = false);
    }
  }

  Future<void> _send([String? question]) async {
    final message = (question ?? _text.text).trim();
    if (message.length < 2 || _sending) return;
    final lang = context.read<LangController>().lang;
    setState(() {
      _text.clear();
      _error = null;
      _messages.add({'role': 'user', 'content': message});
      _sending = true;
    });
    _toEnd();
    try {
      final res = await Api.post('/chatbot/messages', {
        'conversation_id': ?_activeId,
        'message': message,
        'language': lang,
      });
      if (!mounted) return;
      setState(() {
        _messages.add(asMap(res.map['reply']));
        _activeId ??= toInt(res.map['conversation_id']);
      });
      _toEnd();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _text.text = message;
        _messages.removeLast();
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _history() async {
    final picked = await showModalBottomSheet<int>(context: context, showDragHandle: true, isScrollControlled: true, builder: (_) => const _HistorySheet());
    if (picked == -1) {
      _newChat();
    } else if (picked != null) {
      _open(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final ready = _configured == true && auth.loggedIn;
    return Scaffold(
      appBar: kAppBar(
        context,
        context.tr('এআই কৃষি সহায়ক', 'AI farming assistant'),
        actions: [
          if (ready) ...[
            IconButton(tooltip: context.tr('আগের প্রশ্ন', 'Saved chats'), icon: const Icon(Icons.history), onPressed: _history),
            IconButton(tooltip: context.tr('নতুন প্রশ্ন', 'New chat'), icon: const Icon(Icons.add_comment_outlined), onPressed: _newChat),
          ],
        ],
      ),
      body: _body(context, auth),
    );
  }

  Widget _body(BuildContext context, AuthController auth) {
    if (_statusError != null) return ErrorView(error: _statusError!, onRetry: _loadStatus);
    if (_configured == null) return const Loader();
    if (_configured == false) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: InfoBox(
          context.tr('এআই চ্যাটবট এখনো চালু করা হয়নি। সার্ভারে AI_API_KEY দেওয়া নেই; অ্যাডমিন key দিলে এটি কাজ করবে।',
              'The AI chatbot is not configured yet. No AI_API_KEY is set on the server; it will work once an administrator adds the key.'),
          tone: Tone.amber,
        ),
      );
    }
    if (!auth.loggedIn) {
      return EmptyView(
        icon: Icons.auto_awesome,
        title: context.tr('এআই সহায়ক ব্যবহার করতে লগইন করুন।', 'Please log in to use the AI assistant.'),
        action: FilledButton(onPressed: () => push(context, const LoginScreen()), child: Text(context.tr('লগইন', 'Log in'))),
      );
    }

    return Column(children: [
      Expanded(
        child: _loadingThread
            ? const Loader(inline: true)
            : ListView(controller: _scroll, padding: const EdgeInsets.all(12), children: [
                if (_messages.isEmpty) ...[
                  Text(context.tr('নিচের যেকোনো প্রশ্নে চাপ দিন অথবা নিজের প্রশ্ন লিখুন:', 'Tap an example or type your own question:'), style: const TextStyle(color: KColors.muted)),
                  const SizedBox(height: 8),
                  for (final (bn, en) in _examples)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(12)),
                        onPressed: () => _send(context.trr(bn, en)),
                        child: Text(context.tr(bn, en), style: const TextStyle(fontWeight: FontWeight.w500)),
                      ),
                    ),
                ],
                for (final m in _messages) _Bubble(text: m['content']?.toString() ?? '', mine: m['role'] == 'user'),
                if (_sending)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: KColors.border)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        const SizedBox(width: 8),
                        Text(context.tr('উত্তর লেখা হচ্ছে...', 'Writing an answer...')),
                      ]),
                    ),
                  ),
              ]),
      ),
      if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: InfoBox(_error!, tone: Tone.red, icon: Icons.error_outline)),
      SafeArea(
        top: false,
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 2000,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(hintText: context.tr('আপনার প্রশ্ন লিখুন...', 'Type your question...'), counterText: ''),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(onPressed: _sending || _text.text.trim().length < 2 ? null : () => _send(), icon: const Icon(Icons.send)),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                context.tr('এআই-এর উত্তর সাধারণ পরামর্শ। সার/কীটনাশকের মাত্রা উপজেলা কৃষি কর্মকর্তা বা কৃষি কল সেন্টার (১৬১২৩)-এ মিলিয়ে নিন।',
                    'AI answers are general advice. Confirm fertilizer or pesticide doses with your Upazila Agriculture Officer or the agriculture call centre (16123).'),
                style: const TextStyle(fontSize: 10.5, color: KColors.muted),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.mine});
  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? KColors.green : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: mine ? null : Border.all(color: KColors.border),
        ),
        child: SelectableText(text, style: TextStyle(color: mine ? Colors.white : KColors.text, height: 1.45)),
      ),
    );
  }
}

/// Saved conversations. Pops with an id, or -1 for "new chat".
class _HistorySheet extends StatefulWidget {
  const _HistorySheet();

  @override
  State<_HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<_HistorySheet> {
  Key _key = UniqueKey();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: FetchBuilder(
        key: _key,
        fetch: () => Api.get('/chatbot/conversations'),
        builder: (context, res, _) {
          final lang = context.lang;
          return ListView(children: [
            ListTile(
              leading: const Icon(Icons.add, color: KColors.green),
              title: Text(context.tr('নতুন প্রশ্ন', 'New chat'), style: const TextStyle(fontWeight: FontWeight.w700, color: KColors.green)),
              onTap: () => Navigator.pop(context, -1),
            ),
            for (final c in res.list)
              ListTile(
                title: Text(c['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(timeAgo(c['updated_at'], lang)),
                onTap: () => Navigator.pop(context, toInt(c['id'])),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final r = await runAction(context, () => Api.delete('/chatbot/conversations/${c['id']}'), toastSuccess: false);
                    if (r != null) setState(() => _key = UniqueKey());
                  },
                ),
              ),
          ]);
        },
      ),
    );
  }
}
