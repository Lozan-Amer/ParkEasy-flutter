import 'package:latlong2/latlong.dart';

/// One result of a destination search: a place the driver can choose (FR-6).
class PlaceResult {
  const PlaceResult({
    required this.title,
    required this.subtitle,
    required this.position,
  });

  /// Short name shown in bold, e.g. "דיזנגוף 50".
  final String title;

  /// The rest of the address, e.g. "תל אביב-יפו, ישראל". May be empty.
  final String subtitle;

  final LatLng position;

  /// Builds a result from one item of the search service's JSON answer.
  /// Returns null for an item without valid coordinates, so one broken
  /// item never breaks the whole list.
  static PlaceResult? fromJson(Map<String, dynamic> json) {
    final lat = double.tryParse('${json['lat']}');
    final lon = double.tryParse('${json['lon']}');
    if (lat == null || lon == null) return null;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;

    final displayName = (json['display_name'] as String? ?? '').trim();
    final parts = displayName
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    final name = (json['name'] as String? ?? '').trim();

    final String title;
    final List<String> rest;
    if (name.isNotEmpty) {
      title = name;
      rest = parts.isNotEmpty && parts.first == name ? parts.sublist(1) : parts;
    } else if (parts.isNotEmpty) {
      // Street addresses come as "50, דיזנגוף, ..." -> "דיזנגוף 50".
      if (parts.length > 1 && int.tryParse(parts.first) != null) {
        title = '${parts[1]} ${parts[0]}';
        rest = parts.sublist(2);
      } else {
        title = parts.first;
        rest = parts.sublist(1);
      }
    } else {
      return null;
    }

    return PlaceResult(
      title: title,
      subtitle: _shortAddress(rest),
      position: LatLng(lat, lon),
    );
  }

  /// Keeps the address readable: drops the postcode and long admin parts,
  /// at most the 3 most useful parts.
  static String _shortAddress(List<String> parts) {
    final useful = parts
        .where((part) => int.tryParse(part.replaceAll(' ', '')) == null)
        .where((part) => part != 'ישראל')
        .toList();
    return useful.take(3).join(', ');
  }
}
