// External Imports
import 'package:json_annotation/json_annotation.dart';
import 'package:meta/meta.dart';

part 'collector.g.dart';

/// Helper function for JSON serialization.
/// Converts a URL string to a [Uri] object, returning null if the string is null or invalid.
Uri _uriFromJson(String urlString) => Uri.tryParse(urlString)!;

/// Helper function for JSON serialization.
/// Converts a [Uri] object to its string representation, returning null if the Uri is null.
String _uriToJson(Uri uri) => uri.toString();

/// Converts an optional date string (YYYY-MM-DD) to a DateTime object.
DateTime? _optionalDateFromJson(String? dateStr) =>
    dateStr == null ? null : DateTime.parse('${dateStr}T00:00:00Z');

/// Converts an optional DateTime object to a date string (YYYY-MM-DD).
String? _optionalDateToJson(DateTime? date) =>
    date?.toIso8601String().substring(0, 10);

/// Model which represents a waste collection provider (collector).
@immutable
@JsonSerializable()
class Collector {
  /// Gets the name of the collector.
  final String name;

  /// Gets the website url of the collector.
  @JsonKey(fromJson: _uriFromJson, toJson: _uriToJson)
  final Uri websiteUrl;

  /// Gets the gov.uk id of the collector.
  final String govUkId;

  /// Gets the gov.uk url of the collector.
  @JsonKey(fromJson: _uriFromJson, toJson: _uriToJson)
  final Uri govUkUrl;

  /// Gets the version of the collector.
  final int version;

  /// Gets the last date the collector is in preview, or null if it has none or
  /// the API doesn't say. The preview has ended if the date has passed.
  @JsonKey(fromJson: _optionalDateFromJson, toJson: _optionalDateToJson)
  final DateTime? previewUntil;

  /// Creates an instance of [Collector].
  const Collector({
    required this.name,
    required this.websiteUrl,
    required this.govUkId,
    required this.govUkUrl,
    this.version = 1,
    this.previewUntil,
  });

  /// Creates a [Collector] from its JSON representation.
  factory Collector.fromJson(Map<String, dynamic> json) =>
      _$CollectorFromJson(json);

  /// Converts this [Collector] instance to its JSON representation.
  Map<String, dynamic> toJson() => _$CollectorToJson(this);
}
