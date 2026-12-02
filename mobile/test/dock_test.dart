import 'package:exsy/core/theme/app_theme.dart';
import 'package:exsy/core/widgets/dock.dart';
import 'package:exsy/core/widgets/lucide_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('switching tabs animates the bar: the new tab grows and the old one folds', (tester) async {
    var current = 0;
    late StateSetter set;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: 360,
                  child: Dock(
                    tabs: const [
                      (label: 'Home', icon: Lucide.house),
                      (label: 'Insights', icon: Lucide.flame),
                      (label: 'Accounts', icon: Lucide.landmark),
                      (label: 'Settings', icon: Lucide.settings2),
                    ],
                    current: current,
                    onSelect: (i) => set(() => current = i),
                    onAdd: () {},
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    double widthOf(String label) => tester.getSize(find.byKey(ValueKey(label))).width;

    final homeOpen = widthOf('Home');
    final insightsFolded = widthOf('Insights');
    expect(homeOpen, greaterThan(insightsFolded));

    await tester.tap(find.byKey(const ValueKey('Insights')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final homeMid = widthOf('Home');
    final insightsMid = widthOf('Insights');
    // Part way: neither at its start nor its end width.
    expect(homeMid, lessThan(homeOpen));
    expect(homeMid, greaterThan(48));
    expect(insightsMid, greaterThan(insightsFolded));

    await tester.pumpAndSettle();
    expect(widthOf('Insights'), greaterThan(widthOf('Home')));
  });
}
