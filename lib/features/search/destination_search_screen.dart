import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/geo_utils.dart';
import '../map/widgets/map_message_card.dart';
import 'geocoding_service.dart';
import 'place_result.dart';
import 'search_settings.dart';

/// What S-3 gives back to S-2: the chosen place and the radius around it.
class DestinationSelection {
  const DestinationSelection({required this.place, required this.radiusMeters});

  final PlaceResult place;
  final double radiusMeters;
}

/// Where the search is.
enum _SearchPhase { idle, searching, results, notFound, unavailable }

/// S-3 · Destination search (feature 2, FR-6, US-3).
///
/// The driver types an address or a place name, presses "חפש", chooses a
/// result and a radius, and goes back to the map (S-2) with that choice.
/// A request is sent only when "חפש" is pressed (no search-as-you-type).
class DestinationSearchScreen extends StatefulWidget {
  const DestinationSearchScreen({
    super.key,
    required this.geocodingService,
    this.userPosition,
    this.initialQuery = '',
    this.initialRadiusMeters = SearchSettings.defaultRadiusMeters,
  });

  final GeocodingService geocodingService;

  /// Used only to show "X ק״מ ממך" next to each result; may be null.
  final LatLng? userPosition;

  final String initialQuery;
  final double initialRadiusMeters;

  /// Keys used by the widget tests.
  static const Key queryFieldKey = ValueKey('destination-query');
  static const Key searchButtonKey = ValueKey('destination-search-button');

  @override
  State<DestinationSearchScreen> createState() =>
      _DestinationSearchScreenState();
}

class _DestinationSearchScreenState extends State<DestinationSearchScreen> {
  late final TextEditingController _queryController = TextEditingController(
    text: widget.initialQuery,
  );
  final FocusNode _queryFocus = FocusNode();

  _SearchPhase _phase = _SearchPhase.idle;
  List<PlaceResult> _results = const [];
  String? _inputError;
  String _searchedText = '';
  late double _radiusMeters = widget.initialRadiusMeters;
  int _requestId = 0;

  @override
  void dispose() {
    _queryController.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_phase == _SearchPhase.searching) return; // one search at a time
    final text = GeocodingService.normalize(_queryController.text);

    // Empty or too short: explain, and send nothing.
    if (text.isEmpty) {
      setState(() => _inputError = 'הקלידו כתובת או שם מקום');
      return;
    }
    if (!GeocodingService.canSearch(text)) {
      setState(
        () =>
            _inputError = 'הקלידו לפחות ${SearchSettings.minQueryLength} תווים',
      );
      return;
    }

    FocusScope.of(context).unfocus(); // hide the keyboard to show results
    final requestId = ++_requestId;
    setState(() {
      _inputError = null;
      _phase = _SearchPhase.searching;
      _searchedText = text;
    });

