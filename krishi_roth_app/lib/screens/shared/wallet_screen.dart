import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../farmer/my_listings.dart' show StatusTabs;
import '../home_shell.dart';

const _txIcon = {
  'deposit': Icons.add,
  'withdrawal': Icons.upload,
  'withdrawal_refund': Icons.refresh,
  'escrow_hold': Icons.shield_outlined,
  'escrow_release': Icons.handshake_outlined,
  'escrow_receive': Icons.account_balance_wallet_outlined,
  'escrow_refund': Icons.refresh,
  'adjustment': Icons.edit_outlined,
};

/// Wallet: balance, "Add balance" (bKash/Nagad/Rocket + TrxID, approved by an admin),
/// "Withdraw", request status and the ledger.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Key _key = UniqueKey();
  String _tab = 'history';

  void _reload() => setState(() => _key = UniqueKey());

  Future<void> _openForm(Map<String, dynamic> info, bool deposit) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => deposit ? _DepositSheet(info: info) : _WithdrawSheet(info: info),
    );
    if (done == true) {
      _tab = deposit ? 'deposits' : 'withdrawals';
      _reload();
    }
  }

  Widget _side(String label, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final isBuyer = context.watch<AuthController>().isBuyer;
    return Scaffold(
      appBar: kAppBar(context, context.tr('আমার ওয়ালেট', 'My wallet')),
      body: FetchBuilder(
        key: _key,
        fetch: () => Api.get('/wallet'),
        builder: (context, res, reload) {
          final lang = context.lang;
          final info = res.map;
          final w = asMap(info['wallet']);
          final pendingDeposits = asMap(info['pending_deposits']);
          final available = toNum(w['available']) ?? 0;
          final steps = [
            (Icons.add, context.tr('ব্যালেন্স যোগ', 'Add balance'), context.tr('বিকাশ/নগদে টাকা পাঠিয়ে TrxID দিন', 'Send by bKash/Nagad, enter TrxID')),
            (Icons.shield_outlined, context.tr('সেফ ট্রেডে দিন', 'Pay safely'), context.tr('টাকা কৃষি রথে জমা থাকে', 'Krishi Roth holds the money')),
            (Icons.local_shipping_outlined, context.tr('ফসল বুঝে নিন', 'Receive crop'), context.tr('পেয়ে নিশ্চিত করুন', 'Confirm when it arrives')),
            (
              Icons.account_balance_wallet_outlined,
              context.tr('কৃষক টাকা পান', 'Farmer is paid'),
              context.tr('না জানালে ${fmtNum(info['auto_release_days'], lang)} দিনে স্বয়ংক্রিয়', 'Auto after ${info['auto_release_days']} days'),
            ),
          ];
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(padding: const EdgeInsets.all(12), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [KColors.greenDeep, KColors.green]), borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('ব্যবহারযোগ্য ব্যালেন্স', 'Available balance'), style: const TextStyle(color: Colors.white70)),
                  Text(money(available, lang), style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
                  Row(children: [
                    const Icon(Icons.shield_outlined, size: 16, color: KColors.leaf),
                    const SizedBox(width: 4),
                    Text(context.tr('সেফ ট্রেড দিয়ে সুরক্ষিত', 'Protected by Safe Trade'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                  const Divider(color: Colors.white24, height: 24),
                  Row(children: [
                    _side(context.tr('সেফ ট্রেডে জমা', 'In Safe Trade'), money(w['escrow'], lang)),
                    _side(context.tr('তোলার অপেক্ষায়', 'Withdrawing'), money(w['pending_withdrawal'], lang)),
                    _side(context.tr('যাচাইয়ের অপেক্ষায়', 'Being verified'), money(pendingDeposits['amount'], lang)),
                  ]),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: FilledButton.icon(onPressed: () => _openForm(info, true), icon: const Icon(Icons.add), label: Text(context.tr('ব্যালেন্স যোগ', 'Add balance')))),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton.icon(onPressed: () => _openForm(info, false), icon: const Icon(Icons.upload), label: Text(context.tr('টাকা তুলুন', 'Withdraw')))),
              ]),
              const SizedBox(height: 12),
              if (isBuyer && available == 0 && toInt(pendingDeposits['count']) == 0)
                InfoBox(context.tr('ফসল কিনতে আগে ব্যালেন্স যোগ করুন। সব কেনাকাটা সেফ ট্রেডে সুরক্ষিত।', 'Add balance before buying. Every purchase is protected by Safe Trade.')),
              SectionCard(
                title: context.tr('সেফ ট্রেড কীভাবে কাজ করে', 'How Safe Trade works'),
                child: Column(children: [
                  for (final (icon, title, text) in steps)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: CircleAvatar(radius: 16, backgroundColor: KColors.greenSoft, child: Icon(icon, size: 18, color: KColors.green)),
                      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(text),
                    ),
                ]),
              ),
              StatusTabs(
                tabs: [
                  ('history', context.tr('লেনদেনের ইতিহাস', 'History')),
                  ('deposits', context.tr('ব্যালেন্স যোগের অনুরোধ', 'Add requests')),
                  ('withdrawals', context.tr('টাকা তোলার অনুরোধ', 'Withdrawals')),
                ],
                active: _tab,
                onChanged: (t) => setState(() => _tab = t),
              ),
              _WalletList(key: ValueKey(_tab), kind: _tab),
            ]),
          );
        },
      ),
    );
  }
}

