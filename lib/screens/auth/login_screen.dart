import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../services/family_invite_links.dart';
import '../../core/errors/error_handler.dart';
import '../../utils/session_manager.dart';
import '../../utils/web_history.dart';
import 'register_screen.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive.dart';
import '../../widgets/common/google_logo_icon.dart';
import '../../widgets/common/responsive_layout.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    syncBrowserUrl(showLogin: true);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignIn() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthService.instance.signInWithEmail(
        email: _emailController.text,
        password: _passwordController.text,
      );

      if (mounted) {
        await SessionManager.reloadAllProviders(context);
      }
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = ErrorHandler.getAuthMessage(e);
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthService.instance.signInWithGoogle();
      if (mounted) {
        await SessionManager.reloadAllProviders(context);
      }
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      }
    } catch (e) {
      final msg = ErrorHandler.getAuthMessage(e);
      if (mounted &&
          !msg.toLowerCase().contains('cancelled') &&
          !msg.toLowerCase().contains('canceled')) {
        setState(() {
          _errorMessage = msg;
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your email above to reset password.'),
        ),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    try {
      await AuthService.instance.resetPassword(email);
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Password reset instructions sent to $email'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isDesktop = Responsive.isDesktop(context);

    return Scaffold(
      backgroundColor: AppPalette.adapt(
        context,
        AppColors.background,
        AppColorRole.background,
      ),
      body: SafeArea(
        child: ResponsiveAuthFrame(
          headline: 'Welcome back to\nExpenCircle.',
          subtitle:
              'Keep track of monthly spending, shared bills, and recurring due dates across every device.',
          formChild: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment:
                  isDesktop
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
              children: [
                if (!isDesktop) ...[
                  // Top 3D Financial Illustration
                  SizedBox(
                    height: (screenHeight * 0.28).clamp(130.0, 220.0),
                    child: Center(
                      child: Image.asset(
                        'screen/reg_login_illus.png',
                        fit: BoxFit.contain,
                        errorBuilder:
                            (_, __, ___) => Icon(
                              Icons.account_balance_wallet_rounded,
                              size: 90,
                              color: AppPalette.adapt(
                                context,
                                AppColors.primary,
                                AppColorRole.accent,
                              ),
                            ),
                      ),
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Image.asset(
                        Theme.of(context).brightness == Brightness.dark
                            ? 'screen/logos/logo_dark.png'
                            : 'screen/logos/logo.png',
                        width: 36,
                        height: 36,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'ExpenCircle',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF212510),
                            AppColorRole.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'SMART EXPENSES FOR A BRIGHTER YOU',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ] else ...[
                  Text(
                    'Sign in to your account',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF212510),
                        AppColorRole.text,
                      ),
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Enter your email and password or continue with Google.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                ],

                if (_errorMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF43F5E).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFF43F5E).withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 18,
                          color: Color(0xFFF43F5E),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFF43F5E),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Email Input
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Email address',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF9CA3AF),
                    ),
                    prefixIcon: Icon(
                      Icons.mail_outline_rounded,
                      size: 20,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                    filled: true,
                    fillColor: AppPalette.adapt(
                      context,
                      Colors.white,
                      AppColorRole.surface,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFFE5E7EB),
                          AppColorRole.border,
                        ),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: Color(0xFFF43F5E)),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: Color(0xFFF43F5E),
                        width: 1.5,
                      ),
                    ),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty)
                      return 'Please enter your email address.';
                    if (!val.contains('@') || !val.contains('.'))
                      return 'Please enter a valid email address.';
                    return null;
                  },
                ),
                const SizedBox(height: 14),

                // Password Input
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Password',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF9CA3AF),
                    ),
                    prefixIcon: Icon(
                      Icons.lock_outline_rounded,
                      size: 20,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                        color: AppPalette.adapt(
                          context,
                          const Color(0xFF6D7A72),
                          AppColorRole.muted,
                        ),
                      ),
                      onPressed:
                          () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                    ),
                    filled: true,
                    fillColor: AppPalette.adapt(
                      context,
                      Colors.white,
                      AppColorRole.surface,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFFE5E7EB),
                          AppColorRole.border,
                        ),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: Color(0xFFF43F5E)),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: Color(0xFFF43F5E),
                        width: 1.5,
                      ),
                    ),
                  ),
                  validator: (val) {
                    if (val == null || val.isEmpty)
                      return 'Please enter your password.';
                    return null;
                  },
                ),

                // Forgot Password Action
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _handleForgotPassword,
                    child: Text(
                      'Forgot password?',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          AppColors.primary,
                          AppColorRole.accent,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Sign In Button
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 52),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    onPressed: _isLoading ? null : _handleSignIn,
                    child:
                        _isLoading
                            ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(child: Text(textAlign: TextAlign.center,
                                  'Sign In',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 18),
                              ],
                            ),
                  ),
                ),
                const SizedBox(height: 18),

                // OR Divider
                Row(
                  children: [
                    Expanded(
                      child: Divider(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFFE5E7EB),
                          AppColorRole.subtle,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Text(
                        'OR',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.adapt(
                            context,
                            Colors.grey.shade400,
                            AppColorRole.outline,
                          ),
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Divider(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFFE5E7EB),
                          AppColorRole.subtle,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Continue with Google Button
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 50),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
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
                      side: BorderSide(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFFE5E7EB),
                          AppColorRole.border,
                        ),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    onPressed: _isLoading ? null : _handleGoogleSignIn,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GoogleLogoIcon(size: 20),
                        SizedBox(width: 10),
                        Flexible(child: Text(textAlign: TextAlign.center,
                          'Continue with Google',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF212510),
                              AppColorRole.text,
                            ),
                          ),
                        )),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                ValueListenableBuilder(
                  valueListenable: FamilyInviteLinks.pending,
                  builder: (context, token, _) {
                    if (token == null) return const SizedBox.shrink();
                    return Column(
                      children: [
                        const Text('Sign in to request your Family seat.'),
                        if (kIsWeb)
                          TextButton(
                            onPressed:
                                () => launchUrl(
                                  Uri.parse('https://www.expencircle.com/'),
                                  mode: LaunchMode.externalApplication,
                                ),
                            child: const Text('Get the app'),
                          ),
                      ],
                    );
                  },
                ),
                // Sign Up Redirection Link
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Don’t have an account? ',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF6D7A72),
                            AppColorRole.muted,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const RegisterScreen(),
                            ),
                          );
                        },
                        child: Text(
                          'Sign Up',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
