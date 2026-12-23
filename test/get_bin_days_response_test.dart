// External Imports
import 'package:test/test.dart';

// Internal Imports
import 'package:bindays_client/models/get_bin_days_response.dart';
import 'package:bindays_client/models/notice.dart';

void main() {
  final binDaysJson = [
    {
      'date': '2026-12-28',
      'address': {'postcode': 'AB1 2CD', 'uid': '1'},
      'bins': <dynamic>[],
    },
  ];

  test('parses notices returned with the bin days', () {
    final response = GetBinDaysResponse.fromJson({
      'nextClientSideRequest': null,
      'binDays': binDaysJson,
      'notices': [
        {
          'text': 'Christmas 2026\nCollections move one day later.',
          'url': 'https://www.example.gov.uk/christmas',
          'from': '2026-12-25',
          'until': '2027-01-31',
        },
      ],
    });

    final notice = response.notices!.single;
    expect(notice.text, 'Christmas 2026\nCollections move one day later.');
    expect(notice.url, 'https://www.example.gov.uk/christmas');
    expect(notice.from, DateTime.utc(2026, 12, 25));
    expect(notice.until, DateTime.utc(2027, 1, 31));
  });

  test('parses the preview date returned with the bin days', () {
    final response = GetBinDaysResponse.fromJson({
      'nextClientSideRequest': null,
      'binDays': binDaysJson,
      'previewUntil': '2027-03-31',
    });

    expect(response.previewUntil, DateTime.utc(2027, 3, 31));
  });

  test('parses a response from an API without notices or previews', () {
    final response = GetBinDaysResponse.fromJson({
      'nextClientSideRequest': null,
      'binDays': binDaysJson,
    });

    expect(response.binDays, hasLength(1));
    expect(response.notices, isNull);
    expect(response.previewUntil, isNull);
  });

  test('round-trips a notice without a from date', () {
    final notice = Notice(
      text: 'Collections will change over Christmas 2026.',
      url: 'https://www.example.gov.uk/',
      until: DateTime.utc(2027, 1, 31),
    );

    final parsed = Notice.fromJson(notice.toJson());

    expect(parsed.from, isNull);
    expect(parsed.until, notice.until);
    expect(notice.toJson()['until'], '2027-01-31');
  });
}