class _WalletList extends StatelessWidget {
  const _WalletList({super.key, required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) {
    final history = kind == 'history';
    return FetchBuilder(
      inline: true,
      fetch: () => Api.get(history ? '/wallet/transactions' : '/wallet/$kind', history ? {'limit': 50} : null),
      builder: (context, res, _) {
        final lang = context.lang;
        final items = res.list;
        if (items.isEmpty) {
          return EmptyView(
            icon: Icons.account_balance_wallet_outlined,
            title: history ? context.tr('এখনো কোনো লেনদেন নেই', 'No transactions yet') : context.tr('কোনো অনুরোধ নেই', 'No requests'),
          );
        }
        return Card(
          child: Column(children: [
            for (final t in items)
              if (history)
                ListTile(
                  leading: CircleAvatar(backgroundColor: KColors.greenSoft, child: Icon(_txIcon[t['type']] ?? Icons.account_balance_wallet_outlined, color: KColors.green, size: 20)),
                  title: Text(label('walletTx', t['type'], lang), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${dateTime(t['created_at'], lang)}${t['trade_id'] != null ? ' · ${context.tr('লেনদেন', 'Trade')} #${t['trade_id']}' : ''}'),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(
                      '${(toNum(t['amount']) ?? 0) >= 0 ? '+' : '−'}${money((toNum(t['amount']) ?? 0).abs(), lang)}',
                      style: TextStyle(fontWeight: FontWeight.w700, color: (toNum(t['amount']) ?? 0) >= 0 ? KColors.green : KColors.text),
                    ),
                    Text('${context.tr('ব্যালেন্স', 'Bal.')} ${money(t['available_after'], lang)}', style: const TextStyle(fontSize: 11, color: KColors.muted)),
                  ]),
                )
              else
                ListTile(
                  leading: CircleAvatar(backgroundColor: KColors.greenSoft, child: Icon(kind == 'deposits' ? Icons.add : Icons.upload, color: KColors.green, size: 20)),
                  title: Text('${label('walletMethod', t['method'], lang)} · ${kind == 'deposits' ? 'TrxID ${t['trx_id']}' : t['account_number']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text([
                    dateTime(t['created_at'], lang),
                    if ((t['admin_note'] ?? '').toString().isNotEmpty) t['admin_note'].toString(),
                    if ((t['payout_reference'] ?? '').toString().isNotEmpty) 'TrxID ${t['payout_reference']}',
                  ].join(' · ')),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(money(t['amount'], lang), style: const TextStyle(fontWeight: FontWeight.w700)),
                    StatusBadge(kind == 'deposits' ? 'depositStatus' : 'withdrawalStatus', t['status']),
                  ]),
                ),
          ]),
        );
      },
    );
  }
}

class _DepositSheet extends StatefulWidget {
  const _DepositSheet({required this.info});
  final Map<String, dynamic> info;

  @override
  State<_DepositSheet> createState() => _DepositSheetState();
}

