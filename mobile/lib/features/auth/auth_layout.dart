import 'package:flutter/material.dart';

import '../../core/widgets/brand.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/motion.dart';

/// The sign-in screen's frame: the exsy wordmark, a two-line headline, then
/// what goes under it.
class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.eyebrow,
    required this.lead,
    required this.accent,
    required this.children,
  });

  final String eyebrow;
  final String lead;
  final String accent;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(25, 24, 25, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: ExsyWordmark(),
                  ),
                  const SizedBox(height: 44),
                  Reveal.fadeUp(
                    child: PageIntro(
                      eyebrow: eyebrow,
                      lead: lead,
                      accent: accent,
                    ),
                  ),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
