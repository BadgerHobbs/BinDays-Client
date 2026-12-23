// External Imports
import 'package:test/test.dart';

// Internal Imports
import 'package:bindays_client/models/collector.dart';

void main() {
  const collectorJson = {
    'name': 'Example Council',
    'websiteUrl': 'https://www.example.gov.uk/',
    'govUkId': 'example',
    'govUkUrl': 'https://www.gov.uk/rubbish-collection-day/example',
    'version': 1,
  };

  test('parses the preview date and keeps it when saved', () {
    final collector = Collector.fromJson({
      ...collectorJson,
      'previewUntil': '2027-03-31',
    });

    expect(collector.previewUntil, DateTime.utc(2027, 3, 31));
    expect(
      Collector.fromJson(collector.toJson()).previewUntil,
      collector.previewUntil,
    );
  });

  test('parses a collector that is not in preview', () {
    final collector = Collector.fromJson({
      ...collectorJson,
      'previewUntil': null,
    });

    expect(collector.previewUntil, isNull);
  });

  test('parses a collector from an API or saved address without a preview '
      'date', () {
    final collector = Collector.fromJson(collectorJson);

    expect(collector.previewUntil, isNull);
    expect(Collector.fromJson(collector.toJson()).previewUntil, isNull);
  });
}