class _DepositSheetState extends State<_DepositSheet> {
  late final List<Map<String, dynamic>> _methods = asMapList(widget.info['payment_numbers']);
  late String _method = _methods.isEmpty ? 'bkash' : _methods.first['method'].toString();
  final _amount = TextEditingController();
  final _sender = TextEditingController();
  final _trx = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _amount.dispose();
    _sender.dispose();
    _trx.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
      _errors = {};
    });
    try {
      final res = await Api.post('/wallet/deposits', {
        'method': _method,
        'amount': toNum(_amount.text.trim()) ?? _amount.text.trim(),
        'sender_number': _sender.text.trim(),
        'trx_id': _trx.text.trim(),
      });
      if (!mounted) return;
      showToast(context, res.message);
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _errors = e.errors;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final limits = asMap(widget.info['limits']);
    final platform = _methods.where((m) => m['method'] == _method).firstOrNull;
    final methodName = label('walletMethod', _method, lang);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.tr('ব্যালেন্স যোগ করুন', 'Add balance'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (_methods.isEmpty)
            InfoBox(context.tr('অ্যাডমিন এখনো টাকা পাঠানোর নম্বর যোগ করেননি। পরে চেষ্টা করুন।', 'The administrator has not set a payment number yet. Please try later.'), tone: Tone.amber)
          else ...[
            SegmentedButton<String>(
              segments: [for (final m in _methods) ButtonSegment(value: m['method'].toString(), label: Text(label('walletMethod', m['method'], lang)))],
              selected: {_method},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
            const SizedBox(height: 12),
            Text(context.tr('১. $methodName অ্যাপ থেকে এই নম্বরে "Send Money" করুন:', '1. In your $methodName app, "Send Money" to:')),
            if (platform != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.copy, size: 18),
                  label: Text(platform['number'].toString(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  onPressed: () async {
                    final msg = context.trr('নম্বর কপি হয়েছে', 'Number copied');
                    await Clipboard.setData(ClipboardData(text: platform['number'].toString()));
                    if (context.mounted) showToast(context, msg);
                  },
                ),
              ),
            Text(context.tr('২. পাঠানোর পর SMS-এ যে TrxID আসবে, সেটা নিচে দিন।', '2. Enter the TrxID from the confirmation SMS below.')),
            Text(context.tr('৩. অ্যাডমিন যাচাই করলে ব্যালেন্স যোগ হবে (সাধারণত কয়েক ঘণ্টার মধ্যে)।', '3. Your balance is added once an admin verifies it (usually within a few hours).')),
            const SizedBox(height: 12),
            if (_error != null) InfoBox(_error!, tone: Tone.red, icon: Icons.error_outline),
            KTextField(
              controller: _amount,
              label: context.tr('টাকার পরিমাণ (৳)', 'Amount (৳)'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              helper: '৳${fmtNum(limits['min_deposit'], lang)} – ৳${fmtNum(limits['max_deposit'], lang)}',
              error: _errors['amount'],
            ),
            KTextField(controller: _sender, label: context.tr('যে নম্বর থেকে পাঠিয়েছেন', 'Your sending number'), hint: '01XXXXXXXXX', keyboardType: TextInputType.phone, error: _errors['sender_number']),
            KTextField(controller: _trx, label: 'TrxID', hint: '9ABC1D2E3F', maxLength: 40, error: _errors['trx_id']),
            FilledButton(onPressed: _busy ? null : _submit, child: Text(context.tr('অনুরোধ পাঠান', 'Submit request'))),
          ],
        ]),
      ),
    );
  }
}

class _WithdrawSheet extends StatefulWidget {
  const _WithdrawSheet({required this.info});
  final Map<String, dynamic> info;

  @override
  State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  String _method = 'bkash';
  final _account = TextEditingController();
  final _amount = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _account.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
      _errors = {};
    });
    try {
      final res = await Api.post('/wallet/withdrawals', {
        'method': _method,
        'account_number': _account.text.trim(),
        'amount': toNum(_amount.text.trim()) ?? _amount.text.trim(),
      });
      if (!mounted) return;
      showToast(context, res.message);
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _errors = e.errors;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final available = toNum(asMap(widget.info['wallet'])['available']) ?? 0;
    final minWithdrawal = toNum(asMap(widget.info['limits'])['min_withdrawal']) ?? 0;
    final canWithdraw = available >= minWithdrawal;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.tr('টাকা তুলুন', 'Withdraw'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${context.tr('তোলা যাবে', 'Available to withdraw')}: '),
            TextSpan(text: money(available, lang), style: const TextStyle(fontWeight: FontWeight.w800, color: KColors.green)),
          ])),
          const SizedBox(height: 12),
          if (_error != null) InfoBox(_error!, tone: Tone.red, icon: Icons.error_outline),
          SelectField(
            label: context.tr('কোথায় নেবেন', 'Receive by'),
            value: _method,
            options: [for (final m in ['bkash', 'nagad', 'rocket']) MapEntry(m, label('walletMethod', m, lang))],
            onChanged: (v) => setState(() => _method = v),
          ),
          KTextField(controller: _account, label: context.tr('আপনার নম্বর', 'Your number'), hint: '01XXXXXXXXX', keyboardType: TextInputType.phone, error: _errors['account_number']),
          KTextField(
            controller: _amount,
            label: context.tr('টাকার পরিমাণ (৳)', 'Amount (৳)'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            error: _errors['amount'],
            suffix: TextButton(
              onPressed: () => setState(() => _amount.text = available == available.roundToDouble() ? available.toInt().toString() : available.toString()),
              child: Text(context.tr('সব', 'All')),
            ),
          ),
          FilledButton(onPressed: _busy || !canWithdraw ? null : _submit, child: Text(context.tr('টাকা তোলার অনুরোধ', 'Request withdrawal'))),
          if (!canWithdraw)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.tr('কমপক্ষে ৳${fmtNum(minWithdrawal, lang)} থাকলে তুলতে পারবেন।', 'You can withdraw once you have at least ৳${fmtNum(minWithdrawal, lang)}.'),
                style: const TextStyle(fontSize: 12, color: KColors.muted),
              ),
            ),
        ]),
      ),
    );
  }
}
