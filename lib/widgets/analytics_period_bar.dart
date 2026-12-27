import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../core/theme/app_palette.dart';

enum AnalyticsPeriod {
  today('Today'),
  yesterday('Yesterday'),
  thisWeek('This week'),
  lastWeek('Last week'),
  thisMonth('This month'),
  lastMonth('Last month'),
  thisYear('This year'),
  lastYear('Last year');

  const AnalyticsPeriod(this.label);
  final String label;

  DateTimeRange range(DateTime now) {
    final y = now.year, m = now.month, d = now.day;
    final monday = d - now.weekday + 1;
    final (first, next) = switch (this) {
      today => (DateTime(y, m, d), DateTime(y, m, d + 1)),
      yesterday => (DateTime(y, m, d - 1), DateTime(y, m, d)),
      thisWeek => (DateTime(y, m, monday), DateTime(y, m, monday + 7)),
      lastWeek => (DateTime(y, m, monday - 7), DateTime(y, m, monday)),
      thisMonth => (DateTime(y, m), DateTime(y, m + 1)),
      lastMonth => (DateTime(y, m - 1), DateTime(y, m)),
      thisYear => (DateTime(y), DateTime(y + 1)),
      lastYear => (DateTime(y - 1), DateTime(y)),
    };
    return DateTimeRange(
      start: first,
      end: next.subtract(const Duration(milliseconds: 1)),
    );
  }
}

class AnalyticsPeriodBar extends StatelessWidget {
  const AnalyticsPeriodBar({
    super.key,
    required this.range,
    required this.onChanged,
  });
  final DateTimeRange range;
  final ValueChanged<DateTimeRange> onChanged;

  Future<void> _pick(BuildContext context, bool from) async {
    final selected = await showDatePicker(
      context: context,
      helpText: from ? 'From date' : 'To date',
      initialDate: from ? range.start : range.end,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 5, 12, 31),
    );
    if (!context.mounted || selected == null) return;
    // A crossed boundary starts a new one-day selection.
    final start =
        from || selected.isBefore(range.start) ? selected : range.start;
    final end = !from || selected.isAfter(range.end) ? selected : range.end;
    onChanged(
      DateTimeRange(
        start: start,
        end: DateTime(end.year, end.month, end.day, 23, 59, 59, 999),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final now = DateTime.now();
    final active =
        AnalyticsPeriod.values.where((p) => p.range(now) == range).firstOrNull;
    final format = DateFormat('d MMM yy');
    final radius = BorderRadius.circular(12);
    final labelStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: palette.textPrimary,
    );
    Widget date(bool from) {
      final text = from ? 'From' : 'To';
      return Expanded(
        child: Material(
          color: palette.surface,
          borderRadius: radius,
          child: InkWell(
            key: ValueKey('analytics-$text'),
            borderRadius: radius,
            onTap: () => _pick(context, from),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    text,
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  Text(
                    format.format(from ? range.start : range.end),
                    textAlign: TextAlign.center,
                    style: labelStyle,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final menu = Material(
      borderRadius: radius,
      color: palette.accentFill,
      child: PopupMenuButton<AnalyticsPeriod>(
        tooltip: 'Choose period',
        position: PopupMenuPosition.under,
        onSelected: (p) => onChanged(p.range(DateTime.now())),
        itemBuilder:
            (_) => [
              for (final p in AnalyticsPeriod.values)
                CheckedPopupMenuItem(
                  value: p,
                  checked: p == active,
                  child: Text(p.label),
                ),
            ],
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  active?.label ?? 'Custom',
                  textAlign: TextAlign.center,
                  style: labelStyle.copyWith(color: palette.accent),
                ),
              ),
              Icon(Icons.expand_more, size: 18, color: palette.accent),
            ],
          ),
        ),
      ),
    );
    const gap = SizedBox(width: 6);
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < MediaQuery.textScalerOf(context).scale(13) * 22) {
          return Column(
            children: [
              menu,
              const SizedBox(height: 6),
              Row(children: [date(true), gap, date(false)]),
            ],
          );
        }
        return Row(
          children: [
            Expanded(flex: 11, child: menu),
            gap,
            Expanded(
              flex: 20,
              child: Row(children: [date(true), gap, date(false)]),
            ),
          ],
        );
      },
    );
  }
}
