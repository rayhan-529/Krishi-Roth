import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_theme.dart';
import '../core/api_client.dart';
import '../core/formatting.dart';
import '../core/language.dart';
import '../core/value_labels.dart';

export '../core/value_labels.dart' show Tone;

// ---------------------------------------------------------------- feedback

void showToast(BuildContext context, String message, {bool error = false}) {
  if (message.isEmpty) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(SnackBar(
    content: Text(message),
    behavior: SnackBarBehavior.floating,
    backgroundColor: error ? KColors.red : KColors.greenDeep,
  ));
}

Future<bool> confirmDialog(BuildContext context, {required String message, String? title, String? confirmText, bool danger = true}) async {
  final lang = context.read<LangController>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: title == null ? null : Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(lang.tr('না', 'No'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: KColors.red) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmText ?? lang.tr('হ্যাঁ', 'Yes')),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Asks for a reason (reject, cancel, dispute). Returns null when cancelled.
Future<String?> reasonDialog(BuildContext context, {required String title, String? message, required String reasonLabel, bool required = true}) async {
  final lang = context.read<LangController>();
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (message != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(message)),
          TextField(
            controller: controller,
            maxLines: 3,
            maxLength: 500,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: reasonLabel),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(lang.tr('বাতিল', 'Cancel'))),
          FilledButton(
            onPressed: required && controller.text.trim().length < 3 ? null : () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(lang.tr('নিশ্চিত করুন', 'Confirm')),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return result;
}

/// Runs an API action, shows its message, and reports errors as a toast.
Future<ApiResponse?> runAction(BuildContext context, Future<ApiResponse> Function() action, {bool toastSuccess = true}) async {
  try {
    final res = await action();
    if (context.mounted && toastSuccess) showToast(context, res.message);
    return res;
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
    return null;
  }
}

// ---------------------------------------------------------------- states

class Loader extends StatelessWidget {
  const Loader({super.key, this.inline = false});
  final bool inline;

  @override
  Widget build(BuildContext context) {
    if (inline) {
      return const Padding(padding: EdgeInsets.all(16), child: Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3))));
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(strokeWidth: 3),
          const SizedBox(height: 12),
          Text(
            context.tr('লোড হচ্ছে... প্রথমবার সার্ভার চালু হতে একটু সময় লাগতে পারে।', 'Loading... the server may take a moment to wake up the first time.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: KColors.muted, fontSize: 13),
          ),
        ]),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_rounded, size: 44, color: KColors.red),
          const SizedBox(height: 10),
          Text(error.toString(), textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: Text(context.tr('আবার চেষ্টা করুন', 'Try again'))),
          ],
        ]),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.title, this.text, this.icon = Icons.inbox_outlined, this.action});
  final String title;
  final String? text;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(color: KColors.greenSoft, shape: BoxShape.circle),
            child: Icon(icon, size: 34, color: KColors.green),
          ),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (text != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(text!, textAlign: TextAlign.center, style: const TextStyle(color: KColors.muted))),
          if (action != null) Padding(padding: const EdgeInsets.only(top: 14), child: action!),
        ]),
      ),
    );
  }
}

class InfoBox extends StatelessWidget {
  const InfoBox(this.text, {super.key, this.tone = Tone.grey, this.icon});
  final String text;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = tone == Tone.grey ? (KColors.blueSoft, KColors.blue) : toneColors(tone);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon ?? Icons.info_outline, size: 20, color: fg),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: fg))),
      ]),
    );
  }
}

// ---------------------------------------------------------------- badges & people

(Color, Color) toneColors(Tone? tone) => switch (tone) {
      Tone.green => (KColors.greenSoft, KColors.greenDark),
      Tone.amber => (KColors.amberSoft, KColors.amber),
      Tone.red => (KColors.redSoft, KColors.red),
      _ => (KColors.greySoft, const Color(0xFF374151)),
    };

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.tone = Tone.grey});
  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.group, this.value, {super.key});
  final String group;
  final dynamic value;

  @override
  Widget build(BuildContext context) {
    final v = value?.toString() ?? '';
    if (v.isEmpty) return const SizedBox.shrink();
    return Pill(label(group, v, context.lang), tone: statusTone(v));
  }
}

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge(this.status, {super.key, this.size = 16});
  final dynamic status;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (status != 'verified') return const SizedBox.shrink();
    return Tooltip(message: context.tr('যাচাইকৃত', 'Verified'), child: Icon(Icons.verified, size: size, color: KColors.blue));
  }
}

class Stars extends StatelessWidget {
  const Stars({super.key, this.value, this.count, this.size = 15});
  final dynamic value;
  final dynamic count;
  final double size;

  @override
  Widget build(BuildContext context) {
    final rating = toNum(value) ?? 0;
    final reviews = toInt(count);
    final lang = context.lang;
    if (reviews == 0 && rating == 0) {
      return Text(context.tr('এখনো রেটিং নেই', 'No ratings yet'), style: TextStyle(fontSize: size - 2, color: KColors.muted));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 1; i <= 5; i++)
        Icon(
          rating >= i ? Icons.star_rounded : (rating >= i - 0.5 ? Icons.star_half_rounded : Icons.star_outline_rounded),
          size: size,
          color: const Color(0xFFF59E0B),
        ),
      const SizedBox(width: 4),
      Text('${fmtNum(rating, lang, maxFraction: 1)} (${fmtNum(reviews, lang)})', style: TextStyle(fontSize: size - 3, color: KColors.muted)),
    ]);
  }
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.src, this.name, this.size = 40});
  final dynamic src;
  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = Api.mediaUrl(src);
    final trimmed = (name ?? '').trim();
    final initial = trimmed.isEmpty ? '?' : String.fromCharCode(trimmed.runes.first).toUpperCase();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: KColors.greenSoft,
      foregroundImage: url == null ? null : NetworkImage(url),
      child: Text(initial, style: TextStyle(color: KColors.green, fontWeight: FontWeight.w700, fontSize: size * 0.4)),
    );
  }
}

