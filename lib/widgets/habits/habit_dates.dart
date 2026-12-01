import '../../l10n/app_localizations.dart';
import '../../utils/format_utils.dart';

/// A habit date for display: "Oct 20" (day-first in Arabic / Russian), with
/// the year appended only when it isn't the current one — a goal can run into
/// next year ("Jan 17 2027"), and an end date with no year would then be
/// ambiguous.
String fmtHabitDate(DateTime d, AppLocalizations l10n) {
  final base = fmtDateShort(d, l10n);
  return d.year == DateTime.now().year ? base : '$base ${d.year}';
}