    final stopwatch = Stopwatch()..start();
    try {
      final results = await widget.geocodingService.search(text);
      // Debug builds only: how long the search took (for the PRD metric).
      if (kDebugMode) {
        debugPrint(
          'ParkEasy S-3 search: ${stopwatch.elapsedMilliseconds} ms, '
          '${results.length} results',
        );
      }
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _results = results;
        _phase = results.isEmpty ? _SearchPhase.notFound : _SearchPhase.results;
      });
    } on SearchUnavailableException {
      if (!mounted || requestId != _requestId) return;
      setState(() => _phase = _SearchPhase.unavailable);
    }
  }

  void _choose(PlaceResult place) {
    Navigator.of(context)
        .pop(DestinationSelection(place: place, radiusMeters: _radiusMeters));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('חיפוש יעד'),
        backgroundColor: AppColors.oceanDeep,
        foregroundColor: Colors.white,
      ),
      // One scrolling column: on a small phone with large text, the
      // field, the radius and the results can all be reached.
      body: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: _buildSearchRow(),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _buildRadiusChooser(),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            ..._buildBody(),
            _buildCredit(),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchRow() {
    final searching = _phase == _SearchPhase.searching;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            key: DestinationSearchScreen.queryFieldKey,
            controller: _queryController,
            focusNode: _queryFocus,
            autofocus: widget.initialQuery.isEmpty,
            textInputAction: TextInputAction.search,
            maxLength: SearchSettings.maxQueryLength,
            onSubmitted: (_) => _search(),
            onChanged: (_) {
              if (_inputError != null) setState(() => _inputError = null);
            },
            decoration: InputDecoration(
              labelText: 'כתובת או שם מקום',
              hintText: 'למשל: הרצל 10, חיפה',
              errorText: _inputError,
              counterText: '',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _queryController,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: 'נקה את החיפוש',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _queryController.clear();
                          _queryFocus.requestFocus();
                        },
                      ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: FilledButton(
            key: DestinationSearchScreen.searchButtonKey,
            onPressed: searching ? null : _search,
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            child: const Text('חפש'),
          ),
        ),
      ],
    );
  }

  Widget _buildRadiusChooser() {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        const Text('רדיוס סביב היעד:'),
        SegmentedButton<double>(
          showSelectedIcon: false,
          segments: [
            for (final meters in SearchSettings.radiusChoicesMeters)
              ButtonSegment(
                value: meters,
                label: Text(GeoUtils.formatDistance(meters)),
              ),
          ],
          selected: {_radiusMeters},
          onSelectionChanged: (selection) =>
              setState(() => _radiusMeters = selection.first),
        ),
      ],
    );
  }

  List<Widget> _buildBody() {
    switch (_phase) {
      case _SearchPhase.idle:
        return const [
          _CenteredHint(
            icon: Icons.travel_explore,
            text:
                'הקלידו לאן אתם נוסעים ולחצו ״חפש״.\n'
                'נציג את החניות הפנויות סביב היעד.',
          ),
        ];
      case _SearchPhase.searching:
        return const [_CenteredHint(text: 'מחפשים…', showProgress: true)];
      case _SearchPhase.notFound:
        return [
          Padding(
            padding: const EdgeInsets.all(16),
            child: MapMessageCard(
              icon: Icons.search_off,
              title: 'לא נמצאו תוצאות',
              message:
                  'לא מצאנו את ״$_searchedText״. '
                  'בדקו את הכתובת או חפשו מקום אחר.',
            ),
          ),
        ];
      case _SearchPhase.unavailable:
        return [
          Padding(
            padding: const EdgeInsets.all(16),
            child: MapMessageCard(
              icon: Icons.cloud_off,
              title: 'החיפוש לא זמין כרגע',
              message:
                  'בדקו את החיבור לאינטרנט ונסו שוב. '
                  'אפשר עדיין לראות חניות סביב המיקום הנוכחי במפה.',
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('חזרה למפה'),
                ),
                FilledButton.icon(
                  onPressed: _search,
                  icon: const Icon(Icons.refresh),
                  label: const Text('נסה שוב'),
                ),
              ],
            ),
          ),
        ];
      case _SearchPhase.results:
        return [
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                _results.length == 1
                    ? 'נמצאה תוצאה אחת. בחרו את היעד:'
                    : 'נמצאו ${_results.length} תוצאות. בחרו את היעד:',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
          for (var i = 0; i < _results.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _ResultTile(
              place: _results[i],
              userPosition: widget.userPosition,
              onTap: _choose,
            ),
          ],
        ];
    }
  }

  /// The search results come from OpenStreetMap, whose license asks for credit.
  Widget _buildCredit() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Text(
        '© OpenStreetMap contributors',
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11, color: Colors.black54),
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.place,
    required this.userPosition,
    required this.onTap,
  });

  final PlaceResult place;
  final LatLng? userPosition;
  final void Function(PlaceResult place) onTap;

  @override
  Widget build(BuildContext context) {
    final from = userPosition;
    final distance = from == null
        ? null
        : GeoUtils.formatDistance(
            GeoUtils.distanceInMeters(from, place.position),
          );

    return ListTile(
      leading: const Icon(Icons.place_outlined, color: AppColors.oceanTeal),
      title: Text(
        place.title,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: place.subtitle.isEmpty ? null : Text(place.subtitle),
      trailing: distance == null
          ? null
          : Text('$distance ממך', style: Theme.of(context).textTheme.bodySmall),
      onTap: () => onTap(place),
    );
  }
}

class _CenteredHint extends StatelessWidget {
  const _CenteredHint({
    required this.text,
    this.icon,
    this.showProgress = false,
  });

  final String text;
  final IconData? icon;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 24),
            if (showProgress)
              const CircularProgressIndicator()
            else if (icon != null)
              Icon(icon, size: 48, color: AppColors.oceanMint),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
