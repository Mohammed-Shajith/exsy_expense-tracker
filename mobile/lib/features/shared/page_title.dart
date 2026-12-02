import 'package:flutter/material.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../spaces/space_switcher.dart';

/// A main screen's title ("Insights", "Accounts", "Settings") with the
/// space pill on its right.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.showSpace = true});

  final String title;
  final bool showSpace;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontFamily: AppText.display,
                fontSize: 34,
                height: 1.05,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.85,
                color: context.palette.text,
              ),
            ),
          ),
          if (showSpace) const SpacePill(),
        ],
      ),
    );
  }
}
