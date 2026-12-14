import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/geo_utils.dart';
import '../place_result.dart';

/// The search field at the top of the map (S-2). It is shown in every
/// location state, so a driver without location can still search (FR-5).
///
/// Without a destination it looks like a search field and opens S-3.
/// With a destination it shows the place, with buttons to center the map
/// on it and to clear it.
class DestinationBar extends StatelessWidget {
  const DestinationBar({
    super.key,
    required this.onOpenSearch,
    this.destination,
    this.radiusMeters,
    this.onCenterOnDestination,
    this.onClear,
  });

  final VoidCallback onOpenSearch;
  final PlaceResult? destination;
  final double? radiusMeters;
  final VoidCallback? onCenterOnDestination;
  final VoidCallback? onClear;

  static const Key openSearchKey = ValueKey('open-destination-search');
  static const Key clearKey = ValueKey('clear-destination');

  @override
  Widget build(BuildContext context) {
    final place = destination;
    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: const Color(0x55000000),
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: place == null
            ? _buildEmpty(context)
            : _buildChosen(context, place),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Semantics(
      button: true,
      label: 'חיפוש יעד',
      excludeSemantics: true,
      child: InkWell(
        key: openSearchKey,
        onTap: onOpenSearch,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.search, color: AppColors.oceanTeal),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'לאן נוסעים? חפשו יעד',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.black54, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChosen(BuildContext context, PlaceResult place) {
    final radiusText = radiusMeters == null
        ? ''
        : 'רדיוס ${GeoUtils.formatDistance(radiusMeters!)}';
    return Row(
      children: [
        IconButton(
          tooltip: 'מרכז את המפה על היעד',
          onPressed: onCenterOnDestination,
          icon: const Icon(Icons.flag, color: AppColors.oceanDeep),
        ),
        Expanded(
          child: Semantics(
            button: true,
            label: 'יעד: ${place.title}. $radiusText. הקישו כדי לשנות',
            excludeSemantics: true,
            child: InkWell(
              key: openSearchKey,
              onTap: onOpenSearch,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      place.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.oceanDeep,
                      ),
                    ),
                    Text(
                      [
                        // Radius first, so a long address never hides it.
                        if (radiusText.isNotEmpty) radiusText,
                        if (place.subtitle.isNotEmpty) place.subtitle,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        IconButton(
          key: clearKey,
          tooltip: 'בטל את היעד',
          onPressed: onClear,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }
}
