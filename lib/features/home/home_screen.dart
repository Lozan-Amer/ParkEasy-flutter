import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/time/server_clock.dart';
import '../../core/utils/geo_utils.dart';
import '../../models/parking_report.dart';
import '../auth/logout_button.dart';
import '../details/report_details_service.dart';
import '../details/report_details_sheet.dart';
import '../list/nearby_list_panel.dart';
import '../leaderboard/leaderboard_button.dart';
import '../leaderboard/leaderboard_screen.dart';
import '../map/location_service.dart';
import '../map/map_settings.dart';
import '../map/widgets/available_count_chip.dart';
import '../map/widgets/location_status_card.dart';
import '../map/widgets/map_message_card.dart';
import '../map/widgets/parking_map_view.dart';
import '../map/widgets/same_point_chooser.dart';
import '../my_car/my_car_button.dart';
import '../my_car/my_car_screen.dart';
import '../navigation/navigation_chooser.dart';
import '../navigation/navigation_service.dart';
import '../report_spot/report_spot_button.dart';
import '../report_spot/report_spot_screen.dart';
import '../reports/reports_service.dart';
import '../search/destination_search_screen.dart';
import '../search/geocoding_service.dart';
import '../search/place_result.dart';
import '../search/search_settings.dart';
import '../search/widgets/destination_bar.dart';
import '../sign_check/sign_check_button.dart';
import '../sign_check/sign_check_screen.dart';

/// Where the screen is in finding the driver's location.
enum LocationPhase { locating, located, unavailable }

/// S-2 · Main screen: the map, the driver's location and the active reports.
///
/// Feature 1 (FR-4, FR-5, FR-7), feature 2 (FR-6: a destination chosen
/// in S-3) and feature 3 (FR-8 list, FR-13 details, FR-14 navigation). This widget holds the screen's STATE (location, destination,
/// reports, errors) and decides what to show. Drawing is done
/// by small widgets in `features/map/widgets/`.
class HomeScreen extends StatefulWidget {
  HomeScreen({
    super.key,
    required this.config,
    LocationService? locationService,
    ReportsService? reportsService,
    GeocodingService? geocodingService,
    ReportDetailsService? detailsService,
    NavigationService? navigationService,
    ServerClock? serverClock,
    this.showMapTiles = true,
  }) : serverClock = serverClock ?? ServerClock.instance,
       locationService = locationService ?? LocationService(),
       reportsService = reportsService ?? ReportsService(),
       geocodingService = geocodingService ?? GeocodingService(),
       detailsService = detailsService ?? ReportDetailsService(),
       navigationService = navigationService ?? NavigationService();

  final AppConfig config;

  /// Services are passed in so widget tests can use fake ones.
  final LocationService locationService;
  final ReportsService reportsService;
  final GeocodingService geocodingService;
  final ReportDetailsService detailsService;
  final NavigationService navigationService;

  /// The server's time: expiry and "דווח לפני…" never use the phone's
  /// clock (NFR-11, AC-13).
  final ServerClock serverClock;

  /// False only in widget tests (no internet for map tiles).
  final bool showMapTiles;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final MapController _mapController = MapController();
  bool _mapReady = false;

  // ---- Location state (FR-4, FR-5) ----
  LocationPhase _phase = LocationPhase.locating;
  LocationIssue? _issue;
  LatLng? _userPosition;
  double? _userAccuracy;
  bool _locating = false;
  StreamSubscription<LatLng>? _positionSubscription;

  // ---- Reports state (FR-7) ----
  List<NearbyReport> _nearbyReports = const [];
  bool _loadingReports = false;
  bool _reportsFailed = false;
  bool _reportsLoadedOnce = false;
  LatLng? _lastLoadCenter;
  int _loadRequestId = 0;
  Timer? _expiryTimer;

  // ---- Destination state (feature 2, FR-6) ----
  PlaceResult? _destination;
  double _destinationRadius = SearchSettings.defaultRadiusMeters;

  /// After choosing a destination or a larger radius, the next answer
  /// zooms the map out just enough to show the reports (still centered on
  /// the destination), so the counter never counts invisible markers.
  bool _fitToReportsOnLoad = false;

  /// Reports are counted around the destination when there is one,
  /// otherwise around the driver (the "reference point" of FR-8).
  LatLng? get _referencePoint => _destination?.position ?? _userPosition;