class NetImage extends StatelessWidget {
  const NetImage(this.path, {super.key, this.fallback = Icons.grass_rounded, this.iconSize = 34});
  final dynamic path;
  final IconData fallback;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final url = Api.mediaUrl(path);
    final placeholder = Container(color: KColors.greenSoft, alignment: Alignment.center, child: Icon(fallback, size: iconSize, color: KColors.green));
    if (url == null) return placeholder;
    return Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder);
  }
}

// ---------------------------------------------------------------- layout

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.action, required this.child, this.padding = const EdgeInsets.all(14)});
  final String? title;
  final Widget? action;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null || action != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                if (title != null) Expanded(child: Text(title!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                ?action,
              ]),
            ),
          child,
        ]),
      ),
    );
  }
}

/// Label/value rows like a <dl>.
class DetailRows extends StatelessWidget {
  const DetailRows(this.rows, {super.key});
  final List<(String, Widget)> rows;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (final (label, value) in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: Text(label, style: const TextStyle(color: KColors.muted))),
            Expanded(child: value),
          ]),
        ),
    ]);
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.icon, required this.label, required this.value, this.hint, this.color = KColors.green, this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final String? hint;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: KColors.muted))),
            ]),
            const Spacer(),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            if (hint != null) Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: KColors.muted)),
          ]),
        ),
      ),
    );
  }
}

/// Simple horizontal bar list (replaces BarChart / HBarList from the web app).
class BarList extends StatelessWidget {
  const BarList({super.key, required this.items, required this.format, required this.emptyText});
  final List<(String, double)> items;
  final String Function(double) format;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty || items.every((e) => e.$2 == 0)) return Text(emptyText, style: const TextStyle(color: KColors.muted));
    final max = items.map((e) => e.$2).reduce((a, b) => a > b ? a : b);
    return Column(children: [
      for (final (label, value) in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
              Text(format(value), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: max == 0 ? 0 : value / max, minHeight: 8, backgroundColor: KColors.greySoft, color: KColors.green),
            ),
          ]),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- data loading

/// Loads one API response and rebuilds; `reload` fetches again.
class FetchBuilder extends StatefulWidget {
  const FetchBuilder({super.key, required this.fetch, required this.builder, this.inline = false});
  final Future<ApiResponse> Function() fetch;
  final Widget Function(BuildContext context, ApiResponse res, Future<void> Function() reload) builder;
  final bool inline;

  @override
  State<FetchBuilder> createState() => _FetchBuilderState();
}

class _FetchBuilderState extends State<FetchBuilder> {
  ApiResponse? _res;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.fetch();
      if (mounted) {
        setState(() {
          _res = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _res == null) return Loader(inline: widget.inline);
    if (_error != null && _res == null) return ErrorView(error: _error!, onRetry: _load);
    return widget.builder(context, _res!, _load);
  }
}

/// Infinite-scroll list for paginated endpoints (`?page=` + `meta.totalPages`).
class PagedList extends StatefulWidget {
  const PagedList({
    super.key,
    required this.fetch,
    required this.itemBuilder,
    required this.empty,
    this.header,
    this.padding = const EdgeInsets.fromLTRB(12, 12, 12, 24),
    this.onMeta,
  });

  final Future<ApiResponse> Function(int page) fetch;
  final Widget Function(BuildContext context, Map<String, dynamic> item, VoidCallback reload) itemBuilder;
  final Widget empty;
  final Widget? header;
  final EdgeInsets padding;
  final void Function(Map<String, dynamic> meta)? onMeta;

  @override
  State<PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<PagedList> {
  final _items = <Map<String, dynamic>>[];
  int _page = 0;
  int _totalPages = 1;
  bool _loading = false;
  Object? _error;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _more();
    });
    _reload();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    _page = 0;
    _totalPages = 1;
    _items.clear();
    _error = null;
    await _more(force: true);
  }

  Future<void> _more({bool force = false}) async {
    if (_loading || (!force && _page >= _totalPages)) return;
    setState(() => _loading = true);
    try {
      final res = await widget.fetch(_page + 1);
      if (!mounted) return;
      final meta = res.meta;
      widget.onMeta?.call(meta);
      setState(() {
        _page += 1;
        _totalPages = meta['totalPages'] == null ? _page : toInt(meta['totalPages']);
        _items.addAll(res.list);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    final header = widget.header;
    if (_items.isEmpty) {
      final state = _loading ? const Loader() : (_error != null ? ErrorView(error: _error!, onRetry: _reload) : widget.empty);
      body = ListView(padding: widget.padding, physics: const AlwaysScrollableScrollPhysics(), children: [?header, state]);
    } else {
      final extra = header != null ? 1 : 0;
      body = ListView.builder(
        controller: _scroll,
        padding: widget.padding,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length + extra + 1,
        itemBuilder: (context, index) {
          if (header != null && index == 0) return header;
          final i = index - extra;
          if (i == _items.length) return _loading ? const Loader(inline: true) : const SizedBox(height: 8);
          return widget.itemBuilder(context, _items[i], _reload);
        },
      );
    }
    return RefreshIndicator(onRefresh: _reload, child: body);
  }
}
