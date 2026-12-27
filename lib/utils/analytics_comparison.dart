import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/expense.dart';

/// Compare complete calendar months, or the same elapsed days this month.
/// A partial range cannot safely include a private Family month aggregate.
class AnalyticsComparison {
  final DateTime start;
  final DateTime end;
  final DateTime currentEnd;
  final String label;
  final bool partial;

  const AnalyticsComparison._(
    this.start,
    this.end,
    this.currentEnd,
    this.label,
    this.partial,
  );

  static AnalyticsComparison? forMonth(DateTimeRange range, DateTime now) {
    final month = range.start;
    final last = DateTime(month.year, month.month + 1, 0);
    if (month.day != 1 ||
        !DateUtils.isSameDay(range.end, last) ||
        month.isAfter(now)) {
      return null;
    }
    final previous = DateTime(month.year, month.month - 1);
    final previousLast = DateTime(month.year, month.month, 0);
    final partial = DateUtils.isSameMonth(month, now) && now.day < last.day;
    final days =
        partial ? now.day.clamp(1, previousLast.day) : previousLast.day;
    final end = DateTime(
      previous.year,
      previous.month,
      days + 1,
    ).subtract(const Duration(microseconds: 1));
    final currentEnd =
        partial
            ? DateTime(
              month.year,
              month.month,
              days + 1,
            ).subtract(const Duration(microseconds: 1))
            : range.end;
    final label =
        partial
            ? "${days == 1 ? '1' : '1–$days'} ${DateFormat('MMM').format(previous)}"
            : DateFormat('MMMM').format(previous);
    return AnalyticsComparison._(previous, end, currentEnd, label, partial);
  }

  double? change(
    List<Expense> current,
    List<Expense> previous, {
    required bool income,
  }) {
    bool matches(Expense e) => income ? e.isIncome : e.isExpense;
    if (partial &&
        [...current, ...previous].any((e) => matches(e) && !e.hasExactDate)) {
      return null;
    }
    final prior = previous
        .where(
          (e) =>
              matches(e) &&
              !e.dateTime.isBefore(start) &&
              !e.dateTime.isAfter(end),
        )
        .fold<double>(0, (s, e) => s + e.amount);
    if (prior <= 0) return null;
    final comparable = current.where(
      (e) => matches(e) && !e.dateTime.isAfter(currentEnd),
    );
    if (comparable.isEmpty) return null;
    final total = comparable.fold<double>(0, (s, e) => s + e.amount);
    final priorPaise = (prior * 100).round();
    if (priorPaise == 0) return null;
    return ((total * 100).round() - priorPaise) * 100 / priorPaise;
  }
}
