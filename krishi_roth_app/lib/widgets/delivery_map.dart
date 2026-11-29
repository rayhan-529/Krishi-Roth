import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_theme.dart';
import '../core/api_client.dart';
import '../core/formatting.dart';
import '../core/language.dart';
import 'form_fields.dart';
import 'ui.dart';

/// Delivery map for one trade (mirrors components/DeliveryMap.jsx).
///
/// * Farmer sets the pickup point, buyer sets the drop point (GPS or tap on the map).
/// * Whoever brings the vehicle (`tracker_id`) shares the live location while the
///   trade is "delivery_pending"; the other person sees it with distance and ETA.
/// * OpenStreetMap tiles, no API key. The app polls for updates (no live stream).
class DeliveryMap extends StatefulWidget {
  const DeliveryMap({super.key, required this.trade, required this.me});
  final Map<String, dynamic> trade;
  final int? me;

  @override
  State<DeliveryMap> createState() => _DeliveryMapState();
}

const _bangladesh = LatLng(23.7, 90.4);
const _defaultKmh = 25.0;
const _staleAfter = Duration(minutes: 3);

class _DeliveryMapState extends State<DeliveryMap> {
  late Map<String, dynamic> _m = widget.trade;
  final _mapController = MapController();
  final _vehicle = TextEditingController();
  LatLng? _picked; // a point tapped on the map, not saved yet
  StreamSubscription<Position>? _sharing;
  Timer? _poll;
  bool _busy = false;

  int get _id => toInt(_m['id'] ?? _m['trade_id']);
  bool get _isFarmer => widget.me != null && widget.me == toInt(_m['farmer_id']);
  bool get _amTracker => widget.me != null && widget.me == toInt(_m['tracker_id']);
  bool get _delivering => _m['status'] == 'delivery_pending';
  bool get _closed => ['completed', 'cancelled'].contains(_m['status']);

  LatLng? _point(String prefix) {
    final lat = toNum(_m['${prefix}_lat']);
    final lng = toNum(_m['${prefix}_lng']);
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  @override
  void initState() {
    super.initState();
    _vehicle.text = (_m['vehicle_info'] ?? '').toString();
    // While a delivery is on the way, refresh the vehicle position for the viewer.
    if (_delivering) _poll = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void didUpdateWidget(DeliveryMap old) {
    super.didUpdateWidget(old);
    if (old.trade != widget.trade) _m = {..._m, ...widget.trade};
  }

  @override
  void dispose() {
    _sharing?.cancel();
    _poll?.cancel();
    _vehicle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_sharing != null) return; // our own updates already keep it fresh
    try {
      final res = await Api.get('/trades/$_id');
      if (mounted) setState(() => _m = {..._m, ...res.map});
    } catch (_) {
      // Offline for a moment: keep showing the last position.
    }
  }

  void _apply(ApiResponse? res) {
    if (res == null || !mounted) return;
    final data = res.map;
    if (data.isNotEmpty && data['skipped'] != true) setState(() => _m = {..._m, ...data});
  }

  /// Asks for location permission; null when not allowed or GPS is off.
  Future<Position?> _currentPosition() async {
    final lang = context.read<LangController>();
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (mounted) showToast(context, lang.tr('ফোনের লোকেশন (GPS) চালু করুন।', 'Turn on location (GPS) on your phone.'), error: true);
      await Geolocator.openLocationSettings();
      return null;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      if (mounted) {
        showToast(context, lang.tr('লোকেশনের অনুমতি দিন (সেটিংস থেকে)।', 'Allow location access (in Settings).'), error: true);
      }
      if (permission == LocationPermission.deniedForever) await Geolocator.openAppSettings();
      return null;
    }
    try {
      return await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
    } catch (_) {
      return Geolocator.getLastKnownPosition();
    }
  }

  Future<void> _savePlace(LatLng p) async {
    setState(() => _busy = true);
    final res = await runAction(context, () => Api.patch('/trades/$_id/place', {'lat': p.latitude, 'lng': p.longitude}));
    _apply(res);
    if (mounted) {
      setState(() {
        _busy = false;
        if (res != null) _picked = null;
      });
    }
  }

  Future<void> _useMyLocation() async {
    setState(() => _busy = true);
    final pos = await _currentPosition();
    if (!mounted) return;
    setState(() => _busy = false);
    if (pos == null) return;
    final p = LatLng(pos.latitude, pos.longitude);
    _mapController.move(p, 15);
    await _savePlace(p);
  }

