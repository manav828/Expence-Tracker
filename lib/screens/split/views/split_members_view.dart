import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../../../services/split_invites.dart';
import '../../../core/utils/responsive.dart';
import '../../../widgets/common/responsive_layout.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../models/split_models.dart';
import '../../../providers/split_provider.dart';
import '../../../services/auth_service.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/theme/app_colors.dart';

/// Screen 3: CheQ Style Trip Members & Combined Settlement Groups View.
/// Pixel-accurate implementation matching `screen\split\member\code.html`.
class SplitMembersView extends StatefulWidget {
  final SplitGroup group;
  final VoidCallback onBackTap;
  final VoidCallback onSettingsTap;
  final VoidCallback onAddMemberTap;
  final VoidCallback onShareInviteTap;
  final void Function(SplitSettlementGroup? existing) onCombineGroupTap;
  final void Function(SplitExpenseGroup? existing) onExpenseGroupTap;

  const SplitMembersView({
    super.key,
    required this.group,
    required this.onBackTap,
    required this.onSettingsTap,
    required this.onAddMemberTap,
    required this.onShareInviteTap,
    required this.onCombineGroupTap,
    required this.onExpenseGroupTap,
  });

  @override
  State<SplitMembersView> createState() => _SplitMembersViewState();
}

class _SplitMembersViewState extends State<SplitMembersView> {
  int _selectedFilterIndex = 0; // 0: All Members, 1: Combined
  final Set<String> _collapsedGroupIds = {};
  bool _isSearching = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  static const _primaryGreen = AppColors.primary;
  static const _primaryDark = Color(0xFF526323);
  static const _surfaceLow = Color(0xFFF2F4F6);
  static const _brandDark = Color(0xFF13353B);

