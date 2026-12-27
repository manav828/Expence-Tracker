import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../../../core/utils/responsive.dart';
import '../../../widgets/common/responsive_layout.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../models/split_models.dart';
import '../../../providers/split_provider.dart';
import '../../../utils/category_icons.dart';
import '../../../widgets/receipt_attachment_sheet.dart';
import '../add_split_expense_sheet.dart';
import '../widgets/dashed_border_painter.dart';
import '../../../core/theme/app_colors.dart';

/// Screen 1: CheQ-style Trip Expenses View.
class SplitExpensesView extends StatelessWidget {
  final SplitGroup group;
  final VoidCallback onAddExpenseTap;
  final VoidCallback onSettleUpTap;
  final VoidCallback onEditGroupTap;
  final VoidCallback onShareInviteTap;
  final VoidCallback onTripModeTap;

  const SplitExpensesView({
    super.key,
    required this.group,
    required this.onAddExpenseTap,
    required this.onSettleUpTap,
    required this.onEditGroupTap,
    required this.onShareInviteTap,
    required this.onTripModeTap,
  });

  static const _charcoal = Color(0xFF1A1D1F);
  static const _muted = Color(0xFF6F767E);
  static const _cheqGreen = AppColors.primary;
  static const _cheqGreenDark = Color(0xFF546B30);

