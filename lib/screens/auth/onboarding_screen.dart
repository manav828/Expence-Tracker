import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import 'login_screen.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive.dart';
import '../../widgets/common/responsive_layout.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<_OnboardingItem> _pages = const [
    _OnboardingItem(
      imagePath: 'screen/onboarding_1_illustration.png',
      titlePrefix: 'Your Data.\n',
      titleHighlight: 'Your Control.',
      subtitle:
          'Choose whether to keep your expenses on this device or sync them online.',
    ),
    _OnboardingItem(
      imagePath: 'screen/onboarding_2_illus.png',
      titlePrefix: 'Auto-Log from\n',
      titleHighlight: 'Your SMS',
      subtitle:
          'We detect expenses from your bank messages. You review and approve them.',
    ),
    _OnboardingItem(
      imagePath: 'screen/onboarding_3_illust.png',
      titlePrefix: 'Split Expenses\n',
      titleHighlight: 'with Friends',
      subtitle:
          'Create groups, record shared expenses, see who owes whom, and settle up with one click.',
    ),
  ];

  Future<void> _handleFinish() async {
    await AuthService.instance.completeOnboarding();
    if (mounted) {
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
    }
  }

  void _handleNext() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOut,
      );
    } else {
      _handleFinish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = !Responsive.isCompact(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final illusHeight = (screenHeight * 0.38).clamp(180.0, 290.0);

    return Scaffold(
      backgroundColor: AppPalette.adapt(
        context,
        AppColors.background,
        AppColorRole.background,
      ),
      body: SafeArea(
        child: ResponsiveCenter(
          maxWidth: 860,
          child: Column(
            children: [
              // Top PageView with clickable arrow steppers on wider viewports
              Expanded(
                child: Row(
                  children: [
                    if (wide)
                      IconButton(
                        tooltip: 'Previous',
                        onPressed:
                            _currentPage > 0
                                ? () => _pageController.previousPage(
                                  duration: const Duration(milliseconds: 280),
                                  curve: Curves.easeInOut,
                                )
                                : null,
                        icon: const Icon(Icons.chevron_left_rounded, size: 32),
                      ),
                    Expanded(
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: _pages.length,
                        onPageChanged:
                            (idx) => setState(() => _currentPage = idx),
                        itemBuilder: (context, index) {
                          final item = _pages[index];
                          final subtitle =
                              index == 1 && kIsWeb
                                  ? 'Auto-detect bank SMS entries on Android, or try sample SMS messages right from Settings on Web.'
                                  : item.subtitle;
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: LayoutBuilder(builder: (context, box) =>
                              SingleChildScrollView(child: ConstrainedBox(
                                constraints: BoxConstraints(minHeight: box.maxHeight),
                                child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: illusHeight,
                                  child: Center(
                                    child: Image.asset(
                                      item.imagePath,
                                      fit: BoxFit.contain,
                                      errorBuilder: (ctx, err, stack) {
                                        return Container(
                                          width: 220,
                                          height: 220,
                                          decoration: BoxDecoration(
                                            color: AppColors.primary.withValues(
                                              alpha: 0.08,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.savings_rounded,
                                            size: 80,
                                            color: AppPalette.adapt(
                                              context,
                                              AppColors.primary,
                                              AppColorRole.accent,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                RichText(
                                  textAlign: TextAlign.center,
                                  text: TextSpan(
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: wide ? 34 : 32,
                                      fontWeight: FontWeight.w700,
                                      color: AppPalette.adapt(
                                        context,
                                        const Color(0xFF212510),
                                        AppColorRole.text,
                                      ),
                                      height: 1.15,
                                      letterSpacing: -0.5,
                                    ),
                                    children: [
                                      TextSpan(text: item.titlePrefix),
                                      TextSpan(
                                        text: item.titleHighlight,
                                        style: TextStyle(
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
                                const SizedBox(height: 14),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 460,
                                  ),
                                  child: Text(
                                    subtitle,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      color: AppPalette.adapt(
                                        context,
                                        Color(0xFF6D7A72),
                                        AppColorRole.muted,
                                      ),
                                      fontWeight: FontWeight.w500,
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            )))),
                          );
                        },
                      ),
                    ),
                    if (wide)
                      IconButton(
                        tooltip: 'Next',
                        onPressed: _handleNext,
                        icon: const Icon(Icons.chevron_right_rounded, size: 32),
                      ),
                  ],
                ),
              ),

              // Pagination Dots Indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pages.length, (i) {
                  final isSelected = _currentPage == i;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: isSelected ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color:
                          isSelected
                              ? AppColors.primary
                              : AppPalette.adapt(
                                context,
                                const Color(0xFFD9DDEB),
                                AppColorRole.outline,
                              ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 28),

              // Bottom Action Buttons
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                          onPressed: _handleNext,
                          child: Center(
                            child: Text(
                              _currentPage == _pages.length - 1
                                  ? 'Get Started'
                                  : 'Next',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _handleFinish,
                        child: Text(
                          'Skip',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF6D7A72),
                              AppColorRole.muted,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingItem {
  final String imagePath;
  final String titlePrefix;
  final String titleHighlight;
  final String subtitle;

  const _OnboardingItem({
    required this.imagePath,
    required this.titlePrefix,
    required this.titleHighlight,
    required this.subtitle,
  });
}
