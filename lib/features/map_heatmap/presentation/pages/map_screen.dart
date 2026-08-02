import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/storage/hive_setup.dart';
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
              child: ValueListenableBuilder<Box<Transaction>>(
                valueListenable:
                    Hive.box<Transaction>(HiveBoxes.transactions).listenable(),
                builder: (context, box, _) {
                  return _buildMapArea(_spotsFrom(box.values.toList()));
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
    final center = spots.isEmpty
        ? _kathmandu
        : LatLng(
            spots.map((s) => s.point.latitude).reduce((a, b) => a + b) / spots.length,
            spots.map((s) => s.point.longitude).reduce((a, b) => a + b) / spots.length,
          );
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
              options: MapOptions(
                initialCenter: center,
                initialZoom: spots.isEmpty ? 12 : 14,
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
                  markers: spots.map((spot) {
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
                  }).toList(),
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
            if (spots.isEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: KharchaColors.background.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'GPS-stamped expenses will show up here as pins once '
                    'Kharcha detects a real visit.',
                    style: KharchaTypography.caption,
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
            child: ValueListenableBuilder<Box<Transaction>>(
              valueListenable: Hive.box<Transaction>(HiveBoxes.transactions).listenable(),
              builder: (context, box, _) {
                final entries = box.values.map((t) => HistoryEntry(transaction: t)).toList();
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
