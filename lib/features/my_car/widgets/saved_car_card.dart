import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/geo_utils.dart';
import '../../map/map_settings.dart';
import '../my_car_service.dart';
import '../parked_car.dart';

/// The saved car: a small map, when it was saved, the note, the photo and
/// the actions (FR-22).
class SavedCarCard extends StatefulWidget {
  const SavedCarCard({
    super.key,
    required this.car,
    required this.service,
    required this.offline,
    required this.busy,
    required this.onNavigate,
    required this.onUpdate,
    required this.onDelete,
    this.userPosition,
    this.showMapTiles = true,
  });

  final ParkedCar car;
  final MyCarService service;

  /// True when this is the phone's copy, shown without internet.
  final bool offline;
  final bool busy;
  final LatLng? userPosition;
  final bool showMapTiles;
  final VoidCallback onNavigate;
  final VoidCallback onUpdate;
  final VoidCallback onDelete;

  @override
  State<SavedCarCard> createState() => _SavedCarCardState();
}

class _SavedCarCardState extends State<SavedCarCard> {
  /// Loaded once, not on every rebuild.
  late final Future<Uint8List?> _photo = widget.service.loadPhoto(widget.car);

  @override
  Widget build(BuildContext context) {
    final car = widget.car;
    final from = widget.userPosition;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.offline) ...[
          const _OfflineNote(),
          const SizedBox(height: 12),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(height: 200, child: _buildMap(car.position)),
        ),
        const SizedBox(height: 16),
        Text(
          ParkedCar.savedText(car.savedAt, now: DateTime.now()),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        if (from != null)
          Text(
            'במרחק ${GeoUtils.formatDistance(
              GeoUtils.distanceInMeters(from, car.position),
            )} ממך, בקו ישר',
          ),
        if (car.note != null) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.edit_note, color: AppColors.oceanTeal),
              const SizedBox(width: 8),
              Expanded(
                child: Text(car.note!, style: const TextStyle(fontSize: 16)),
              ),
            ],
          ),
        ],
        if (car.photoPath != null) ...[
          const SizedBox(height: 12),
          _buildPhoto(),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          key: const Key('navigate-to-car'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            backgroundColor: AppColors.oceanTeal,
          ),
          onPressed: widget.busy ? null : widget.onNavigate,
          icon: const Icon(Icons.navigation_outlined),
          label: const Text('נווט אל הרכב שלי'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('update-car'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            foregroundColor: AppColors.oceanDeep,
          ),
          onPressed: widget.busy ? null : widget.onUpdate,
          icon: const Icon(Icons.edit_location_alt_outlined),
          label: const Text('עדכן מיקום'),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          key: const Key('delete-car'),
          style: TextButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: widget.busy ? null : widget.onDelete,
          icon: const Icon(Icons.delete_outline),
          label: Text(widget.busy ? 'מוחק…' : 'מחק'),
        ),
      ],
    );
  }

  Widget _buildMap(LatLng position) {
    return Semantics(
      label: 'מפה עם מיקום הרכב',
      child: FlutterMap(
        options: MapOptions(
          initialCenter: position,
          initialZoom: 17,
          // A picture of the place. It does not steal the page's scrolling.
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.none,
          ),
        ),
        children: [
          if (widget.showMapTiles)
            TileLayer(
              urlTemplate: MapSettings.tileUrlTemplate,
              userAgentPackageName: MapSettings.tileUserAgentPackage,
              maxNativeZoom: 19,
            ),
          MarkerLayer(
            markers: [
              Marker(
                point: position,
                width: 44,
                height: 44,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.oceanDeep,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                  child: const Icon(Icons.directions_car, color: Colors.white),
                ),
              ),
            ],
          ),
          // OpenStreetMap's license requires visible credit.
          SimpleAttributionLayer(
            alignment: Alignment.bottomRight,
            builder: (context) => const Text(
              '© OpenStreetMap contributors',
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoto() {
    return FutureBuilder<Uint8List?>(
      future: _photo,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 180,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final photo = snapshot.data;
        if (photo == null) return const Text('התמונה לא זמינה כרגע.');
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(
            photo,
            key: const Key('car-photo'),
            height: 220,
            fit: BoxFit.cover,
            semanticLabel: 'תמונת מקום החניה',
          ),
        );
      },
    );
  }
}

class _OfflineNote extends StatelessWidget {
  const _OfflineNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.oceanMint.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        children: [
          Icon(Icons.cloud_off, color: AppColors.oceanMid),
          SizedBox(width: 10),
          Expanded(
            child: Text('אין חיבור. מוצג המיקום האחרון ששמור בטלפון.'),
          ),
        ],
      ),
    );
  }
}
