import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/media/photo_service.dart';
import '../../core/theme/app_colors.dart';
import '../map/location_service.dart';
import '../navigation/navigation_chooser.dart';
import '../navigation/navigation_service.dart';
import 'my_car_service.dart';
import 'parked_car.dart';
import 'widgets/save_car_form.dart';
import 'widgets/saved_car_card.dart';

/// S-8 · "הרכב שלי" (FR-21, FR-22, US-9).
///
/// With no saved car it shows the form. With a saved car it shows where it
/// is, and the driver can navigate to it, save a new place or delete it.
class MyCarScreen extends StatefulWidget {
  MyCarScreen({
    super.key,
    required this.locationService,
    required this.navigationService,
    MyCarService? service,
    PhotoService? photoService,
    this.fallbackPosition,
    this.showMapTiles = true,
  }) : service = service ?? MyCarService(),
       photoService = photoService ?? PhotoService();

  final LocationService locationService;
  final NavigationService navigationService;
  final MyCarService service;
  final PhotoService photoService;

  /// The position the map already shows, used when a fresh one is late.
  final LatLng? fallbackPosition;

  /// False only in widget tests (no internet for map tiles).
  final bool showMapTiles;

  @override
  State<MyCarScreen> createState() => _MyCarScreenState();
}

class _MyCarScreenState extends State<MyCarScreen> {
  bool _loading = true;
  bool _loadFailed = false;
  bool _offline = false;
  bool _deleting = false;

  /// The driver pressed "עדכן מיקום" while a car is saved.
  bool _editing = false;
  ParkedCar? _car;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final snapshot = await widget.service.load();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _car = snapshot.car;
        _offline = snapshot.offline;
      });
    } on MyCarException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  void _onSaved(ParkedCar car) {
    setState(() {
      _car = car;
      _editing = false;
      _offline = false;
    });
    _say('שמרנו איפה חנית.');
  }

  Future<void> _delete(ParkedCar car) async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('למחוק את מיקום הרכב?'),
        content: const Text('המיקום, ההערה והתמונה יימחקו.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('חזרה'),
          ),
          TextButton(
            key: const Key('confirm-delete-car'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('מחק'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await widget.service.delete(car);
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _car = null;
      });
      _say('מיקום הרכב נמחק.');
    } on MyCarException {
      if (!mounted) return;
      setState(() => _deleting = false);
      _say('המחיקה לא הצליחה. בדקו את החיבור לאינטרנט ונסו שוב.');
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('הרכב שלי')),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_loadFailed) return _LoadFailed(onRetry: _load);

    final car = _car;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: car == null || _editing
          ? SaveCarForm(
              service: widget.service,
              locationService: widget.locationService,
              photoService: widget.photoService,
              fallbackPosition: widget.fallbackPosition,
              replacing: car != null,
              onSaved: _onSaved,
              onCancel: car == null
                  ? null
                  : () => setState(() => _editing = false),
            )
          : SavedCarCard(
              // A new saved place gets a new card, which loads its photo.
              key: ValueKey(car.savedAt),
              car: car,
              service: widget.service,
              offline: _offline,
              busy: _deleting,
              userPosition: widget.fallbackPosition,
              showMapTiles: widget.showMapTiles,
              onNavigate: () => showNavigationChooser(
                context,
                service: widget.navigationService,
                latitude: car.position.latitude,
                longitude: car.position.longitude,
              ),
              onUpdate: () => setState(() => _editing = true),
              onDelete: () => _delete(car),
            ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.cloud_off, size: 48, color: AppColors.oceanMid),
            const SizedBox(height: 12),
            const Text(
              'לא הצלחנו לטעון את מיקום הרכב. '
              'בדקו את החיבור לאינטרנט ונסו שוב.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('נסה שוב'),
            ),
          ],
        ),
      ),
    );
  }
}
