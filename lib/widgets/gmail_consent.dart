import 'package:flutter/material.dart';
import '../core/theme/app_palette.dart';

class GmailConsent extends StatelessWidget {
  const GmailConsent({super.key, required this.email});
  final String email;

  static Future<bool?> show(BuildContext context, String email) =>
      showDialog<bool>(
        context: context,
        builder: (_) => GmailConsent(email: email),
      );

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final theme = Theme.of(context).textTheme;
    Widget point(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 21, color: palette.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: theme.bodyMedium?.copyWith(
                    color: palette.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Dialog(
      backgroundColor: palette.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: CustomPaint(
                  size: const Size(224, 114),
                  painter: _BankEnvelope(palette.isDark),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Catch expenses SMS missed',
                textAlign: TextAlign.center,
                style: theme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                email,
                textAlign: TextAlign.center,
                style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
              ),
              point(
                Icons.mail_outline_rounded,
                'Read-only Gmail access',
                'Google grants access to your whole mailbox. ExpenCircle searches for bank alerts from the last 7 days when you open or return to the app.',
              ),
              point(
                Icons.phonelink_lock_rounded,
                'Emails stay on your phone',
                'Matching messages are processed on this device. ExpenCircle never uploads your emails to its servers.',
              ),
              point(
                Icons.check_circle_outline_rounded,
                'Auto-logged with easy control',
                'New bank alerts log automatically with a notification; older matches stay for review. Edit or delete any entry anytime.',
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Connect Gmail'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('No, thanks'),
              ),
              Text(
                'Change this anytime in Settings → Bank alerts from Gmail.',
                textAlign: TextAlign.center,
                style: theme.bodySmall?.copyWith(color: palette.textSecondary),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

// A bank slip tucked into a folded envelope with a verified seal.
class _BankEnvelope extends CustomPainter {
  const _BankEnvelope(this.dark);
  final bool dark;
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 224, size.height / 114);
    final p = Paint();
    const ink = Color(0xff384d38),
        paper = Color(0xfffffbec),
        gold = Color(0xfff6c363);
    void rect(double x, double y, double w, double h, double r, Color color) =>
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          p..color = color,
        );
    c.drawOval(
      const Rect.fromLTWH(38, 12, 148, 92),
      p..color = dark ? const Color(0xff354339) : const Color(0xffeef0df),
    );
    c.drawOval(
      const Rect.fromLTWH(55, 96, 125, 10),
      p..color = const Color(0x2324351b),
    );
    c.save();
    c.translate(109, 60);
    c.rotate(-.09);
    rect(-51, -23, 102, 62, 9, ink);
    rect(-37, -51, 74, 72, 7, paper);
    rect(-27, -40, 19, 19, 9.5, gold);
    final mark = TextPainter(
      text: const TextSpan(
        text: '₹',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: ink),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    mark.paint(c, Offset(-17.5 - mark.width / 2, -30.5 - mark.height / 2));
    mark.dispose();
    rect(-1, -37, 28, 4, 2, ink);
    rect(-1, -28, 19, 4, 2, const Color(0xffb7c4b5));
    rect(-27, -14, 54, 3, 2, const Color(0xffc9d4c7));
    c.drawPath(
      Path()
        ..moveTo(-51, -20)
        ..lineTo(0, 10)
        ..lineTo(51, -20)
        ..lineTo(51, 30)
        ..quadraticBezierTo(51, 39, 42, 39)
        ..lineTo(-42, 39)
        ..quadraticBezierTo(-51, 39, -51, 30)
        ..close(),
      p..color = const Color(0xff829860),
    );
    c.drawPath(
      Path()
        ..moveTo(-49, 34)
        ..lineTo(-5, 3)
        ..quadraticBezierTo(0, 0, 5, 3)
        ..lineTo(49, 34)
        ..quadraticBezierTo(47, 39, 42, 39)
        ..lineTo(-42, 39)
        ..quadraticBezierTo(-47, 39, -49, 34),
      p..color = const Color(0xffafc485),
    );
    c.restore();
    c.drawCircle(const Offset(155, 78), 20, p..color = paper);
    c.drawCircle(const Offset(155, 78), 17, p..color = ink);
    c.drawPath(
      Path()
        ..moveTo(147, 78)
        ..lineTo(153, 84)
        ..lineTo(163, 72),
      Paint()
        ..color = paper
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    for (final (x, y, r, color) in [
      (39.0, 42.0, 9.0, gold),
      (181.0, 32.0, 7.0, const Color(0xffdc885d)),
      (188.0, 58.0, 4.0, gold),
    ]) {
      c.drawPath(
        Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x, y, x + r, y)
          ..quadraticBezierTo(x, y, x, y + r)
          ..quadraticBezierTo(x, y, x - r, y)
          ..quadraticBezierTo(x, y, x, y - r),
        p..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_BankEnvelope oldDelegate) => oldDelegate.dark != dark;
}
