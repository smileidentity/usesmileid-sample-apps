import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sample_ui/sample_ui.dart';

/// A picker sheet keeps its search where it is and scrolls everything under it, so a long list or a
/// raised keyboard never cuts off a result or Retry.
void main() {
  final List<UseSmileIDSampleCountry> many = <UseSmileIDSampleCountry>[
    for (int i = 0; i < 40; i++) UseSmileIDSampleCountry('C$i', 'Country $i'),
  ];

  Future<void> show(
    WidgetTester tester,
    UseSmileIDSampleCatalogue<UseSmileIDSampleCountry> catalogue,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: UseSmileIDSampleTheme.light(),
        home: Scaffold(
          body: SizedBox(
            height: 360,
            child: UseSmileIDSampleFullHeightSheetBody(
              title: 'Country',
              onClose: () {},
              child: UseSmileIDSampleCountryPickerSheet(
                catalogue: catalogue,
                selected: null,
                onSelect: (UseSmileIDSampleCountry _) {},
                onRetry: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool scrolls(WidgetTester tester, Finder finder) => find
      .ancestor(of: finder, matching: find.byType(Scrollable))
      .evaluate()
      .isNotEmpty;

  testWidgets(
    'a long list scrolls to its last result under a search that stays put',
    (WidgetTester tester) async {
      await show(
        tester,
        UseSmileIDSampleCatalogueReady<UseSmileIDSampleCountry>(many),
      );

      expect(tester.takeException(), isNull);
      expect(scrolls(tester, find.text('Country 0')), isTrue);
      expect(
        scrolls(
          tester,
          find.bySemanticsIdentifier(UseSmileIDSampleTestIds.countrySearch),
        ),
        isFalse,
      );
      await tester.scrollUntilVisible(
        find.text('Country 39'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Country 39'), findsOneWidget);
    },
  );

  testWidgets('a failed list scrolls too, so Retry stays reachable', (
    WidgetTester tester,
  ) async {
    await show(
      tester,
      const UseSmileIDSampleCatalogueFailed<UseSmileIDSampleCountry>('offline'),
    );

    expect(tester.takeException(), isNull);
    expect(
      scrolls(
        tester,
        find.bySemanticsIdentifier(UseSmileIDSampleTestIds.catalogueRetry),
      ),
      isTrue,
    );
  });

  testWidgets('a picker under a maximum height scrolls too', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: UseSmileIDSampleTheme.light(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: UseSmileIDSampleCountryPickerSheet(
                catalogue:
                    UseSmileIDSampleCatalogueReady<UseSmileIDSampleCountry>(
                      many,
                    ),
                selected: null,
                onSelect: (UseSmileIDSampleCountry _) {},
                onRetry: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(scrolls(tester, find.text('Country 0')), isTrue);
  });
}
