import 'package:bindays_client/models/bin_day.dart';
import 'package:test/test.dart';

void main() {
  group('BinDay', () {
    final binDayJson = <String, dynamic>{
      'date': '2026-12-25',
      'address': {'postcode': 'NE29 0AA', 'uid': '1'},
      'bins': [
        {
          'name': 'General Waste',
          'colour': 'Green',
          'keys': ['General'],
        },
      ],
    };

    test('reads the holiday the bin day falls on', () {
      final binDay = BinDay.fromJson({
        ...binDayJson,
        'holiday': 'Christmas Day',
      });

      expect(binDay.holiday, 'Christmas Day');
      expect(binDay.toJson()['holiday'], 'Christmas Day');
    });

    test('has no holiday when the API leaves it out or sends null', () {
      expect(BinDay.fromJson(binDayJson).holiday, isNull);
      expect(BinDay.fromJson({...binDayJson, 'holiday': null}).holiday, isNull);
    });
  });
}