  Future<void> _sendPosition(Position pos) async {
    try {
      final res = await Api.post('/trades/$_id/tracking', {
        'lat': pos.latitude,
        'lng': pos.longitude,
        'accuracy': pos.accuracy,
        if (pos.speed >= 0) 'speed': pos.speed.clamp(0, 100),
        if (pos.heading >= 0) 'heading': pos.heading.clamp(0, 360),
        if (_vehicle.text.trim().isNotEmpty) 'vehicle_info': _vehicle.text.trim(),
      });
      _apply(res);
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message, error: true);
      if (e.status == 400 || e.status == 403) _stopSharing(callServer: false);
    }
  }

  Future<void> _startSharing() async {
    setState(() => _busy = true);
    final first = await _currentPosition();
    if (!mounted) return;
    setState(() => _busy = false);
    if (first == null) return;
    await _sendPosition(first);
    _sharing = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 25),
    ).listen(_sendPosition, onError: (_) {});
    if (mounted) {
      setState(() {});
      showToast(context, context.trr('লাইভ লোকেশন শেয়ার চালু। পৌঁছানো পর্যন্ত এই পাতা খোলা রাখুন।', 'Live location is on. Keep this page open until you arrive.'));
    }
  }

  Future<void> _stopSharing({bool callServer = true}) async {
    await _sharing?.cancel();
    _sharing = null;
    if (mounted) setState(() {});
    if (callServer && mounted) _apply(await runAction(context, () => Api.delete('/trades/$_id/tracking')));
  }

  void _openDirections(LatLng to) {
    launchUrl(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${to.latitude},${to.longitude}'), mode: LaunchMode.externalApplication);
  }

  Marker _marker(LatLng p, IconData icon, Color color, String tip) => Marker(
        point: p,
        width: 44,
        height: 44,
        alignment: Alignment.topCenter,
        child: Tooltip(message: tip, child: Icon(icon, color: color, size: 40, shadows: const [Shadow(blurRadius: 4, color: Colors.black38)])),
      );

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final pickup = _point('pickup');
    final drop = _point('drop');
    final live = toBool(_m['tracking_active']) ? _point('live') : null;
    final myPoint = _isFarmer ? pickup : drop;
    final buyerComes = _m['delivery_method'] == 'buyer_pickup';
    final destination = buyerComes ? pickup : drop;
    final updated = DateTime.tryParse('${_m['live_updated_at'] ?? ''}'.replaceFirst(' ', 'T'));
    final stale = updated != null && DateTime.now().difference(updated) > _staleAfter;

    // Distance and ETA from the vehicle to where it is going.
    String? eta;
    if (live != null && destination != null) {
      final km = const Distance().as(LengthUnit.Meter, live, destination) / 1000;
      final speed = toNum(_m['live_speed']) ?? 0;
      final kmh = speed > 1.5 ? (speed * 3.6).clamp(10, 120).toDouble() : _defaultKmh;
      eta = km < 0.2
          ? context.tr('গাড়ি পৌঁছে গেছে', 'The vehicle has arrived')
          : context.tr('${fmtNum(km, lang, maxFraction: 1)} কিমি দূরে · আনুমানিক ${fmtNum((km / kmh * 60).round().clamp(1, 9999), lang, maxFraction: 0)} মিনিটে পৌঁছাবে',
              '${fmtNum(km, lang, maxFraction: 1)} km away · about ${fmtNum((km / kmh * 60).round().clamp(1, 9999), lang, maxFraction: 0)} min');
    }

    final points = [?pickup, ?drop, ?live, ?_picked];
    final center = live ?? myPoint ?? (points.isEmpty ? _bangladesh : points.first);

    return SectionCard(
      title: context.tr('ডেলিভারি ম্যাপ', 'Delivery map'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 260,
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: points.isEmpty ? 7 : 13,
                initialCameraFit: points.length >= 2 ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(40), maxZoom: 16) : null,
                onTap: _closed ? null : (_, p) => setState(() => _picked = p),
              ),
              children: [
                TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.krishiroth.krishi_roth'),
                if (live != null && destination != null)
                  PolylineLayer(polylines: [Polyline(points: [live, destination], color: KColors.blue.withValues(alpha: 0.6), strokeWidth: 3, pattern: const StrokePattern.dotted())]),
                MarkerLayer(markers: [
                  if (pickup != null) _marker(pickup, Icons.agriculture_rounded, KColors.green, context.tr('ফসল নেওয়ার জায়গা', 'Pickup point')),
                  if (drop != null) _marker(drop, Icons.location_on_rounded, KColors.blue, context.tr('ডেলিভারির জায়গা', 'Drop point')),
                  if (live != null) _marker(live, Icons.local_shipping_rounded, stale ? KColors.muted : KColors.red, context.tr('গাড়ি', 'Vehicle')),
                  if (_picked != null) _marker(_picked!, Icons.push_pin_rounded, KColors.amber, context.tr('নতুন জায়গা', 'New point')),
                ]),
                const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 4, children: [
          _Legend(Icons.agriculture_rounded, KColors.green, context.tr('ফসল নেওয়ার জায়গা', 'Pickup')),
          _Legend(Icons.location_on_rounded, KColors.blue, context.tr('ডেলিভারির জায়গা', 'Drop')),
          _Legend(Icons.local_shipping_rounded, KColors.red, context.tr('গাড়ি', 'Vehicle')),
        ]),
        if (eta != null) ...[
          const SizedBox(height: 10),
          InfoBox(
            '$eta${stale ? context.tr(' (শেষ আপডেট ${timeAgo(_m['live_updated_at'], lang)})', ' (last update ${timeAgo(_m['live_updated_at'], lang)})') : ''}'
            '${(_m['vehicle_info'] ?? '').toString().isNotEmpty ? '\n${context.tr('গাড়ি', 'Vehicle')}: ${_m['vehicle_info']}' : ''}',
            tone: stale ? Tone.amber : Tone.green,
            icon: Icons.local_shipping_outlined,
          ),
        ] else if (_delivering && !_amTracker && live == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(context.tr('গাড়ি রওনা হলে এখানে তার লাইভ অবস্থান দেখা যাবে।', 'The vehicle will show here live once it is on the way.'),
                style: const TextStyle(color: KColors.muted, fontSize: 13)),
          ),

        // Set my own point (farmer: pickup, buyer: drop).
        if (!_closed) ...[
          const SizedBox(height: 8),
          Text(
            _picked != null
                ? context.tr('ম্যাপে বেছে নেওয়া জায়গাটি সংরক্ষণ করুন:', 'Save the point you picked on the map:')
                : (_isFarmer
                    ? context.tr('ফসল কোথা থেকে নেওয়া হবে তা দিন (ম্যাপে চাপ দিয়ে বা বর্তমান অবস্থান):', 'Set where the crop is picked up (tap the map or use your location):')
                    : context.tr('ফসল কোথায় পৌঁছাবে তা দিন (ম্যাপে চাপ দিয়ে বা বর্তমান অবস্থান):', 'Set where the crop should arrive (tap the map or use your location):')),
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _useMyLocation,
                icon: const Icon(Icons.my_location, size: 18),
                label: Text(context.tr('আমার অবস্থান', 'My location')),
              ),
            ),
            if (_picked != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _savePlace(_picked!),
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(context.tr('এই জায়গা দিন', 'Use this point')),
                ),
              ),
            ],
          ]),
        ],

        // Live sharing for the person bringing the vehicle.
        if (_delivering && _amTracker) ...[
          const Divider(height: 24),
          if (_sharing == null)
            KTextField(controller: _vehicle, label: context.tr('গাড়ির তথ্য (ঐচ্ছিক)', 'Vehicle details (optional)'), hint: context.tr('যেমন: পিকআপ, ঢাকা মেট্রো ন-১২৩৪', 'e.g. pickup, Dhaka Metro N-1234'), maxLength: 200),
          _sharing == null
              ? FilledButton.icon(
                  onPressed: _busy ? null : _startSharing,
                  icon: const Icon(Icons.share_location_rounded),
                  label: Text(context.tr('রওনা দিলাম, লাইভ লোকেশন শেয়ার করুন', "I'm on my way, share live location")),
                )
              : FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: KColors.red),
                  onPressed: () => _stopSharing(),
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: Text(context.tr('লাইভ লোকেশন বন্ধ করুন', 'Stop sharing location')),
                ),
          if (_sharing != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(context.tr('পৌঁছানো পর্যন্ত এই পাতা খোলা রাখুন। পাতা বন্ধ করলে শেয়ার থেমে যাবে।', 'Keep this page open until you arrive. Leaving it stops sharing.'),
                  style: const TextStyle(fontSize: 12, color: KColors.muted)),
            ),
          if (destination != null)
            TextButton.icon(
              onPressed: () => _openDirections(destination),
              icon: const Icon(Icons.directions_outlined),
              label: Text(context.tr('Google Maps-এ রাস্তা দেখুন', 'Directions in Google Maps')),
            ),
        ],
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.icon, this.color, this.text);
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, color: KColors.muted)),
      ]);
}