  @override
  Widget build(BuildContext context) {
    return Consumer<SplitProvider>(
      builder: (context, sp, _) {
        final expenses = sp.getExpensesForGroup(group.id);
        final members = sp.getMembersForGroup(group.id);
        final memberMap = {for (final m in members) m.id: m.name};
        final currentMember =
            sp.getCurrentMemberForGroup(group.id) ??
            members.firstOrNull ??
            SplitMember(
              id: '',
              groupId: group.id,
              name: 'You',
              joinedAt: DateTime.now(),
            );

        final combinedResult = sp.getCombinedBalancesResult(group.id);
        final isHousehold = combinedResult.memberToGroupMap.containsKey(
          currentMember.id,
        );
        final netBalance = combinedResult.getSettlementBalanceForMember(
          currentMember.id,
        );
        final statusAmount = '₹${netBalance.abs().toStringAsFixed(2)}';
        final netStatus = switch (netBalance) {
          > 0 =>
            isHousehold
                ? 'Household is owed $statusAmount'
                : 'You are owed $statusAmount',
          < 0 =>
            isHousehold
                ? 'Household owes $statusAmount'
                : 'You owe $statusAmount',
          _ => isHousehold ? 'Household net balance: ₹0.00' : 'All settled up!',
        };
        final totalSpend = expenses.fold(
          0.0,
          (sum, exp) => sum + exp.totalAmount,
        );
        final fmt = NumberFormat('#,##,##0.00');

        final isTripActive =
            sp.isTripModeActive && sp.activeTripGroupId == group.id;

        // Group expenses by formatted date
        final Map<String, List<SplitExpense>> groupedExpenses = {};
        for (final exp in expenses) {
          final dateKey = _formatExpenseDateHeader(exp.createdAt);
          groupedExpenses.putIfAbsent(dateKey, () => []).add(exp);
        }

        return Walkthrough('split.expenses', child: Scaffold(
          backgroundColor: AppPalette.adapt(
            context,
            const Color(0xFFF6F7F9),
            AppColorRole.subtle,
          ),
          body: ResponsiveCenter(
            maxWidth: 1080,
            padding: EdgeInsets.zero,
            child: RefreshIndicator(
              color: _cheqGreen,
              onRefresh: () => sp.loadGroupDetail(group.id),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // 1. Top Forest Teal Hero Header & Stitched CheQ Card
                  SliverToBoxAdapter(
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF232D16), Color(0xFF394621)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(32),
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        MediaQuery.of(context).padding.top + 8,
                        16,
                        22,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top Nav: Back | Title & Tag | Actions
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  color: Colors.white70,
                                  size: 20,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                constraints: const BoxConstraints(),
                                tooltip: 'Edit Group',
                                onPressed: onEditGroupTap,
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                icon: const Icon(
                                  Icons.share_outlined,
                                  color: Colors.white70,
                                  size: 20,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                constraints: const BoxConstraints(),
                                tooltip: 'Share Invite',
                                onPressed: onShareInviteTap,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Group Title & TRIP GROUP Badge
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  group.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: onTripModeTap,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        isTripActive
                                            ? AppColors.primary.withValues(
                                              alpha: 0.25,
                                            )
                                            : const Color(
                                              0xFF394621,
                                            ).withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color:
                                          isTripActive
                                              ? const Color(0xFFA0BC78)
                                              : const Color(
                                                0xFFC6D99B,
                                              ).withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isTripActive) ...[
                                        const Icon(
                                          Icons.flight_takeoff_rounded,
                                          size: 11,
                                          color: Color(0xFFA0BC78),
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      Text(
                                        isTripActive
                                            ? 'TRIP MODE ON'
                                            : 'TRIP GROUP',
                                        style: TextStyle(
                                          color:
                                              isTripActive
                                                  ? const Color(0xFFA0BC78)
                                                  : const Color(0xFFC6D99B),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // CheQ Stitched Card
                          Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              // Peeking back card layer
                              Positioned(
                                top: -6,
                                left: 12,
                                right: 12,
                                child: Container(
                                  height: 30,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF394621),
                                        Color(0xFF596C32),
                                      ],
                                    ),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(20),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.25,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // Main Stitched Card
                              TourTip(1, 'Group balance', 'Review the balance and member count before adding a shared expense.', child: Container(
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF596C32),
                                      Color(0xFF596C32),
                                      Color(0xFF596C32),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: const Color(
                                      0xFF91A85D,
                                    ).withValues(alpha: 0.4),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(
                                        0xFF232D16,
                                      ).withValues(alpha: 0.4),
                                      blurRadius: 28,
                                      offset: const Offset(0, 12),
                                    ),
                                  ],
                                ),
                                child: CustomPaint(
                                  painter: DashedBorderPainter(
                                    color: AppPalette.adapt(
                                      context,
                                      Color(0x73FFFFFF),
                                      AppColorRole.subtle,
                                    ),
                                    radius: 18,
                                    strokeWidth: 1.5,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      14,
                                      16,
                                      14,
                                    ),
                                    child: Stack(
                                      children: [
                                        // Right Edge SIM Notch
                                        Positioned(
                                          right: -16,
                                          top: 18,
                                          child: Container(
                                            width: 24,
                                            height: 42,
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                colors: [
                                                  Color(0xFF91A85D),
                                                  Color(0xFF596C32),
                                                ],
                                              ),
                                              borderRadius:
                                                  const BorderRadius.horizontal(
                                                    left: Radius.circular(16),
                                                  ),
                                              border: Border.all(
                                                color: Colors.white.withValues(
                                                  alpha: 0.25,
                                                ),
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.18),
                                                  blurRadius: 8,
                                                  offset: const Offset(-2, 0),
                                                ),
                                              ],
                                            ),
                                            child: Center(
                                              child: Container(
                                                width: 12,
                                                height: 12,
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFF394621,
                                                  ),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: const Color(
                                                      0xFFC6D99B,
                                                    ).withValues(alpha: 0.6),
                                                  ),
                                                ),
                                                child: Center(
                                                  child: Container(
                                                    width: 4,
                                                    height: 4,
                                                    decoration:
                                                        const BoxDecoration(
                                                          color: Color(
                                                            0xFFC6D99B,
                                                          ),
                                                          shape:
                                                              BoxShape.circle,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),

                                        // Main Card Content
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            // Top Row: Available Balance + Members count
                                            Wrap(
                                              alignment:
                                                  WrapAlignment
                                                      .spaceBetween,
                                              children: [
                                                const Text(
                                                  'Available Balance',
                                                  style: TextStyle(
                                                    color: Color(0xFFEFF0D8),
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                                Container(
                                                  margin: const EdgeInsets.only(
                                                    right: 16,
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0xFF394621,
                                                    ).withValues(alpha: 0.6),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          20,
                                                        ),
                                                    border: Border.all(
                                                      color: const Color(
                                                        0xFFB9CA85,
                                                      ).withValues(alpha: 0.3),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Container(
                                                        width: 6,
                                                        height: 6,
                                                        decoration:
                                                            const BoxDecoration(
                                                              color: Color(
                                                                0xFFC6D99B,
                                                              ),
                                                              shape:
                                                                  BoxShape
                                                                      .circle,
                                                            ),
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        '${members.length} Members Split',
                                                        style: TextStyle(
                                                          color:
                                                              AppPalette.adapt(
                                                                context,
                                                                Color(
                                                                  0xFFEEF1DA,
                                                                ),
                                                                AppColorRole
                                                                    .muted,
                                                              ),
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),

                                            // Big Hero Total Spend
                                            Text(
                                              '₹${fmt.format(totalSpend)}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 30,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: -0.6,
                                              ),
                                            ),
                                            const SizedBox(height: 8),

                                            // Net status pill
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(
                                                  0xFF232D16,
                                                ).withValues(alpha: 0.75),
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                                border: Border.all(
                                                  color: const Color(
                                                    0xFFB9CA85,
                                                  ).withValues(alpha: 0.25),
                                                ),
                                              ),
                                              child: Wrap(
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  Container(
                                                    width: 7,
                                                    height: 7,
                                                    decoration: BoxDecoration(
                                                      color:
                                                          netBalance > 0
                                                              ? const Color(
                                                                0xFFC6D99B,
                                                              )
                                                              : (netBalance < 0
                                                                  ? const Color(
                                                                    0xFFEF4444,
                                                                  )
                                                                  : AppPalette.adapt(
                                                                    context,
                                                                    const Color(
                                                                      0xFF94A3B8,
                                                                    ),
                                                                    AppColorRole
                                                                        .muted,
                                                                  )),
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    'Net status: $netStatus',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 14),

                                            // Quick action buttons inside card
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: TourTip(2, 'Split a purchase', 'Choose who paid, who shared the expense and how much each person owes.', child: ElevatedButton.icon(
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor:
                                                          const Color(
                                                            0xFFC6D99B,
                                                          ),
                                                      foregroundColor:
                                                          Colors.white,
                                                      elevation: 0,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            vertical: 10,
                                                          ),
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              20,
                                                            ),
                                                      ),
                                                    ),
                                                    onPressed: onAddExpenseTap,
                                                    icon: const Icon(
                                                      Icons.add_rounded,
                                                      size: 16,
                                                    ),
                                                    label: const Text(
                                                      'Add Expense',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  )),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: TourTip(3, 'Settle balances', 'See who owes whom and record payments after money changes hands.', child: ElevatedButton.icon(
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor:
                                                          const Color(
                                                            0xFFC6D99B,
                                                          ),
                                                      foregroundColor:
                                                          Colors.white,
                                                      elevation: 0,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            vertical: 10,
                                                          ),
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              20,
                                                            ),
                                                      ),
                                                    ),
                                                    onPressed: onSettleUpTap,
                                                    icon: const Icon(
                                                      Icons.call_made_rounded,
                                                      size: 15,
                                                    ),
                                                    label: const Text(
                                                      'Settle Up',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  )),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 2. Body Content Sheet
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Promo Auto-Synced Banner
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  AppPalette.adapt(
                                    context,
                                    Color(0xFFEDF1D9),
                                    AppColorRole.subtle,
                                  ),
                                  AppPalette.adapt(
                                    context,
                                    Color(0xFFEFF0D8),
                                    AppColorRole.subtle,
                                  ),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(
                                  0xFFD3D9AC,
                                ).withValues(alpha: 0.8),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                       Wrap(
                                        children: [
                                          Text(
                                            'Group Trip Balances ',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppPalette.adapt(context, Color(0xFF1A1D1F), AppColorRole.text),
                                            ),
                                          ),
                                          Text(
                                            'Auto-Synced',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppPalette.adapt(context, Color(0xFF546B30), AppColorRole.accent),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Wrap(
                                        children: [
                                          Text(
                                            '100% Free split calculator',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: AppPalette.adapt(
                                                context,
                                                Color(0xFF64748B),
                                                AppColorRole.muted,
                                              ),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Container(
                                            width: 14,
                                            height: 14,
                                            decoration: const BoxDecoration(
                                              color: _cheqGreen,
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.check,
                                              size: 10,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF89A264),
                                        Color(0xFFC6D99B),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.08,
                                        ),
                                        blurRadius: 4,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '0%',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11,
                                          height: 1.0,
                                        ),
                                      ),
                                      Text(
                                        'FEES',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 8,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Quick Settle via UPI Row
                          InkWell(
                            onTap: onSettleUpTap,
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: AppPalette.adapt(
                                  context,
                                  Colors.white,
                                  AppColorRole.surface,
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppPalette.adapt(
                                    context,
                                    const Color(0xFFF1F5F9),
                                    AppColorRole.subtle,
                                  ),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: AppPalette.adapt(
                                        context,
                                        const Color(0xFFEDF1D9),
                                        AppColorRole.subtle,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: const Color(0xFFD3D9AC),
                                      ),
                                    ),
                                    child:  Icon(
                                      Icons.qr_code_2_rounded,
                                      color: AppPalette.adapt(context, Color(0xFF546B30), AppColorRole.accent),
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                   Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Pay & Settle Direct via UPI',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: AppPalette.adapt(context, Color(0xFF1A1D1F), AppColorRole.text),
                                          ),
                                        ),
                                        SizedBox(height: 1),
                                        Text(
                                          'Instant settlement between group friends',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppPalette.adapt(context, Color(0xFF6F767E), AppColorRole.muted),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppPalette.adapt(
                                      context,
                                      Color(0xFF94A3B8),
                                      AppColorRole.muted,
                                    ),
                                    size: 22,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Trip Expenses Section Header
                           Text(
                            'Trip Expenses',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(context, Color(0xFF1A1D1F), AppColorRole.text),
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 3. Expenses List Feed (grouped by date)
                  if (expenses.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 40,
                          horizontal: 24,
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFFEDF1D9),
                                    AppColorRole.subtle,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.receipt_long_outlined,
                                  size: 30,
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.primary,
                                    AppColorRole.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                               Text(
                                'No expenses yet',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  color: AppPalette.adapt(context, Color(0xFF1A1D1F), AppColorRole.text),
                                ),
                              ),
                              const SizedBox(height: 4),
                               Text(
                                'Tap "+ Add Expense" to record your group spend',
                                style: TextStyle(fontSize: 12, color: AppPalette.adapt(context, Color(0xFF6F767E), AppColorRole.muted)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        0,
                        16,
                        Responsive.useWebRail(context) ? 32 : 90,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((
                          context,
                          groupIndex,
                        ) {
                          final dateKey = groupedExpenses.keys.elementAt(
                            groupIndex,
                          );
                          final items = groupedExpenses[dateKey] ?? [];

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Date Header Divider
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      dateKey,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppPalette.adapt(
                                          context,
                                          Color(0xFF94A3B8),
                                          AppColorRole.muted,
                                        ),
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Divider(
                                        color: AppPalette.adapt(
                                          context,
                                          Color(0xFFE2E8F0),
                                          AppColorRole.subtle,
                                        ),
                                        thickness: 1,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Date Expenses
                              ...items.map(
                                (exp) => _buildCheqExpenseCard(
                                  context,
                                  exp,
                                  memberMap,
                                  members,
                                  currentMember.id,
                                  sp,
                                ),
                              ),
                            ],
                          );
                        }, childCount: groupedExpenses.length),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ));
      },
    );
  }

  Widget _buildCheqExpenseCard(
    BuildContext context,
    SplitExpense expense,
    Map<String, String> memberMap,
    List<SplitMember> members,
    String currentUserId,
    SplitProvider sp,
  ) {
    final paidByName = memberMap[expense.paidByMemberId] ?? 'Member';
    final isPaidByMe = expense.paidByMemberId == currentUserId;
    final canEdit = sp.canManageExpense(expense);
    final fmt = NumberFormat('#,##0.00');

    final shares = sp.sharesForExpense(expense.groupId, expense.id).toList();
    final assigned = shares.fold<double>(0, (sum, share) => sum + share.shareAmount);
    final incomplete = (assigned - expense.totalAmount).abs() >= 0.005;
    final myShareAmount = shares.where((share) => share.memberId == currentUserId)
        .fold<double>(0, (sum, share) => sum + share.shareAmount);

    Color themeColor;
    final categoryIcon = CategoryIcons.get(expense.title);
    final lowerTitle = expense.title.toLowerCase();

    if (lowerTitle.contains('hotel') ||
        lowerTitle.contains('stay') ||
        lowerTitle.contains('resort') ||
        lowerTitle.contains('room')) {
      themeColor = const Color(0xFF4F46E5);
    } else if (lowerTitle.contains('cab') ||
        lowerTitle.contains('uber') ||
        lowerTitle.contains('ola') ||
        lowerTitle.contains('taxi') ||
        lowerTitle.contains('petrol')) {
      themeColor = const Color(0xFF677F40);
    } else if (lowerTitle.contains('food') ||
        lowerTitle.contains('dinner') ||
        lowerTitle.contains('lunch') ||
        lowerTitle.contains('cafe') ||
        lowerTitle.contains('restaurant')) {
      themeColor = const Color(0xFFA74D1B);
    } else if (lowerTitle.contains('shopping') ||
        lowerTitle.contains('mall') ||
        lowerTitle.contains('market')) {
      themeColor = const Color(0xFFEA580C);
    } else {
      themeColor = _cheqGreenDark;
    }

    return Dismissible(
      key: Key(expense.id),
      direction: canEdit ? DismissDirection.endToStart : DismissDirection.none,
      confirmDismiss: (_) async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder:
              (ctx) => AlertDialog(
                backgroundColor: AppPalette.adapt(
                  context,
                  Colors.white,
                  AppColorRole.surface,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: const Text('Delete Expense?'),
                content: Text(
                  'Are you sure you want to delete "${expense.title}"?',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF64748B),
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.adapt(
                        context,
                        const Color(0xFFA63832),
                        AppColorRole.danger,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text(
                      'Delete',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
        );
        if (confirmed == true && context.mounted) {
          try {
            await sp.deleteExpense(group.id, expense.id);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Could not delete this expense.')),
              );
            }
          }
        }
        return false;
      },
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Colors.red.shade600,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppPalette.adapt(
              context,
              const Color(0xFFF1F5F9),
              AppColorRole.subtle,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap:
                !canEdit
                    ? null
                    : () async {
                      await showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder:
                            (_) => AddSplitExpenseSheet(
                              groupId: group.id,
                              members: members,
                              expenseToEdit: expense,
                            ),
                      );
                    },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  // Category Icon
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: themeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: themeColor.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Center(
                      child: Icon(categoryIcon, color: themeColor, size: 22),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Title & Paid By
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          expense.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:  TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(context, Color(0xFF1A1D1F), AppColorRole.text),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Text(
                              'Paid by ',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF64748B),
                                  AppColorRole.muted,
                                ),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (isPaidByMe)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.adapt(
                                    context,
                                    const Color(0xFFEDF1D9),
                                    AppColorRole.subtle,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child:  Text(
                                  'You',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.adapt(context, Color(0xFF546B30), AppColorRole.accent),
                                  ),
                                ),
                              )
                            else
                              Text(
                                paidByName,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFF1E293B),
                                    AppColorRole.text,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (expense.receiptUrl != null &&
                            expense.receiptUrl!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap:
                                () => FullScreenReceiptViewer.show(
                                  context,
                                  imageUrl: expense.receiptUrl!,
                                  title: expense.title,
                                ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.08,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.receipt_long,
                                    size: 11,
                                    color: AppPalette.adapt(
                                      context,
                                      AppColors.primary,
                                      AppColorRole.accent,
                                    ),
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Bill Attached',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppPalette.adapt(
                                        context,
                                        AppColors.primary,
                                        AppColorRole.accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Amount & Share Pill
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '₹${fmt.format(expense.totalAmount)}',
                        style:  TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.adapt(context, Color(0xFF1A1D1F), AppColorRole.text),
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (incomplete)
                        const Text('Split incomplete')
                      else if (isPaidByMe)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFEDF1D9),
                              AppColorRole.subtle,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'You are owed: ₹${fmt.format(assigned - myShareAmount)}',
                            style:  TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(context, Color(0xFF546B30), AppColorRole.accent),
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFFDF2F2),
                              AppColorRole.subtle,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'You owe: ₹${fmt.format(myShareAmount)}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFFDC2626),
                                AppColorRole.danger,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatExpenseDateHeader(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final itemDate = DateTime(date.year, date.month, date.day);

    if (itemDate == today) {
      return 'Today, ${DateFormat('d MMM').format(date)}';
    } else if (itemDate == yesterday) {
      return 'Yesterday, ${DateFormat('d MMM').format(date)}';
    } else {
      return DateFormat('d MMM yyyy').format(date);
    }
  }
}