  double get _radiusMeters => _destination != null
      ? _destinationRadius
      : MapSettings.defaultRadiusMeters;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locate();
    // Every 30 s a report whose time ran out disappears (FR-11, AC-3),
    // judged by the server's time (AC-13). With no server time, the server
    // is asked again and filters by its own clock.
    _expiryTimer = Timer.periodic(MapSettings.expiryRecheckInterval, (_) {
      if (_nearbyReports.isEmpty) return;
      final reference = _referencePoint;
      if (!widget.serverClock.isKnown && reference != null) {
        _loadReports(reference);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positionSubscription?.cancel();
    _expiryTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  /// When the driver comes back from the device settings, check the
  /// location again quietly (without opening the permission dialog).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_phase == LocationPhase.unavailable) {
      _locate(askPermission: false);
      return;
    }
    // The server clock's timer stops while the phone sleeps, so after a
    // pause the reports are read again, which also renews the server time.
    final reference = _referencePoint;
    if (_nearbyReports.isNotEmpty && reference != null) {
      _loadReports(reference);
    }
  }

  // ------------------------------------------------------------------
  // Location
  // ------------------------------------------------------------------

  Future<void> _locate({bool askPermission = true}) async {
    if (_locating) return; // one attempt at a time
    _locating = true;
    setState(() {
      _phase = LocationPhase.locating;
      _issue = null;
    });

    final result = await widget.locationService.getCurrentLocation(
      askPermission: askPermission,
    );
    _locating = false;
    if (!mounted) return;

    if (result.hasPosition) {
      final position = result.position!;
      setState(() {
        _phase = LocationPhase.located;
        _userPosition = position;
        _userAccuracy = result.accuracyMeters;
      });
      _watchPosition();
      // With a destination, the map and the reports stay on it.
      if (_destination == null) {
        _centerMapOn(position);
        _loadReports(position);
      }
    } else {
      // FR-5: no location -> explain, never pretend a default place is
      // the driver's location, and show no position on the map.
      await _positionSubscription?.cancel();
      _positionSubscription = null;
      setState(() {
        _phase = LocationPhase.unavailable;
        _issue = result.issue;
        _userPosition = null;
        _userAccuracy = null;
        // Reports around a chosen destination stay; reports around the
        // driver are removed, because there is no driver position.
        if (_destination == null) _clearReports();
      });
    }
  }

  /// Follows the driver while the screen is open, and reloads the reports
  /// after a real move (MapSettings.reloadAfterMovingMeters).
  void _watchPosition() {
    _positionSubscription ??= widget.locationService.watchPosition().listen(
      (position) {
        if (!mounted) return;
        setState(() => _userPosition = position);
        // With a destination, moving does not change the reports.
        if (_destination != null) return;
        final last = _lastLoadCenter;
        if (last == null ||
            GeoUtils.distanceInMeters(last, position) >=
                MapSettings.reloadAfterMovingMeters) {
          _loadReports(position);
        }
      },
      // A lost GPS signal keeps the last known position on the map.
      onError: (Object _) {},
    );
  }

  void _centerMapOn(LatLng position, {double zoom = MapSettings.streetZoom}) {
    if (_mapReady) {
      _mapController.move(position, zoom);
    }
    // If the map is not ready yet, _onMapReady centers it.
  }

  void _onMapReady() {
    _mapReady = true;
    final destination = _destination;
    final position = _userPosition;
    if (destination != null) {
      _mapController.move(destination.position, SearchSettings.destinationZoom);
    } else if (position != null) {
      _mapController.move(position, MapSettings.streetZoom);
    }
  }

  // ------------------------------------------------------------------
  // Details and navigation (feature 3, FR-13, FR-14)
  // ------------------------------------------------------------------

  /// Opens S-5. If the report is no longer active, the map reloads so it
  /// disappears from the map, the list and the counter.
  Future<void> _openDetails(ParkingReport report) async {
    final becameInactive = await showReportDetails(
      context,
      reportId: report.id,
      detailsService: widget.detailsService,
      navigationService: widget.navigationService,
      serverClock: widget.serverClock,
      referencePoint: _referencePoint,
      referenceIsDestination: _destination != null,
    );
    final reference = _referencePoint;
    if (mounted && becameInactive && reference != null) {
      _loadReports(reference);
    }
  }

  /// Navigating straight from the list, without S-5 (US-6, NFR-12).
  /// Several reports at one point: the driver picks one, then S-5 opens.
  Future<void> _chooseAtSamePoint(List<ParkingReport> reports) async {
    final chosen = await showSamePointChooser(
      context,
      reports,
      serverNow: widget.serverClock.now(),
    );
    if (chosen != null && mounted) await _openDetails(chosen);
  }

  /// FR-10: opens S-4. After a saved report the map reloads.
  Future<void> _openReportSpot() async {
    final saved = await openReportSpotScreen(
      context,
      locationService: widget.locationService,
      fallbackPosition: _userPosition,
    );
    final reference = _referencePoint;
    if (mounted && saved && reference != null) {
      _loadReports(reference);
    }
  }

  /// FR-19: opens S-9.
  void _openLeaderboard() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => LeaderboardScreen()),
    );
  }

  /// FR-21, FR-22: opens S-8. The saved car is private and is not a report,
  /// so the map stays as it is.
  void _openMyCar() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MyCarScreen(
          locationService: widget.locationService,
          navigationService: widget.navigationService,
          fallbackPosition: _userPosition,
          showMapTiles: widget.showMapTiles,
        ),
      ),
    );
  }

  /// FR-27: opens S-10. A check never changes the reports (FR-34), so the
  /// map does not reload afterwards.
  void _openSignCheck() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SignCheckScreen(
          onOpenAppSettings: widget.locationService.openAppSettings,
        ),
      ),
    );
  }

  void _navigateTo(ParkingReport report) {
    showNavigationChooser(
      context,
      service: widget.navigationService,
      latitude: report.latitude,
      longitude: report.longitude,
    );
  }

  // ------------------------------------------------------------------
  // Destination (feature 2, FR-6)
  // ------------------------------------------------------------------

  /// Opens S-3. When the driver chooses a place, the map moves to it and
  /// the reports around it are loaded.
  Future<void> _openSearch() async {
    final selection = await Navigator.of(context).push<DestinationSelection>(
      MaterialPageRoute(
        builder: (_) => DestinationSearchScreen(
          geocodingService: widget.geocodingService,
          userPosition: _userPosition,
          initialQuery: _destination?.title ?? '',
          initialRadiusMeters: _destinationRadius,
        ),
      ),
    );
    if (!mounted || selection == null) return; // back without choosing
    setState(() {
      _destination = selection.place;
      _destinationRadius = selection.radiusMeters;
      _clearReports();
      _fitToReportsOnLoad = true;
    });
    _centerMapOn(
      selection.place.position,
      zoom: SearchSettings.destinationZoom,
    );
    _loadReports(selection.place.position);
  }

  /// Zooms out (never in beyond the destination zoom) until the
  /// destination and all its reports are on screen, keeping the
  /// destination in the center.
  void _fitDestinationAndReports() {
    final destination = _destination;
    if (destination == null || !_mapReady || _nearbyReports.isEmpty) return;
    final points = GeoUtils.mirroredAround(destination.position, [
      for (final nearby in _nearbyReports)
        LatLng(nearby.report.latitude, nearby.report.longitude),
    ]);
    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        // Room for the search bar and messages above, the credit below.
        padding: const EdgeInsets.fromLTRB(48, 220, 48, 96),
        maxZoom: SearchSettings.destinationZoom,
      ),
    );
  }

  /// "Enlarge the radius" when there are no reports near the destination.
  void _enlargeRadius(double meters) {
    setState(() {
      _destinationRadius = meters;
      _fitToReportsOnLoad = true;
    });
    _loadReports(_destination!.position);
  }

  /// Back to the reports around the driver (or to "no location").
  void _clearDestination() {
    setState(() {
      _destination = null;
      // The next search starts again from the default radius.
      _destinationRadius = SearchSettings.defaultRadiusMeters;
      _clearReports();
    });
    final position = _userPosition;
    if (position != null) {
      _centerMapOn(position);
      _loadReports(position);
    }
  }

  /// Forgets the shown reports and ignores any answer still on its way.
  void _clearReports() {
    _loadRequestId++;
    _nearbyReports = const [];
    _reportsLoadedOnce = false;
    _reportsFailed = false;
    _loadingReports = false;
    _lastLoadCenter = null;
    _fitToReportsOnLoad = false;
  }

  // ------------------------------------------------------------------
  // Reports
  // ------------------------------------------------------------------

  Future<void> _loadReports(LatLng center) async {
    final requestId = ++_loadRequestId;
    _lastLoadCenter = center;
    setState(() {
      _loadingReports = true;
      _reportsFailed = false;
    });

    try {
      final reports = await widget.reportsService.fetchActiveReportsNear(
        center,
        _radiusMeters,
      );
      // Ignore an old answer if a newer request was started meanwhile.
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _nearbyReports = reports;
        _loadingReports = false;
        _reportsLoadedOnce = true;
      });
      if (_fitToReportsOnLoad) {
        _fitToReportsOnLoad = false;
        _fitDestinationAndReports();
      }
    } on ReportsLoadException {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _loadingReports = false;
        _reportsFailed = true;
        // Allow the next GPS update to try again.
        _lastLoadCenter = null;
      });
    }
  }

  /// Only reports that are still active right now are displayed.
  List<ParkingReport> get _visibleReports => [
    for (final nearby in _nearbyReports)
      if (nearby.report.isActive(now: widget.serverClock.now())) nearby.report,
  ];

  // ------------------------------------------------------------------
  // UI
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final visibleReports = _visibleReports;
    final reference = _referencePoint;
    // FR-8: the list, nearest first from the reference point, right now.
    final listed = reference == null
        ? const <ListedReport>[]
        : ListedReport.sortByDistance(visibleReports, reference);
    final showList = listed.isNotEmpty;

    return Scaffold(
      appBar: _buildAppBar(),
      // SafeArea keeps the map credit and buttons above the system
      // navigation bar on phones with edge-to-edge screens.
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ParkingMapView(
                      mapController: _mapController,
                      reports: visibleReports,
                      userPosition: _userPosition,
                      userAccuracyMeters: _userAccuracy,
                      onMapReady: _onMapReady,
                      showTiles: widget.showMapTiles,
                      destination: _destination?.position,
                      destinationLabel: _destination?.title,
                      destinationRadiusMeters: _destination == null
                          ? null
                          : _destinationRadius,
                      onReportTap: _openDetails, // FR-13
                      onGroupTap: _chooseAtSamePoint,
                    ),
                  ),
                  // Search, messages and the counter, at the top of the map.
                  // Scrollable, so on a small screen with large text every
                  // button can still be reached.
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 144),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DestinationBar(
                              onOpenSearch: _openSearch,
                              destination: _destination,
                              radiusMeters: _destinationRadius,
                              onCenterOnDestination: () => _centerMapOn(
                                _destination!.position,
                                zoom: SearchSettings.destinationZoom,
                              ),
                              onClear: _clearDestination,
                            ),
                            const SizedBox(height: 10),
                            _buildTopOverlay(visibleReports.length),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // FR-10: the "דווח על חניה פנויה" button, bottom-right
                  // in RTL. Enabled only when the location is known (FR-5).
                  PositionedDirectional(
                    start: 16,
                    // Leaves room for the "center on me" button.
                    end: 88,
                    bottom: 16,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SignCheckButton(onPressed: _openSignCheck),
                          const SizedBox(height: 8),
                          ReportSpotButton(
                            enabled: _phase == LocationPhase.located,
                            onPressed: _openReportSpot,
                          ),
                        ],
                      ),
                    ),
                  ),
                  // "Center on me", bottom-left in RTL (above the map credit).
                  if (_phase == LocationPhase.located)
                    PositionedDirectional(
                      end: 16,
                      bottom: 16,
                      child: FloatingActionButton(
                        tooltip: 'מרכז את המפה על המיקום שלי',
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.oceanDeep,
                        onPressed: () => _centerMapOn(_userPosition!),
                        child: const Icon(Icons.my_location),
                      ),
                    ),
                ],
              ),
            ),
            // FR-8: the nearby list under the map.
            if (showList)
              NearbyListPanel(
                reports: listed,
                aroundDestination: _destination != null,
                serverNow: widget.serverClock.now(),
                onOpenDetails: _openDetails,
                onNavigate: _navigateTo,
              ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.oceanMid, AppColors.oceanDeep],
          ),
        ),
      ),
      titleSpacing: 12,
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(
                colors: [AppColors.oceanTeal, AppColors.oceanMint],
              ),
            ),
            child: const Icon(Icons.location_on, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 10),
          // Flexible + ellipsis: on a small phone with large text the
          // title shrinks instead of overflowing.
          const Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ParkEasy',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                Text(
                  'מוצאים חניה בעזרת הקהילה',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: AppColors.oceanMint),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        LeaderboardButton(onPressed: _openLeaderboard), // FR-19
        MyCarButton(onPressed: _openMyCar), // FR-21
        // FR-3: logout. AuthGate then shows the login screen.
        LogoutButton(),
      ],
    );
  }

  /// Chooses the message for the current state. Only one main message is
  /// shown at a time, so the driver always knows what is going on.
  Widget _buildTopOverlay(int visibleCount) {
    if (_destination != null) return _buildDestinationOverlay(visibleCount);
    switch (_phase) {
      case LocationPhase.locating:
        return const MapMessageCard(
          icon: Icons.my_location,
          title: 'מאתרים את המיקום שלך…',
          message: 'זה לוקח בדרך כלל כמה שניות.',
          showProgress: true,
        );
      case LocationPhase.unavailable:
        return LocationStatusCard(
          issue: _issue!,
          onRequestPermission: () => _locate(),
          onOpenAppSettings: widget.locationService.openAppSettings,
          onOpenLocationSettings: widget.locationService.openLocationSettings,
          onRetry: () => _locate(),
        );
      case LocationPhase.located:
        if (_reportsFailed && !_loadingReports) {
          return MapMessageCard(
            icon: Icons.cloud_off,
            title: 'לא הצלחנו לטעון את החניות',
            message: 'בדקו את החיבור לאינטרנט ונסו שוב.',
            actions: [
              FilledButton.icon(
                onPressed: () => _loadReports(_referencePoint!),
                icon: const Icon(Icons.refresh),
                label: const Text('נסה שוב'),
              ),
            ],
          );
        }
        return Align(
          alignment: AlignmentDirectional.topStart,
          child: AvailableCountChip(
            count: visibleCount,
            radiusText: GeoUtils.formatDistance(_radiusMeters),
            loading: _loadingReports && !_reportsLoadedOnce,
          ),
        );
    }
  }

  /// Messages when a destination is chosen (feature 2).
  Widget _buildDestinationOverlay(int visibleCount) {
    final destination = _destination!;
    final children = <Widget>[];

    if (_reportsFailed && !_loadingReports) {
      children.add(
        MapMessageCard(
          icon: Icons.cloud_off,
          title: 'לא הצלחנו לטעון את החניות',
          message: 'בדקו את החיבור לאינטרנט ונסו שוב.',
          actions: [
            FilledButton.icon(
              onPressed: () => _loadReports(destination.position),
              icon: const Icon(Icons.refresh),
              label: const Text('נסה שוב'),
            ),
          ],
        ),
      );
    } else if (_reportsLoadedOnce && !_loadingReports && visibleCount == 0) {
      // No active reports near the destination: offer a larger radius.
      final larger = SearchSettings.radiusChoicesMeters
          .where((meters) => meters > _destinationRadius)
          .toList();
      children.add(
        MapMessageCard(
          icon: Icons.search_off,
          title: 'אין כרגע דיווחים פעילים ליד היעד',
          message:
              'אין חניות פנויות ברדיוס '
              '${GeoUtils.formatDistance(_destinationRadius)} '
              'סביב ${destination.title}.',
          actions: [
            if (larger.isNotEmpty)
              FilledButton.icon(
                onPressed: () => _enlargeRadius(larger.first),
                icon: const Icon(Icons.zoom_out_map),
                label: Text(
                  'הגדל רדיוס ל־${GeoUtils.formatDistance(larger.first)}',
                ),
              ),
          ],
        ),
      );
    } else {
      children.add(
        Align(
          alignment: AlignmentDirectional.topStart,
          child: AvailableCountChip(
            count: visibleCount,
            radiusText: GeoUtils.formatDistance(_radiusMeters),
            loading: _loadingReports && !_reportsLoadedOnce,
            aroundDestination: true,
          ),
        ),
      );
    }

    // Without the driver's location, say so briefly: distances and the
    // reports are around the destination, not around the driver (FR-5).
    if (_phase == LocationPhase.unavailable) {
      children.add(const SizedBox(height: 8));
      children.add(
        Align(
          alignment: AlignmentDirectional.topStart,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'המיקום שלך לא זמין · מוצגות חניות סביב היעד',
              style: TextStyle(fontSize: 13, color: Colors.black87),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}
