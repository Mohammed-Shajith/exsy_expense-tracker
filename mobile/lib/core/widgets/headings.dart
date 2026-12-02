import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Two-line page headline whose second line is lime - "Your money, / in
/// motion."
class AccentHeadline extends StatelessWidget {
  const AccentHeadline({super.key, required this.lead, required this.accent});

  final String lead;
  final String accent;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$lead\n'),
          TextSpan(
            text: accent,
            style: TextStyle(color: AppColors.primary),
          ),
        ],
      ),
      style: AppText.h1,
    );
  }
}

/// Opening of a secondary tab (`.secondary-screen`): eyebrow over a
/// two-line headline.
class PageIntro extends StatelessWidget {
  const PageIntro({
    super.key,
    required this.eyebrow,
    required this.lead,
    required this.accent,
  });

  final String eyebrow;
  final String lead;
  final String accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(eyebrow, style: AppText.label),
        SizedBox(height: 15),
        AccentHeadline(lead: lead, accent: accent),
        SizedBox(height: 30),
      ],
    );
  }
}

/// Mono eyebrow over a heading that ends in a lime full stop, with an
/// optional action on the right (`.section-title`).
class SectionTitle extends StatelessWidget {
  SectionTitle({
    super.key,
    required this.eyebrow,
    required this.title,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(eyebrow, style: AppText.label),
              SizedBox(height: 5),
              TitleWithPeriod(title),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class TitleWithPeriod extends StatelessWidget {
  const TitleWithPeriod(this.title, {super.key, this.style});

  final String title;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: [TextSpan(text: title)]),
      style: style ?? AppText.h2,
    );
  }
}

/// Small bold caption above a form input (`.action-sheet label`).
class FieldLabel extends StatelessWidget {
  const FieldLabel({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: AppText.sans,
            color: AppColors.quiet,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}
