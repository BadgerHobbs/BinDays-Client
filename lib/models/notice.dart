// External Imports
import 'package:json_annotation/json_annotation.dart';
import 'package:meta/meta.dart';

part 'notice.g.dart';

/// Converts a date string (YYYY-MM-DD) to a DateTime object.
DateTime _dateFromJson(String dateStr) =>
    DateTime.parse('${dateStr}T00:00:00Z');

/// Converts an optional date string (YYYY-MM-DD) to a DateTime object.
DateTime? _optionalDateFromJson(String? dateStr) =>
    dateStr == null ? null : _dateFromJson(dateStr);

/// Converts a DateTime object to a date string (YYYY-MM-DD).
String _dateToJson(DateTime date) => date.toIso8601String().substring(0, 10);

/// Converts an optional DateTime object to a date string (YYYY-MM-DD).
String? _optionalDateToJson(DateTime? date) =>
    date == null ? null : _dateToJson(date);

/// Model which represents a notice the council publishes about its
/// collections, such as Christmas and New Year changes that its address
/// lookup doesn't show.
@immutable
@JsonSerializable()
class Notice {
  /// Gets the notice text, as plain text in the council's own words.
  final String text;

  /// Gets the URL of the council page the notice was taken from.
  final String url;

  /// Gets the first date the notice affects, if the council states one.
  @JsonKey(fromJson: _optionalDateFromJson, toJson: _optionalDateToJson)
  final DateTime? from;

  /// Gets the last date the notice applies to, after which it is no longer
  /// shown.
  @JsonKey(fromJson: _dateFromJson, toJson: _dateToJson)
  final DateTime until;

  /// Creates an instance of [Notice].
  const Notice({
    required this.text,
    required this.url,
    this.from,
    required this.until,
  });

  /// Creates a [Notice] from its JSON representation.
  factory Notice.fromJson(Map<String, dynamic> json) => _$NoticeFromJson(json);

  /// Converts this [Notice] instance to its JSON representation.
  Map<String, dynamic> toJson() => _$NoticeToJson(this);
}
