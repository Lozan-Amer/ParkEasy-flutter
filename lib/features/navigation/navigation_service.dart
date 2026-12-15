import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// The navigation apps offered in S-6 (FR-14), the same two as the prototype.
enum NavigationApp {
  waze('Waze'),
  googleMaps('Google Maps');

  const NavigationApp(this.label);

  final String label;
}

/// What happened when the driver chose an app.
enum NavigationOutcome {
  /// The navigation app opened with the parking spot as the destination.
  openedApp,

  /// The app is not installed, so the navigation opened in the browser.
  openedBrowser,

  /// Nothing could be opened (no app and no browser).
  failed,
}

/// Opens an external navigation app with a parking spot as the destination
/// (FR-14, US-6). The app only hands over the coordinates: no account data.
///
/// Read-only: unlike the prototype, opening navigation does not change the
/// report in the database (the prototype shortened its expiry time).
class NavigationService {
  NavigationService({
    Future<bool> Function(Uri uri)? launcher,
    this.isWeb = kIsWeb,
  }) : _launch = launcher ?? _launchExternally;

  final Future<bool> Function(Uri uri) _launch;

  /// True in a browser. A browser cannot open `waze://` or
  /// `google.navigation:` links (it opens an empty tab and still reports
  /// success), so there the web link is used directly.
  final bool isWeb;

  /// Coordinates with 6 decimals (about 10 cm) and a dot, in any locale.
  static String _coord(double value) => value.toStringAsFixed(6);

  /// Link that opens the installed app directly.
  static Uri appUri(NavigationApp app, double lat, double lng) {
    final ll = '${_coord(lat)},${_coord(lng)}';
    switch (app) {
      case NavigationApp.waze:
        return Uri.parse('waze://?ll=$ll&navigate=yes');
      case NavigationApp.googleMaps:
        return defaultTargetPlatform == TargetPlatform.iOS
            ? Uri.parse('comgooglemaps://?daddr=$ll&directionsmode=driving')
            : Uri.parse('google.navigation:q=$ll&mode=d');
    }
  }

  /// Web link, used when the app is not installed (US-6, error case).
  static Uri webUri(NavigationApp app, double lat, double lng) {
    final ll = '${_coord(lat)},${_coord(lng)}';
    switch (app) {
      case NavigationApp.waze:
        return Uri.parse('https://waze.com/ul?ll=$ll&navigate=yes');
      case NavigationApp.googleMaps:
        return Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$ll&travelmode=driving',
        );
    }
  }

  /// Tries the app first and the browser second.
  Future<NavigationOutcome> navigate(
    NavigationApp app,
    double lat,
    double lng,
  ) async {
    if (!isWeb && await _tryLaunch(appUri(app, lat, lng))) {
      return NavigationOutcome.openedApp;
    }
    if (await _tryLaunch(webUri(app, lat, lng))) {
      return NavigationOutcome.openedBrowser;
    }
    return NavigationOutcome.failed;
  }

  Future<bool> _tryLaunch(Uri uri) async {
    try {
      return await _launch(uri);
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> _launchExternally(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
}
