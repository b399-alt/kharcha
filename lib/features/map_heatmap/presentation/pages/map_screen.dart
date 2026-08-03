import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/models/transaction.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/widgets/transaction_row.dart';

const _routeFilters = ['Today', 'This Week', 'This Month'];
const _kathmandu = LatLng(27.7172, 85.3240);

/// One real visited place, aggregated from every GPS-stamped transaction at
/// that place - a location spends might return to more than once.
class _LocationSpot {
  final String placeName;
  final LatLng point;
  double total;
  int visits;

  _LocationSpot({required this.placeName, required this.point})
      : total = 0,
        visits = 0;
}

List<_LocationSpot> _spotsFrom(List<Transaction> transactions) {
  final byPlace = <String, _LocationSpot>{};
  for (final t in transactions) {
    if (!t.hasGpsStamp) continue;
    final spot = byPlace.putIfAbsent(
      t.placeName,
      () => _LocationSpot(
        placeName: t.placeName,
        point: LatLng(t.latitude!, t.longitude!),
      ),
    );
    spot.total += t.amount;
    spot.visits += 1;
  }
  return byPlace.values.toList();
}

Color _heatColor(double fraction) {
  if (fraction >= 0.7) return KharchaColors.danger;
  if (fraction >= 0.35) return KharchaColors.warning;
  return KharchaColors.primary;
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  String _routeFilter = 'Today';
  final _mapController = MapController();
  LatLng? _liveLocation;
  bool _locatingFailed = false;
  bool _isRecentering = false;

  @override
  void initState() {
    super.initState();
    _loadLiveLocation();
  }

  Future<void> _loadLiveLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw Exception('Location services disabled');

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission not granted');
      }

      final position = await Geolocator.getCurrentPosition()
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;

      final point = LatLng(position.latitude, position.longitude);
      setState(() {
        _liveLocation = point;
        _locatingFailed = false;
      });
      // Only recenter if the map is already attached - if this resolves
      // before the first frame (unlikely given a real GPS fix takes a
      // moment) the initialCenter in MapOptions already covers it.
      try {
        _mapController.move(point, 15);
      } catch (_) {
        // Map not attached yet - initialCenter/build below handles it.
      }
    } catch (_) {
      // No live fix available (permission denied, GPS off, timeout) - the
      // map still works, just centered on spend history / Kathmandu
      // instead of the user's live position.
      if (mounted) setState(() => _locatingFailed = true);
    }
  }

  /// Backs the "locate me" button: if a live fix is already known, just
  /// recenters the map on it directly (instant); otherwise re-attempts a
  /// fresh GPS read - covers the case where location was unavailable when
  /// the screen first opened (services/permission off) but has since
  /// become available.
  Future<void> _recenterOnMyLocation() async {
    final known = _liveLocation;
    if (known != null) {
      _mapController.move(known, 16);
      return;
    }

    setState(() => _isRecentering = true);
    await _loadLiveLocation();
    if (!mounted) return;
    setState(() => _isRecentering = false);

    if (_liveLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't get your current location.")),
      );
    }
  }

  List<HistoryEntry> _filterByRoute(List<HistoryEntry> entries) {
    return entries.where((entry) {
      return switch (_routeFilter) {
        'Today' => isSameDay(entry.date, DateTime.now()),
        'This Week' => isWithinLastDays(entry.date, 7),
        'This Month' => isSameMonth(entry.date, DateTime.now()),
        _ => true,
      };
    }).toList();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _showSpotDetail(_LocationSpot spot) {
    showModalBottomSheet(
      context: context,
      backgroundColor: KharchaColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(spot.placeName, style: KharchaTypography.title),
            const SizedBox(height: 8),
            Text(
              '${spot.visits} ${spot.visits == 1 ? 'visit' : 'visits'} · ${formatRs(spot.total)} total',
              style: KharchaTypography.caption,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Map & Heatmap', style: KharchaTypography.titleLarge),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 55,
              child: ListenableBuilder(
                listenable: TransactionStore.instance,
                builder: (context, _) {
                  return _buildMapArea(_spotsFrom(TransactionStore.instance.transactions));
                },
              ),
            ),
            Expanded(flex: 45, child: _buildRoutePanel()),
          ],
        ),
      ),
    );
  }

  Widget _buildMapArea(List<_LocationSpot> spots) {
    // Prefer the user's real live position (resolves shortly after this
    // screen opens); fall back to the average of their spend locations,
    // then Kathmandu if there's neither yet.
    final center = _liveLocation ??
        (spots.isEmpty
            ? _kathmandu
            : LatLng(
                spots.map((s) => s.point.latitude).reduce((a, b) => a + b) / spots.length,
                spots.map((s) => s.point.longitude).reduce((a, b) => a + b) / spots.length,
              ));
    final maxTotal = spots.isEmpty
        ? 1.0
        : spots.map((s) => s.total).reduce((a, b) => a > b ? a : b);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: _liveLocation != null || spots.isNotEmpty ? 14 : 12,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.shubham.np.kharcha2',
                ),
                CircleLayer(
                  circles: spots.map((spot) {
                    final fraction = spot.total / maxTotal;
                    return CircleMarker(
                      point: spot.point,
                      radius: 20 + fraction * 24,
                      useRadiusInMeter: false,
                      color: _heatColor(fraction).withValues(alpha: 0.35),
                      borderColor: _heatColor(fraction),
                      borderStrokeWidth: 2,
                    );
                  }).toList(),
                ),
                MarkerLayer(
                  markers: [
                    ...spots.map((spot) {
                      final fraction = spot.total / maxTotal;
                      return Marker(
                        point: spot.point,
                        width: 32,
                        height: 32,
                        child: GestureDetector(
                          onTap: () => _showSpotDetail(spot),
                          child: Icon(
                            FeatherIcons.mapPin,
                            color: _heatColor(fraction),
                            size: 28,
                          ),
                        ),
                      );
                    }),
                    if (_liveLocation != null)
                      Marker(
                        point: _liveLocation!,
                        width: 22,
                        height: 22,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: KharchaColors.primary,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution(
                      'OpenStreetMap contributors',
                      onTap: () {},
                    ),
                  ],
                ),
              ],
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: GestureDetector(
                onTap: _isRecentering ? null : _recenterOnMyLocation,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: KharchaColors.surface,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: _isRecentering
                      ? const Padding(
                          padding: EdgeInsets.all(11),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: KharchaColors.primary,
                          ),
                        )
                      : const Icon(
                          FeatherIcons.crosshair,
                          size: 18,
                          color: KharchaColors.primary,
                        ),
                ),
              ),
            ),
            if (_locatingFailed)
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: KharchaColors.background.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        FeatherIcons.mapPin,
                        size: 12,
                        color: KharchaColors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Live location unavailable',
                        style: KharchaTypography.tagLabel.copyWith(
                          color: KharchaColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoutePanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: const BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Today's Route", style: KharchaTypography.title),
          const SizedBox(height: 12),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _routeFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final filter = _routeFilters[index];
                final selected = filter == _routeFilter;
                return InkWell(
                  onTap: () => setState(() => _routeFilter = filter),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: selected ? KharchaColors.primary : KharchaColors.background,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      filter,
                      style: KharchaTypography.caption.copyWith(
                        color: selected ? Colors.white : KharchaColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListenableBuilder(
              listenable: TransactionStore.instance,
              builder: (context, _) {
                final entries = TransactionStore.instance.transactions
                    .map((t) => HistoryEntry(transaction: t))
                    .toList();
                final filtered = _filterByRoute(entries)
                  ..sort((a, b) => b.date.compareTo(a.date));

                if (filtered.isEmpty) {
                  return const Center(
                    child: Text(
                      'No stops in this range yet.',
                      style: KharchaTypography.caption,
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: filtered
                      .map((entry) => TransactionRow(transaction: entry.transaction))
                      .toList(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