  Future<void> _showGroupQrModal(BuildContext context) async {
    final code = await SplitInvite.shareCode(widget.group.id, widget.group.inviteCode);
    if (!context.mounted) return;
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Center(
              child: Text(
                widget.group.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 200,
                  padding: const EdgeInsets.symmetric(
                    vertical: 24,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      const Color(0xFFF8FAFC),
                      AppColorRole.subtle,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFFE2E8F0),
                        AppColorRole.subtle,
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            Colors.white,
                            AppColorRole.surface,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child:  Icon(
                          Icons.qr_code_2_rounded,
                          size: 84,
                          color: AppPalette.adapt(context, Color(0xFF13353B), AppColorRole.text),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'GROUP INVITE CODE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF94A3B8),
                            AppColorRole.muted,
                          ),
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            const Color(0xFFF1F3E1),
                            AppColorRole.subtle,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFD3D9AC)),
                        ),
                        child: Text(
                          code,
                          style:  TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                            letterSpacing: 2,
                            color: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Share this code or link with friends to let them join this group.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF64748B),
                      AppColorRole.muted,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryGreen,
                  foregroundColor: Colors.white,
                  iconColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.onShareInviteTap();
                },
                icon: const Icon(Icons.share, size: 16, color: Colors.white),
                label: const Text(
                  'Share Link',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
    );
  }

  void _showEditMemberDialog(
    BuildContext context,
    SplitMember member,
    SplitProvider sp,
  ) {
    final ctrl = TextEditingController(text: member.name);
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'Edit Member Name',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Member Name',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryGreen,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () async {
                  final newName = ctrl.text.trim();
                  if (newName.isNotEmpty) {
                    await sp.updateMemberName(
                      widget.group.id,
                      member.id,
                      newName,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                },
                child: const Text(
                  'Save',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
    );
  }

  void _confirmDeleteMember(
    BuildContext context,
    SplitMember member,
    SplitProvider sp,
  ) {
    final expenses = sp.getExpensesForGroup(widget.group.id);
    final isPayer = expenses.any((e) => e.paidByMemberId == member.id);

    if (isPayer) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${member.name} has recorded expenses and cannot be removed.',
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text('Remove ${member.name}?'),
            content: const Text(
              'Are you sure you want to remove this member from the group?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () async {
                  await sp.removeMember(widget.group.id, member.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text(
                  'Remove',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SplitProvider>(
      builder: (context, sp, _) {
        final members = sp.getMembersForGroup(widget.group.id);
        final expenseGroups = sp.getExpenseGroupsForGroup(widget.group.id);
        final settlementGroups = sp.getSettlementGroupsForGroup(
          widget.group.id,
        );
        final memberMap = {for (final m in members) m.id: m};

        String? currentUid;
        try {
          currentUid = Supabase.instance.client.auth.currentUser?.id;
        } catch (_) {}
        final currentMemberName =
            sp.currentMemberName ?? AuthService.instance.userDisplayName;
        final placeholders =
            members.where((member) => member.userId == null).toList();
        final guests =
            members
                .where(
                  (member) =>
                      member.userId != null &&
                      member.userId != widget.group.userId,
                )
                .toList();
        final canLinkAccount =
            sp.ownsGroup(widget.group) &&
            placeholders.isNotEmpty &&
            guests.isNotEmpty;

        // Unified display groups
        final List<_MemberDisplayGroup> displayGroups = [];
        final Set<String> processedGroupIds = {};

        for (final sg in settlementGroups) {
          if (processedGroupIds.add(sg.id)) {
            displayGroups.add(
              _MemberDisplayGroup(
                id: sg.id,
                name: sg.name,
                memberIds: sg.memberIds,
                isSettlement: true,
                settlementGroup: sg,
              ),
            );
          }
        }

        for (final eg in expenseGroups) {
          final existingGroupIdx = displayGroups.indexWhere(
            (g) => g.name.toLowerCase().trim() == eg.name.toLowerCase().trim(),
          );
          if (existingGroupIdx != -1) {
            final existing = displayGroups[existingGroupIdx];
            final mergedMemberIds =
                {...existing.memberIds, ...eg.memberIds}.toList();
            displayGroups[existingGroupIdx] = _MemberDisplayGroup(
              id: existing.id,
              name: existing.name,
              memberIds: mergedMemberIds,
              isSettlement: existing.isSettlement,
              settlementGroup: existing.settlementGroup,
              expenseGroup: eg,
            );
          } else if (processedGroupIds.add(eg.id)) {
            displayGroups.add(
              _MemberDisplayGroup(
                id: eg.id,
                name: eg.name,
                memberIds: eg.memberIds,
                isSettlement: false,
                expenseGroup: eg,
              ),
            );
          }
        }

        // Collect ALL grouped member IDs and names across all groups (settlement + expense)
        final Set<String> allGroupedMemberIds = {};
        final Set<String> allGroupedMemberNames = {};

        void registerGroupedMember(String identifier) {
          final trimmed = identifier.trim().toLowerCase();
          if (trimmed.isEmpty) return;
          allGroupedMemberIds.add(identifier);
          allGroupedMemberNames.add(trimmed);
          final mById = memberMap[identifier];
          if (mById != null) {
            allGroupedMemberIds.add(mById.id);
            allGroupedMemberNames.add(mById.name.trim().toLowerCase());
            if (mById.userId != null) allGroupedMemberIds.add(mById.userId!);
          }
          final mByName = members.cast<SplitMember?>().firstWhere(
            (m) => m?.name.trim().toLowerCase() == trimmed,
            orElse: () => null,
          );
          if (mByName != null) {
            allGroupedMemberIds.add(mByName.id);
            allGroupedMemberNames.add(mByName.name.trim().toLowerCase());
            if (mByName.userId != null)
              allGroupedMemberIds.add(mByName.userId!);
          }
        }

        for (final g in displayGroups) {
          for (final mid in g.memberIds) {
            registerGroupedMember(mid);
          }
        }
        for (final sg in settlementGroups) {
          for (final mid in sg.memberIds) {
            registerGroupedMember(mid);
          }
        }
        for (final eg in expenseGroups) {
          for (final mid in eg.memberIds) {
            registerGroupedMember(mid);
          }
        }

        final ungroupedMembers =
            members.where((m) {
              final idMatch =
                  allGroupedMemberIds.contains(m.id) ||
                  (m.userId != null && allGroupedMemberIds.contains(m.userId));
              final nameMatch = allGroupedMemberNames.contains(
                m.name.trim().toLowerCase(),
              );
              return !idMatch && !nameMatch;
            }).toList();

        // Filtering by query
        final filteredUngrouped =
            _searchQuery.isEmpty
                ? ungroupedMembers
                : ungroupedMembers
                    .where(
                      (m) => m.name.toLowerCase().contains(
                        _searchQuery.toLowerCase(),
                      ),
                    )
                    .toList();

        final filteredDisplayGroups =
            _searchQuery.isEmpty
                ? displayGroups
                : displayGroups.where((g) {
                  final matchGroup = g.name.toLowerCase().contains(
                    _searchQuery.toLowerCase(),
                  );
                  final matchMembers = g.memberIds.any((mid) {
                    final name = memberMap[mid]?.name ?? '';
                    return name.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    );
                  });
                  return matchGroup || matchMembers;
                }).toList();

        return Walkthrough('split.members.$_selectedFilterIndex', child: Scaffold(
          backgroundColor: AppPalette.adapt(
            context,
            const Color(0xFFF8F9FC),
            AppColorRole.subtle,
          ),
          body: Stack(
            children: [
              CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // 1. Sticky Top App Bar
                  SliverAppBar(
                    pinned: true,
                    backgroundColor: AppPalette.adapt(
                      context,
                      Colors.white,
                      AppColorRole.surface,
                    ).withValues(alpha: 0.95),
                    elevation: 0,
                    leading: IconButton(
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF191C1E),
                          AppColorRole.text,
                        ),
                      ),
                      onPressed: widget.onBackTap,
                    ),
                    centerTitle: true,
                    title:
                        _isSearching
                            ? TextField(
                              controller: _searchCtrl,
                              autofocus: true,
                              decoration: const InputDecoration(
                                hintText: 'Search members or groups...',
                                border: InputBorder.none,
                              ),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                              onChanged:
                                  (val) => setState(() => _searchQuery = val),
                            )
                            : Column(
                              children: [
                                Text(
                                  'Members',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.adapt(
                                      context,
                                      Color(0xFF191C1E),
                                      AppColorRole.text,
                                    ),
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                Text(
                                  widget.group.name,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppPalette.adapt(
                                      context,
                                      Color(0xFF64748B),
                                      AppColorRole.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    actions: [
                      IconButton(
                        icon: Icon(
                          _isSearching
                              ? Icons.close_rounded
                              : Icons.search_rounded,
                          color: AppPalette.adapt(
                            context,
                            const Color(0xFF191C1E),
                            AppColorRole.text,
                          ),
                        ),
                        onPressed: () {
                          setState(() {
                            if (_isSearching) {
                              _isSearching = false;
                              _searchCtrl.clear();
                              _searchQuery = '';
                            } else {
                              _isSearching = true;
                            }
                          });
                        },
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.settings_outlined,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF191C1E),
                            AppColorRole.text,
                          ),
                        ),
                        onPressed: widget.onSettingsTap,
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),

                  // 2. Content Area
                  SliverPadding(
                    padding: Responsive.pagePadding(
                      context,
                      bottomMobile: 110,
                      bottomWeb: 90,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        ResponsiveCenter(
                          maxWidth: 1080,
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // A. CheQ Style Compact Trip Overview Card
                              TourTip(1, 'Group members', 'Check who is taking part and add people to the group.', child: _buildTripOverviewCard(context)),
                              const SizedBox(height: 12),

                              // B. Minimal Filter Chips & Invite Action
                              _buildFilterChipsRow(
                                totalMembers: members.length,
                                totalCombined: displayGroups.length,
                              ),
                              const SizedBox(height: 12),

                              // C. Smart Split Promo Banner ("Travel Together, Settle Easy")
                              _buildSmartSplitPromoBanner(context),
                              const SizedBox(height: 14),

                              // D. Section Title + Explicit Combine Action
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'ALL MEMBERS & GROUPS',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppPalette.adapt(
                                        context,
                                        Color(0xFF64748B),
                                        AppColorRole.muted,
                                      ),
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      backgroundColor: AppPalette.adapt(
                                        context,
                                        const Color(0xFFF1F3E1),
                                        AppColorRole.subtle,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    onPressed:
                                        () => widget.onCombineGroupTap(null),
                                    icon: const Icon(
                                      Icons.call_merge_rounded,
                                      size: 14,
                                    ),
                                    label: const Text(
                                      'Combine',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),

                              if (canLinkAccount)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed:
                                        () => _showLinkAccountDialog(
                                          context,
                                          sp,
                                          placeholders,
                                          guests,
                                        ),
                                    icon: const Icon(Icons.link),
                                    label: const Text(
                                      'Link guest to placeholder',
                                    ),
                                  ),
                                ),

                              // E. Individual Members List
                              if (_selectedFilterIndex != 1) ...[
                                ...filteredUngrouped.map((member) {
                                  final isCreator =
                                      (widget.group.userId != null &&
                                          currentUid != null &&
                                          widget.group.userId == currentUid &&
                                          member.name.toLowerCase() ==
                                              currentMemberName
                                                  .toLowerCase()) ||
                                      (member.name.trim().toLowerCase() ==
                                          widget.group.createdBy
                                              .trim()
                                              .toLowerCase());
                                  return _buildIndividualMemberCard(
                                    context,
                                    member: member,
                                    isCreator: isCreator,
                                    sp: sp,
                                  );
                                }),
                              ],
                              // F. Combined Units (Families / Couples)
                              if (_selectedFilterIndex != 0 ||
                                  filteredDisplayGroups.isNotEmpty) ...[
                                ...filteredDisplayGroups.map((group) {
                                  final isCollapsed = _collapsedGroupIds
                                      .contains(group.id);
                                  return _buildDisplayGroupCard(
                                    context,
                                    group: group,
                                    memberMap: memberMap,
                                    isCollapsed: isCollapsed,
                                    sp: sp,
                                  );
                                }),
                              ],
                            ],
                          ),
                        ),
                      ]),
                    ),
                  ),
                ],
              ),

              // Floating Sticky "+ Add Member" Button (CheQ Style Signature Action)
              Positioned(
                right: Responsive.useWebRail(context) ? 28 : 16,
                bottom: Responsive.useWebRail(context) ? 24 : 86,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryGreen,
                    foregroundColor: Colors.white,
                    iconColor: Colors.white,
                    elevation: 6,
                    shadowColor: _primaryGreen.withValues(alpha: 0.4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  onPressed: widget.onAddMemberTap,
                  icon: const Icon(
                    Icons.person_add,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Add Member',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ));
      },
    );
  }

  Future<void> _showLinkAccountDialog(
    BuildContext context,
    SplitProvider sp,
    List<SplitMember> placeholders,
    List<SplitMember> guests,
  ) async {
    String? placeholderId;
    String? guestId;
    String? error;
    var saving = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder:
          (dialogContext) => StatefulBuilder(
            builder:
                (dialogContext, setDialogState) => PopScope(
                  canPop: !saving,
                  child: AlertDialog(
                    title: const Text('Link guest to placeholder'),
                    content: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'The guest will take over the placeholder’s expenses, '
                            'settlements, and household membership.',
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            decoration: const InputDecoration(
                              labelText: 'Placeholder',
                            ),
                            isExpanded: true,
                            items: [
                              for (final member in placeholders)
                                DropdownMenuItem(
                                  value: member.id,
                                  child: Text(member.name),
                                ),
                            ],
                            onChanged:
                                saving
                                    ? null
                                    : (id) => setDialogState(
                                      () => placeholderId = id,
                                    ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            decoration: const InputDecoration(
                              labelText: 'Joined guest',
                            ),
                            isExpanded: true,
                            items: [
                              for (final member in guests)
                                DropdownMenuItem(
                                  value: member.id,
                                  child: Text(member.name),
                                ),
                            ],
                            onChanged:
                                saving
                                    ? null
                                    : (id) =>
                                        setDialogState(() => guestId = id),
                          ),
                          if (error != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              error!,
                              style: TextStyle(
                                color:
                                    Theme.of(dialogContext).colorScheme.error,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed:
                            saving ? null : () => Navigator.pop(dialogContext),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed:
                            saving || placeholderId == null || guestId == null
                                ? null
                                : () async {
                                  setDialogState(() {
                                    saving = true;
                                    error = null;
                                  });
                                  try {
                                    await sp.assignPlaceholder(
                                      groupId: widget.group.id,
                                      placeholderId: placeholderId!,
                                      joinedMemberId: guestId!,
                                    );
                                    if (dialogContext.mounted)
                                      Navigator.pop(dialogContext);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Guest linked to placeholder',
                                          ),
                                        ),
                                      );
                                    }
                                  } catch (exception) {
                                    if (dialogContext.mounted) {
                                      setDialogState(() {
                                        saving = false;
                                        error = ErrorHandler.getUserMessage(
                                          exception,
                                        );
                                      });
                                    }
                                  }
                                },
                        child: Text(saving ? 'Linking…' : 'Link account'),
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // A. TRIP OVERVIEW CARD
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildTripOverviewCard(BuildContext context) {
    final dateStr = DateFormat('d MMM').format(widget.group.createdAt);

    return Container(
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            const Color(0xFFE2E8F0),
            AppColorRole.subtle,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          children: [
            // Keep the decorative wash on the same surface as the theme.
            Positioned.fill(
              child: Container(
                key: const ValueKey('split-member-overview-background'),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: AppPalette.of(context).isDark
                        ? [AppPalette.of(context).surface, AppPalette.of(context).surface, const Color(0xFF394621)]
                        : [Colors.white, const Color(0xFFF6FDF9), const Color(0xFFEFF0D8)],
                    stops: [0.35, 0.68, 1.0],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                ),
              ),
            ),

            // Subtle decorative mint arc & landmark silhouette on the right
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 155,
              child: CustomPaint(painter: _TripCardDecorPainter()),
            ),

            // Card foreground content
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top row: Circular mint airplane icon + Group Name + Created Date & Active
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFEFF0D8),
                            AppColorRole.accentFill,
                          ),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Transform.rotate(
                          angle: 0.785398,
                          child:  Icon(
                            Icons.flight_rounded,
                            color: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
                            size: 24,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.group.name,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF191C1E),
                                  AppColorRole.text,
                                ),
                                letterSpacing: -0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 13,
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFF64748B),
                                    AppColorRole.muted,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'Created on $dateStr • Active',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: AppPalette.adapt(
                                        context,
                                        Color(0xFF64748B),
                                        AppColorRole.muted,
                                      ),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Action Buttons: Add Member & Group QR only
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryGreen,
                            foregroundColor: Colors.white,
                            iconColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: widget.onAddMemberTap,
                          icon: const Icon(
                            Icons.person_add_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'Add Member',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppPalette.adapt(
                            context,
                            Colors.white,
                            AppColorRole.surface,
                          ).withValues(alpha: 0.92),
                          foregroundColor: AppPalette.adapt(
                            context,
                            const Color(0xFF334155),
                            AppColorRole.secondaryText,
                          ),
                          side: BorderSide(
                            color: AppPalette.adapt(
                              context,
                              Color(0xFFE2E8F0),
                              AppColorRole.border,
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => _showGroupQrModal(context),
                        icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                        label: const Text(
                          'Group QR',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // B. MINIMAL FILTER CHIPS ROW
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildFilterChipsRow({
    required int totalMembers,
    required int totalCombined,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TourTip(2, _selectedFilterIndex == 0 ? 'All members' : 'Combined balances',
          _selectedFilterIndex == 0 ? 'View people individually or switch to Combined to see grouped balances.' : 'Use a combined group when people want to settle their shares together.', child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: AppPalette.adapt(context, Color(0xFFF2F4F6), AppColorRole.subtle),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              _buildFilterTab(0, 'All Members ($totalMembers)'),
              _buildFilterTab(1, 'Combined ($totalCombined)'),
            ],
          ),
        )),
        TourTip(3, 'Share an invitation', 'Send the group invitation so another person can join.', child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppPalette.adapt(
              context,
              const Color(0xFFF1F3E1),
              AppColorRole.subtle,
            ),
            foregroundColor: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: widget.onShareInviteTap,
          icon: const Icon(Icons.person_add_outlined, size: 15),
          label: const Text(
            'Invite',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        )),
      ],
    );
  }

  Widget _buildFilterTab(int index, String label) {
    final isSelected = _selectedFilterIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilterIndex = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color:
              isSelected
                  ? AppPalette.adapt(
                    context,
                    Colors.white,
                    AppColorRole.surface,
                  )
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow:
              isSelected
                  ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                  : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            color:
                isSelected
                    ? AppPalette.adapt(
                      context,
                      const Color(0xFF1E293B),
                      AppColorRole.text,
                    )
                    : AppPalette.adapt(
                      context,
                      const Color(0xFF64748B),
                      AppColorRole.muted,
                    ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // C. SMART SPLIT CARD WITH EXPLICIT COMBINE BUTTON
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildSmartSplitPromoBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppPalette.adapt(context, Color(0xFFEAF7EE), AppColorRole.subtle),
            AppPalette.adapt(context, Color(0xFFEFF0D8), AppColorRole.subtle),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            const Color(0xFFEFF0D8),
            AppColorRole.outline,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child:  Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.hub_rounded,
                            size: 12,
                            color: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Smart Split',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Travel Together, Settle Easy',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF191C1E),
                          AppColorRole.text,
                        ),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Combine family members into a single unit for simplified settlements.',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF475569),
                          AppColorRole.secondaryText,
                        ),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'screen/split/member/illustration.png',
                  width: 76,
                  height: 76,
                  fit: BoxFit.contain,
                  errorBuilder:
                      (context, error, stackTrace) => Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                        ),
                        child:  Icon(
                          Icons.diversity_3_rounded,
                          color: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
                          size: 30,
                        ),
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryDark,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => widget.onCombineGroupTap(null),
              icon: const Icon(Icons.call_merge_rounded, size: 17),
              label: const Text(
                'Combine Members',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // E. DISPLAY GROUP CARD (Families / Couples)
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildDisplayGroupCard(
    BuildContext context, {
    required _MemberDisplayGroup group,
    required Map<String, SplitMember> memberMap,
    required bool isCollapsed,
    required SplitProvider sp,
  }) {
    // Self-healing: if memberMap does not contain memberId, fallback to a stub with ID as name or fallback
    final groupMembers =
        group.memberIds.map((mid) {
          return memberMap[mid] ??
              SplitMember(
                id: mid,
                groupId: widget.group.id,
                name: mid,
                joinedAt: DateTime.now(),
              );
        }).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            const Color(0xFFE2E8F0),
            AppColorRole.subtle,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              setState(() {
                if (isCollapsed) {
                  _collapsedGroupIds.remove(group.id);
                } else {
                  _collapsedGroupIds.add(group.id);
                }
              });
            },
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            const Color(0xFFF1F3E1),
                            AppColorRole.subtle,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          group.isSettlement
                              ? Icons.diversity_3_rounded
                              : Icons.group_rounded,
                          color: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                group.name,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFF1E293B),
                                    AppColorRole.text,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.adapt(
                                    context,
                                    const Color(0xFFF1F5F9),
                                    AppColorRole.subtle,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '(${group.memberIds.length})',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.adapt(
                                      context,
                                      Color(0xFF475569),
                                      AppColorRole.secondaryText,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            group.isSettlement
                                ? 'Family settlement group'
                                : 'Couple unit / sub-group',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF64748B),
                                AppColorRole.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      PopupMenuButton<String>(
                        icon: Icon(
                          Icons.more_vert_rounded,
                          size: 18,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF64748B),
                            AppColorRole.muted,
                          ),
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onSelected: (val) async {
                          if (val == 'edit') {
                            if (group.isSettlement) {
                              widget.onCombineGroupTap(group.settlementGroup);
                            } else {
                              widget.onExpenseGroupTap(group.expenseGroup);
                            }
                          } else if (val == 'delete') {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder:
                                  (ctx) => AlertDialog(
                                    title: Text('Disband "${group.name}"?'),
                                    content: const Text(
                                      'Members will become individual settlement units.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed:
                                            () => Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red,
                                        ),
                                        onPressed:
                                            () => Navigator.pop(ctx, true),
                                        child: const Text(
                                          'Disband',
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  ),
                            );
                            if (confirm == true) {
                              if (group.isSettlement) {
                                await sp.deleteSettlementGroup(
                                  settlementGroupId: group.id,
                                  groupId: widget.group.id,
                                );
                              } else {
                                await sp.deleteExpenseGroup(
                                  expenseGroupId: group.id,
                                  groupId: widget.group.id,
                                );
                              }
                            }
                          }
                        },
                        itemBuilder:
                            (ctx) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit_outlined, size: 16),
                                    SizedBox(width: 8),
                                    Text('Edit Members'),
                                  ],
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.delete_outline,
                                      size: 16,
                                      color: Colors.red,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Disband Group',
                                      style: TextStyle(color: Colors.red),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        isCollapsed
                            ? Icons.expand_more_rounded
                            : Icons.expand_less_rounded,
                        size: 20,
                        color: AppPalette.adapt(
                          context,
                          const Color(0xFF64748B),
                          AppColorRole.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Member Tree Breakdown (Always renders when not collapsed)
          if (!isCollapsed)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 6, 16, 12),
              decoration: BoxDecoration(
                color: AppPalette.adapt(
                  context,
                  Color(0xFFF8FAFC),
                  AppColorRole.subtle,
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(18),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(
                    height: 1,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFFE2E8F0),
                      AppColorRole.subtle,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...groupMembers.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final m = entry.value;
                    final isPrimary = idx == 0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.subdirectory_arrow_right_rounded,
                                size: 14,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF94A3B8),
                                  AppColorRole.muted,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                m.name,
                                style: TextStyle(
                                  fontSize: 12,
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
                          Text(
                            isPrimary ? 'Primary Member' : 'Member',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color:
                                  isPrimary
                                      ? AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent)
                                      : AppPalette.adapt(
                                        context,
                                        const Color(0xFF94A3B8),
                                        AppColorRole.muted,
                                      ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // F. INDIVIDUAL MEMBER CARD
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildIndividualMemberCard(
    BuildContext context, {
    required SplitMember member,
    required bool isCreator,
    required SplitProvider sp,
  }) {
    final initial =
        member.name.trim().isNotEmpty
            ? member.name.trim()[0].toUpperCase()
            : '?';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            const Color(0xFFE2E8F0),
            AppColorRole.subtle,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor:
                        isCreator
                            ? AppPalette.adapt(
                              context,
                              const Color(0xFFF1F3E1),
                              AppColorRole.subtle,
                            )
                            : AppPalette.adapt(
                              context,
                              const Color(0xFFF1F5F9),
                              AppColorRole.subtle,
                            ),
                    child: Text(
                      initial,
                      style: TextStyle(
                        color:
                            isCreator
                                ? AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent)
                                : AppPalette.adapt(
                                  context,
                                  const Color(0xFF475569),
                                  AppColorRole.secondaryText,
                                ),
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (isCreator)
                    Positioned(
                      bottom: -2,
                      right: -2,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: const BoxDecoration(
                          color: _primaryGreen,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.star_rounded,
                          size: 10,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        member.name,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF191C1E),
                            AppColorRole.text,
                          ),
                        ),
                      ),
                      if (isCreator) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFF1F5F9),
                              AppColorRole.subtle,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Creator',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF64748B),
                                AppColorRole.muted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isCreator ? 'Group Admin • Active' : 'Individual Member',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF94A3B8),
                        AppColorRole.muted,
                      ),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFF1F3E1),
                    AppColorRole.subtle,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child:  Text(
                  'Active',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(context, Color(0xFF526323), AppColorRole.accent),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFF94A3B8),
                    AppColorRole.muted,
                  ),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onSelected: (val) {
                  if (val == 'edit') {
                    _showEditMemberDialog(context, member, sp);
                  } else if (val == 'delete') {
                    _confirmDeleteMember(context, member, sp);
                  }
                },
                itemBuilder:
                    (ctx) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 16),
                            SizedBox(width: 8),
                            Text('Edit Name'),
                          ],
                        ),
                      ),
                      if (!isCreator)
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: Colors.red,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Remove Member',
                                style: TextStyle(color: Colors.red),
                              ),
                            ],
                          ),
                        ),
                    ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MemberDisplayGroup {
  final String id;
  final String name;
  final List<String> memberIds;
  final bool isSettlement;
  final SplitSettlementGroup? settlementGroup;
  final SplitExpenseGroup? expenseGroup;

  _MemberDisplayGroup({
    required this.id,
    required this.name,
    required this.memberIds,
    required this.isSettlement,
    this.settlementGroup,
    this.expenseGroup,
  });
}

