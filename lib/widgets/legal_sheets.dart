import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

part 'legal_content.dart';

class LegalSheets {
  static void showPrivacyPolicy(BuildContext context) =>
      _show(context, 'Privacy Policy', _privacy);

  static void showTermsOfService(BuildContext context) =>
      _show(context, 'Terms of Service', _terms);

  static void _show(
    BuildContext context,
    String title,
    List<_LegalSection> sections,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => _buildLegalModal(
            context: context,
            title: title,
            lastUpdated: _legalDate,
            sections: sections,
          ),
    );
  }

  static Widget _buildLegalModal({
    required BuildContext context,
    required String title,
    required String lastUpdated,
    required List<_LegalSection> sections,
  }) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                const Color(0xFFE5E7EB),
                AppColorRole.subtle,
              ),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                    ),
                    Text(
                      'Updated $lastUpdated',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF6D7A72),
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 22,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF484D33),
                      AppColorRole.secondaryText,
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: AppPalette.adapt(
              context,
              Color(0xFFF0F1F6),
              AppColorRole.subtle,
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(22),
              itemCount: sections.length,
              separatorBuilder: (_, __) => const SizedBox(height: 16),
              itemBuilder: (_, idx) {
                final s = sections[idx];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          AppColors.primary,
                          AppColorRole.accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      s.content,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF484D33),
                          AppColorRole.secondaryText,
                        ),
                        height: 1.5,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(
                  'Close',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegalSection {
  final String title;
  final String content;
  const _LegalSection({required this.title, required this.content});
}
