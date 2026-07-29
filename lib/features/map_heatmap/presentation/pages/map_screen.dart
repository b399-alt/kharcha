import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/storage/hive_setup.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/models/transaction.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/widgets/transaction_row.dart';

const _routeFilters = ['Today', 'This Week', 'This Month'];

class _UnspentStop {
  final String placeName;
  final String area;
  final String time;

  const _UnspentStop({
    required this.placeName,
    required this.area,
    required this.time,
  });
}

const _mockUnspentStops = [
  _UnspentStop(
    placeName: 'Nagarkot Viewpoint Cafe',
    area: 'Bhaktapur',
    time: '4:10 PM',
  ),
];

Color _heatColor(HeatIntensity intensity) {
  switch (intensity) {
    case HeatIntensity.high:
    case HeatIntensity.mediumHigh:
      return KharchaColors.danger;
    case HeatIntensity.medium:
      return KharchaColors.warning;
    case HeatIntensity.lowMedium:
    case HeatIntensity.low:
      return KharchaColors.primary;
  }
}

double _heatRadius(HeatIntensity intensity) {
  switch (intensity) {
    case HeatIntensity.high:
      return 48;
    case HeatIntensity.mediumHigh:
      return 38;
    case HeatIntensity.medium:
      return 30;
    case HeatIntensity.lowMedium:
      return 24;
    case HeatIntensity.low:
      return 18;
  }
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  bool _showHeatmap = true;
  String _routeFilter = 'Today';
  final List<HistoryEntry> _mockEntries = List.of(mockHistoryEntries);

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
            Expanded(flex: 55, child: _buildMapArea()),
            Expanded(flex: 45, child: _buildRoutePanel()),
          ],
        ),
      ),
    );
  }

  Widget _buildMapArea() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          color: KharchaColors.surface,
          child: Stack(
            children: [
              Positioned.fill(child: _buildSpotsOverlay()),
              Positioned(
                top: 12,
                left: 12,
                child: _buildViewToggle(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpotsOverlay() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: mockHeatmapSpots.map((spot) {
            final left = spot.x * constraints.maxWidth;
            final top = spot.y * constraints.maxHeight;
            return _showHeatmap
                ? Positioned(
                    left: left - _heatRadius(spot.intensity),
                    top: top - _heatRadius(spot.intensity),
                    child: _HeatBlob(spot: spot),
                  )
                : Positioned(
                    left: left - 30,
                    top: top - 14,
                    child: _MarkerBubble(spot: spot),
                  );
          }).toList(),
        );
      },
    );
  }

  Widget _buildViewToggle() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: KharchaColors.background.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _toggleChip('Heatmap', _showHeatmap, () => setState(() => _showHeatmap = true)),
          _toggleChip('Markers', !_showHeatmap, () => setState(() => _showHeatmap = false)),
        ],
      ),
    );
  }

  Widget _toggleChip(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? KharchaColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: KharchaTypography.caption.copyWith(
            color: selected ? Colors.white : KharchaColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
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
                final persisted = box.values
                    .map((t) => HistoryEntry(transaction: t, isPersisted: true))
                    .toList();
                final combined = [...persisted, ..._mockEntries];
                final filtered = _filterByRoute(combined)
                  ..sort((a, b) => b.date.compareTo(a.date));

                final showUnspent = _routeFilter == 'Today';

                if (filtered.isEmpty && !showUnspent) {
                  return const Center(
                    child: Text(
                      'No stops in this range yet.',
                      style: KharchaTypography.caption,
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    ...filtered.map(
                      (entry) => TransactionRow(transaction: entry.transaction),
                    ),
                    if (showUnspent)
                      ..._mockUnspentStops.map((stop) => _UnspentRow(stop: stop)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _HeatBlob extends StatelessWidget {
  final HeatmapSpot spot;

  const _HeatBlob({required this.spot});

  @override
  Widget build(BuildContext context) {
    final radius = _heatRadius(spot.intensity);
    final color = _heatColor(spot.intensity);
    return SizedBox(
      width: radius * 2,
      height: radius * 2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.55), color.withValues(alpha: 0.0)],
          ),
        ),
      ),
    );
  }
}

class _MarkerBubble extends StatelessWidget {
  final HeatmapSpot spot;

  const _MarkerBubble({required this.spot});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _heatColor(spot.intensity),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        formatRs(spot.total),
        style: KharchaTypography.tagLabel.copyWith(color: Colors.white),
      ),
    );
  }
}

class _UnspentRow extends StatelessWidget {
  final _UnspentStop stop;

  const _UnspentRow({required this.stop});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: KharchaColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              FeatherIcons.mapPin,
              size: 18,
              color: KharchaColors.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stop.placeName,
                  style: KharchaTypography.body.copyWith(
                    color: KharchaColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${stop.area} · ${stop.time}',
                  style: KharchaTypography.caption.copyWith(
                    color: KharchaColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Text('—', style: KharchaTypography.body.copyWith(color: KharchaColors.textMuted)),
        ],
      ),
    );
  }
}
