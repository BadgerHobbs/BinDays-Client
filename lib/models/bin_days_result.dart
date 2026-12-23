// External Imports
import 'package:meta/meta.dart';

// Internal Imports
import 'bin_day.dart';
import 'notice.dart';

/// The result of a bin days lookup: the bin days, any notices the council
/// publishes about its collections, and its collector's preview date.
@immutable
class BinDaysResult {
  /// Gets the bin days found.
  final List<BinDay> binDays;

  /// Gets the council's notices, empty if it publishes none.
  final List<Notice> notices;

  /// Gets the last date the collector is in preview, or null if it has none.
  /// The preview has ended if the date has passed.
  final DateTime? previewUntil;

  /// Creates an instance of [BinDaysResult].
  const BinDaysResult({
    required this.binDays,
    this.notices = const [],
    this.previewUntil,
  });
}
