import 'package:flutter_test/flutter_test.dart';
import 'package:parkeasy_app/features/search/place_result.dart';

// Unit tests: turning the search service's JSON into results (FR-6).

void main() {
  group('PlaceResult.fromJson', () {
    test('a named place: the name is the title, the rest is the address', () {
      final place = PlaceResult.fromJson({
        'lat': '32.7940',
        'lon': '34.9896',
        'name': 'הטכניון',
        'display_name': 'הטכניון, נווה שאנן, חיפה, 3200003, ישראל',
      })!;
      expect(place.title, 'הטכניון');
      // Postcode and country are dropped; at most 3 parts.
      expect(place.subtitle, 'נווה שאנן, חיפה');
      expect(place.position.latitude, closeTo(32.7940, 1e-9));
      expect(place.position.longitude, closeTo(34.9896, 1e-9));
    });

    test('a street address "50, דיזנגוף, ..." becomes "דיזנגוף 50"', () {
      final place = PlaceResult.fromJson({
        'lat': 32.0776,
        'lon': 34.7740,
        'name': '',
        'display_name': '50, דיזנגוף, הצפון הישן, תל אביב-יפו, ישראל',
      })!;
      expect(place.title, 'דיזנגוף 50');
      expect(place.subtitle, 'הצפון הישן, תל אביב-יפו');
    });

    test('items without valid coordinates or a name are skipped', () {
      expect(
        PlaceResult.fromJson({'lat': 'x', 'lon': '34', 'display_name': 'א'}),
        isNull,
      );
      expect(
        PlaceResult.fromJson({'lat': '95', 'lon': '34', 'display_name': 'א'}),
        isNull,
      );
      expect(
        PlaceResult.fromJson({'lat': '32', 'lon': '34', 'display_name': ''}),
        isNull,
      );
    });
  });
}
