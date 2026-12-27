import 'package:expense_tracker/services/usage_metrics.dart';
import '../../services/split_invites.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../../core/utils/responsive.dart';
import '../../widgets/common/responsive_layout.dart';
import 'package:provider/provider.dart';
import '../../providers/split_provider.dart';
import '../../services/auth_service.dart';
import '../../core/errors/error_handler.dart';
import 'split_group_detail_screen.dart';

class JoinGroupScreen extends StatefulWidget {
  final String? prefilledCode;
  final SplitInvite? preview;
  const JoinGroupScreen({super.key, this.prefilledCode, this.preview});
  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  late final TextEditingController _codeCtrl;
  final _nameCtrl = TextEditingController();
  bool _isLoading = false;
  SplitInvite? _invite;
  String? _problem;
  bool _checking = false;
  int _request = 0;

  Future<void> _preview(String input) async {
    final code = input.trim().toUpperCase();
    final request = ++_request;
    setState(() {
      _invite = null;
      _problem = null;
      _checking = SplitInvite.valid.hasMatch(code);
      if (!_checking && code.isNotEmpty) {
        _problem = 'Enter all 8 letters or numbers from the invite.';
      }
    });
    if (!_checking) return;
    try {
      final result = await SplitInvite.preview(
        code,
      ).timeout(const Duration(seconds: 10));
      if (!mounted || request != _request) return;
      setState(() {
        _checking = false;
        _invite = result;
        if (result == null) _problem = 'Invite not found. Ask for a new code.';
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _checking = false;
        _problem =
            'Could not verify this invite. Check your connection and try again.';
      });
    }
  }

  static const _secondaryColor = Color(0xFF426F8C);

  @override
  void initState() {
    super.initState();
    _invite = widget.preview;
    _codeCtrl = TextEditingController(text: widget.prefilledCode ?? '');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_invite == null && _codeCtrl.text.isNotEmpty) {
        _preview(_codeCtrl.text);
      }
      final name = context.read<SplitProvider>().currentMemberName;
      if (name != null && name.trim().isNotEmpty) {
        _nameCtrl.text = name;
      } else {
        final authName = AuthService.instance.userDisplayName;
        if (authName.trim().isNotEmpty) {
          _nameCtrl.text = authName.trim();
        }
      }
    });
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _invite?.code;
    if (code == null || _isLoading) return;
    final name = _nameCtrl.text.trim();
    if (code.isEmpty || name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter invite code and your name')),
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      final sp = context.read<SplitProvider>();
      final group = await sp.joinGroupByInviteCode(code, name);
      if (group != null) UsageMetrics.record(UsageEvent.groupJoined);
      if (mounted) {
        if (group == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Group not found. Check the invite code.'),
              backgroundColor: Colors.red,
            ),
          );
        } else {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => SplitGroupDetailScreen(group: group),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorHandler.getUserMessage(e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Walkthrough(
      widget.prefilledCode == null ? 'split.join' : null,
      child: Scaffold(
        backgroundColor: AppPalette.adapt(
          context,
          const Color(0xFFFAF3EB),
          AppColorRole.background,
        ),
        appBar: AppBar(
          title: const Text(
            'Join Split Group',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          backgroundColor: AppPalette.adapt(
            context,
            Colors.white,
            AppColorRole.surface,
          ),
          foregroundColor: AppPalette.adapt(
            context,
            const Color(0xFF212510),
            AppColorRole.text,
          ),
          elevation: 0,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: const Color(0x0D000000)),
          ),
        ),
        body: SingleChildScrollView(
          padding: Responsive.pagePadding(
            context,
            bottomMobile: 40,
            bottomWeb: 40,
          ),
          child: ResponsiveCenter(
            maxWidth: 560,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF426F8C), Color(0xFF6289A1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.link, color: Colors.white, size: 32),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _invite?.name ??
                                  (_checking
                                      ? 'Checking invite…'
                                      : 'Got an invite code?'),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              _invite?.byline ??
                                  _problem ??
                                  (_checking
                                      ? 'Looking up the Split group'
                                      : 'Enter the 8-character code to see the group before joining.'),
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_problem != null &&
                    SplitInvite.valid.hasMatch(
                      _codeCtrl.text.trim().toUpperCase(),
                    ))
                  TextButton.icon(
                    onPressed: () => _preview(_codeCtrl.text),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Check again'),
                  ),
                const SizedBox(height: 24),
                Text(
                  'Invite Code',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TourTip(
                  1,
                  'Enter an invite code',
                  'Ask a group member for the code and enter it here.',
                  child: TextField(
                    controller: _codeCtrl,
                    enabled: !_isLoading,
                    onChanged: _preview,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 4,
                      fontSize: 20,
                    ),
                    decoration: InputDecoration(
                      hintText: 'e.g. A1B2C3D4',
                      hintStyle: const TextStyle(
                        fontWeight: FontWeight.normal,
                        letterSpacing: 2,
                        fontSize: 16,
                      ),
                      prefixIcon: Icon(
                        Icons.vpn_key_outlined,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF426F8C),
                          AppColorRole.secondary,
                        ),
                      ),
                      filled: true,
                      fillColor: AppPalette.adapt(
                        context,
                        Colors.white,
                        AppColorRole.surface,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFC9C3AB),
                            AppColorRole.border,
                          ),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFC9C3AB),
                            AppColorRole.border,
                          ),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF426F8C),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Your Name',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TourTip(
                  2,
                  'Your name',
                  'Use the name other group members know you by.',
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      hintText: 'How should the group see you?',
                      prefixIcon: Icon(
                        Icons.person_outline,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF426F8C),
                          AppColorRole.secondary,
                        ),
                      ),
                      filled: true,
                      fillColor: AppPalette.adapt(
                        context,
                        Colors.white,
                        AppColorRole.surface,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFC9C3AB),
                            AppColorRole.border,
                          ),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFC9C3AB),
                            AppColorRole.border,
                          ),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF426F8C),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: _isLoading || _invite == null ? null : _join,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _secondaryColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child:
                        _isLoading
                            ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : const Text(
                              'Join Group',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
