// External Imports
import 'package:json_annotation/json_annotation.dart';
import 'package:meta/meta.dart';

// Internal Imports
import 'bin_day.dart';
import 'client_side_request.dart';
import 'notice.dart';

part 'get_bin_days_response.g.dart';

/// Converts an optional date string (YYYY-MM-DD) to a DateTime object.
DateTime? _optionalDateFromJson(String? dateStr) =>
    dateStr == null ? null : DateTime.parse('${dateStr}T00:00:00Z');

/// Converts an optional DateTime object to a date string (YYYY-MM-DD).
String? _optionalDateToJson(DateTime? date) =>
    date?.toIso8601String().substring(0, 10);

/// Represents the response from a bin day lookup request.
@immutable
@JsonSerializable()
class GetBinDaysResponse {
  /// Gets the next client-side request to be made.
  final ClientSideRequest? nextClientSideRequest;

  /// Gets the list of bin days found.
  final List<BinDay>? binDays;

  /// Gets the council's notices about its collections, if it publishes any.
  final List<Notice>? notices;

  /// Gets the last date the collector is in preview, or null if it has none or
  /// the API doesn't say. The preview has ended if the date has passed.
  @JsonKey(fromJson: _optionalDateFromJson, toJson: _optionalDateToJson)
  final DateTime? previewUntil;

  /// Creates an instance of [GetBinDaysResponse].
  const GetBinDaysResponse({
    this.nextClientSideRequest,
    this.binDays,
    this.notices,
    this.previewUntil,
  });

  /// Creates a [GetBinDaysResponse] from its JSON representation.
  factory GetBinDaysResponse.fromJson(Map<String, dynamic> json) =>
      _$GetBinDaysResponseFromJson(json);

  /// Converts this [GetBinDaysResponse] instance to its JSON representation.
  Map<String, dynamic> toJson() => _$GetBinDaysResponseToJson(this);
}
