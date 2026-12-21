import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'stats_models.dart';

String rateOf(int success, int finished) => success > 1
    ? t.stats.rate.of_other(success: success, total: finished)
    : t.stats.rate.of_one(success: success, total: finished);

String rateValue(double? rate) =>
    rate == null ? '\u2014' : SbFormat.percent(rate);

String rateCaption({
  required int success,
  required int failed,
  required double? rate,
}) {
  final finished = success + failed;
  if (finished == 0) return t.stats.rate.none;
  final of = rateOf(success, finished);
  if (isSmallSample(finished)) return '$of \u00B7 ${t.stats.rate.small}';
  return '${rateValue(rate)} \u00B7 $of';
}
