import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/lookup_data.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';

/// Icon for the backend's weather "icon" key (services/weatherService.js).
IconData weatherIcon(dynamic key) => switch (key?.toString()) {
      'sun' => Icons.wb_sunny_rounded,
      'partly' => Icons.wb_cloudy_outlined,
      'cloud' => Icons.cloud_rounded,
      'fog' => Icons.foggy,
      'drizzle' => Icons.grain_rounded,
      'rain' => Icons.water_drop_rounded,
      'heavy-rain' => Icons.thunderstorm_outlined,
      'storm' => Icons.thunderstorm_rounded,
      'snow' => Icons.ac_unit_rounded,
      _ => Icons.cloud_outlined,
    };

Color weatherColor(dynamic key) => switch (key?.toString()) {
      'sun' => const Color(0xFFF59E0B),
      'storm' || 'heavy-rain' => KColors.red,
      'rain' || 'drizzle' => KColors.blue,
      _ => KColors.muted,
    };

String _deg(dynamic v, String lang) => '${fmtNum(toNum(v)?.round(), lang, maxFraction: 0)}°';

/// 7-day forecast for any district, with farming advice (mirrors pages/public/Weather.jsx).
class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key});

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  String _districtId = ''; // '' = the user's own district (or Dhaka)

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final lk = context.watch<Lookups>();
    return Scaffold(
      appBar: kAppBar(context, context.tr('আবহাওয়া', 'Weather')),
      body: FetchBuilder(
        key: ValueKey(_districtId),
        fetch: () => Api.get('/weather', {'district_id': _districtId}),
        builder: (context, res, reload) {
          final w = res.map;
          final district = asMap(w['district']);
          final current = asMap(w['current']);
          final days = asMapList(w['daily']);
          final advice = asMapList(w['advice']);
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.all(12), children: [
              PickerField(
                label: context.tr('জেলা', 'District'),
                value: _districtId.isEmpty ? '${district['id'] ?? ''}' : _districtId,
                options: [for (final d in lk.districtsOf(null, lang)) MapEntry('${d['id']}', Lookups.name(d, lang))],
                onChanged: (v) => setState(() => _districtId = v),
              ),
              _CurrentCard(district: district, current: current, today: days.isEmpty ? null : days.first),
              if (advice.isNotEmpty)
                SectionCard(
                  title: context.tr('চাষের পরামর্শ', 'Farming advice'),
                  child: Column(children: [
                    for (final a in advice)
                      InfoBox(
                        lang == 'en' ? '${a['en']}' : '${a['bn']}',
                        tone: a['tone'] == 'warn' ? Tone.amber : (a['tone'] == 'good' ? Tone.green : Tone.grey),
                        icon: a['tone'] == 'warn' ? Icons.warning_amber_rounded : Icons.eco_outlined,
                      ),
                  ]),
                ),
              SectionCard(
                title: context.tr('৭ দিনের পূর্বাভাস', '7-day forecast'),
                child: Column(children: [for (final d in days) _DayRow(day: d)]),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text('${context.tr('তথ্যসূত্র', 'Source')}: ${w['source'] ?? 'Open-Meteo'}',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: KColors.muted)),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _CurrentCard extends StatelessWidget {
  const _CurrentCard({required this.district, required this.current, this.today});
  final Map<String, dynamic> district;
  final Map<String, dynamic> current;
  final Map<String, dynamic>? today;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    return Card(
      color: KColors.greenDeep,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Icon(weatherIcon(current['icon']), size: 56, color: Colors.white),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(Lookups.name(district, lang), style: const TextStyle(color: Colors.white70)),
              Text(_deg(current['temperature'], lang), style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
              Text(lang == 'en' ? '${current['en']}' : '${current['bn']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                '${context.tr('আর্দ্রতা', 'Humidity')} ${fmtNum(current['humidity'], lang, maxFraction: 0)}% · '
                '${context.tr('বাতাস', 'Wind')} ${fmtNum(current['wind'], lang, maxFraction: 0)} ${context.tr('কিমি/ঘ', 'km/h')}'
                '${today != null ? ' · ${_deg(today!['min'], lang)} / ${_deg(today!['max'], lang)}' : ''}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.day});
  final Map<String, dynamic> day;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final rainChance = toInt(day['rain_chance']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        SizedBox(width: 92, child: Text(date(day['date'], lang), style: const TextStyle(fontSize: 13))),
        Icon(weatherIcon(day['icon']), color: weatherColor(day['icon'])),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${lang == 'en' ? day['en'] : day['bn']}${rainChance > 0 ? ' · ${fmtNum(rainChance, lang)}%' : ''}',
            style: const TextStyle(fontSize: 13),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text('${_deg(day['min'], lang)} / ${_deg(day['max'], lang)}', style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// Small "today's weather" card for the farmer dashboard; opens the full forecast.
class WeatherMiniCard extends StatelessWidget {
  const WeatherMiniCard({super.key});

  @override
  Widget build(BuildContext context) {
    return FetchBuilder(
      inline: true,
      fetch: () => Api.get('/weather'),
      builder: (context, res, _) {
        final w = res.map;
        final current = asMap(w['current']);
        final advice = asMapList(w['advice']);
        final lang = context.lang;
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeatherScreen())),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Icon(weatherIcon(current['icon']), size: 40, color: weatherColor(current['icon'])),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${context.tr('আজকের আবহাওয়া', "Today's weather")} · ${Lookups.name(asMap(w['district']), lang)}',
                        style: const TextStyle(fontSize: 12, color: KColors.muted)),
                    Text('${_deg(current['temperature'], lang)} · ${lang == 'en' ? current['en'] : current['bn']}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    if (advice.isNotEmpty)
                      Text(lang == 'en' ? '${advice.first['en']}' : '${advice.first['bn']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  ]),
                ),
                const Icon(Icons.chevron_right, color: KColors.muted),
              ]),
            ),
          ),
        );
      },
    );
  }
}