class _TripCardDecorPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft pastel circle glow on the right
    final circlePaint =
        Paint()
          ..color = const Color(0xFFC6D99B).withValues(alpha: 0.22)
          ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w * 0.88, h * 0.45), h * 0.85, circlePaint);

    // Subtle temple/landmark shikhara silhouette in soft mint gradient
    final spirePaint =
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              const Color(0xFF89A264).withValues(alpha: 0.36),
              const Color(0xFFC6D99B).withValues(alpha: 0.16),
            ],
          ).createShader(Rect.fromLTWH(0, 0, w, h))
          ..style = PaintingStyle.fill;

    final secondaryPaint =
        Paint()
          ..color = const Color(0xFFC6D99B).withValues(alpha: 0.18)
          ..style = PaintingStyle.fill;

    // Secondary smaller left spire
    final leftSpire =
        Path()
          ..moveTo(w * 0.36, h)
          ..lineTo(w * 0.36, h * 0.72)
          ..quadraticBezierTo(w * 0.42, h * 0.56, w * 0.46, h * 0.44)
          ..lineTo(w * 0.46, h * 0.38)
          ..lineTo(w * 0.475, h * 0.44)
          ..quadraticBezierTo(w * 0.52, h * 0.56, w * 0.57, h * 0.72)
          ..lineTo(w * 0.57, h)
          ..close();
    canvas.drawPath(leftSpire, secondaryPaint);

    // Soft distant dome at far-left edge of illustration
    final lowDome =
        Path()
          ..moveTo(w * 0.14, h)
          ..quadraticBezierTo(w * 0.26, h * 0.74, w * 0.38, h)
          ..close();
    canvas.drawPath(lowDome, secondaryPaint);

    // Main prominent spire on the right
    final mainSpire =
        Path()
          ..moveTo(w * 0.56, h)
          ..lineTo(w * 0.56, h * 0.68)
          ..lineTo(w * 0.60, h * 0.65)
          ..quadraticBezierTo(w * 0.66, h * 0.34, w * 0.75, h * 0.14)
          ..lineTo(w * 0.75, h * 0.06)
          ..lineTo(w * 0.768, h * 0.06)
          ..lineTo(w * 0.768, h * 0.14)
          ..quadraticBezierTo(w * 0.86, h * 0.34, w * 0.92, h * 0.65)
          ..lineTo(w * 0.96, h * 0.68)
          ..lineTo(w * 0.96, h)
          ..close();
    canvas.drawPath(mainSpire, spirePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
