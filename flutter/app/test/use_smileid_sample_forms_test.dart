import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sample_ui/sample_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usesmileid_sample_flutter/src/navigation/use_smileid_sample_njia.dart';
import 'package:usesmileid_sample_flutter/src/screens/use_smileid_sample_flow_form_tabs.dart';
import 'package:usesmileid_sample_flutter/src/state/use_smileid_sample_forms.dart';

import 'support/use_smileid_sample_catalogue_fixture.dart';
import 'support/use_smileid_sample_test_njia.dart';
import 'support/use_smileid_sample_test_session.dart';

/// The two pre-flow forms, their two picker sheets, and the order a product tap starts.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  late ProviderContainer container;

  Future<void> pumpAt(WidgetTester tester, String location) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          ...useSmileIDSampleTestNjia(),
          useSmileIDSampleFixtureCatalogueOverride(),
          ...useSmileIDSampleLinkedSessionOverrides(),
        ],
        child: MaterialApp.router(
          theme: UseSmileIDSampleTheme.light(),
          routerConfig: useSmileIDSampleTestRouter(location),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
  }

  Finder byId(String id) => find.bySemanticsIdentifier(id);

  UseSmileIDSampleForms forms() =>
      container.read(useSmileIDSampleFormsProvider);

  bool continueEnabled(WidgetTester tester, String id) => tester
      .widgetList<UseSmileIDSampleButton>(find.byType(UseSmileIDSampleButton))
      .last
      .enabled;

  group('the journey', () {
    testWidgets('a product tap opens the consent form, titled by product', (
      WidgetTester tester,
    ) async {
      await pumpAt(tester, UseSmileIDSampleRoutes.products);
      await tester.tap(
        byId(UseSmileIDSampleTestIds.productCard('smartSelfieEnrollment')),
      );
      await tester.pumpAndSettle();

      expect(byId(UseSmileIDSampleTestIds.userDetailsScreen), findsOne);
      expect(find.text('SmartSelfie Enrollment'), findsOne);
    });

    // The two SmartSelfie products need no document, so they skip the ID form entirely.
    testWidgets('a SmartSelfie product skips the ID form', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.consentDetailsForm('smartSelfieEnrollment'),
      );
      await _fillUserDetails(tester, byId);
      await tester.tap(byId(UseSmileIDSampleTestIds.userDetailsContinue));
      await tester.pumpAndSettle();

      expect(byId(UseSmileIDSampleTestIds.kycFormScreen), findsNothing);
    });

    testWidgets('a document product goes on to the ID form', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.consentDetailsForm('biometricKyc'),
      );
      await _fillUserDetails(tester, byId);
      await tester.tap(byId(UseSmileIDSampleTestIds.userDetailsContinue));
      await tester.pumpAndSettle();

      expect(byId(UseSmileIDSampleTestIds.kycFormScreen), findsOne);
    });
  });

  group('the consent form', () {
    testWidgets('with no profile it opens empty and offers to make one', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.consentDetailsForm('biometricKyc'),
      );

      expect(forms().userDetails.firstName, isEmpty);
      expect(find.text('No profile yet'), findsOne);
      expect(
        byId(UseSmileIDSampleTestIds.userDetailsField('organisation')),
        findsOne,
      );
    });

    // The SDK needs a contact even though the design labels both contact rows optional, so the
    // hint names all three and Continue waits for one of them.
    testWidgets('it asks for both names and one contact', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.consentDetailsForm('biometricKyc'),
      );

      expect(
        find.text('Required: first name, last name, an email or phone number.'),
        findsOne,
      );
      expect(
        continueEnabled(tester, UseSmileIDSampleTestIds.userDetailsContinue),
        isFalse,
      );

      await tester.enterText(
        byId(UseSmileIDSampleTestIds.userDetailsField('firstName')),
        'Njeri',
      );
      await tester.enterText(
        byId(UseSmileIDSampleTestIds.userDetailsField('lastName')),
        'Wanjiku',
      );
      await tester.pumpAndSettle();
      expect(
        continueEnabled(tester, UseSmileIDSampleTestIds.userDetailsContinue),
        isFalse,
        reason: 'a contact is still outstanding',
      );

      await tester.enterText(
        byId(UseSmileIDSampleTestIds.userDetailsField('phone')),
        '+254700000000',
      );
      await tester.pumpAndSettle();
      expect(
        continueEnabled(tester, UseSmileIDSampleTestIds.userDetailsContinue),
        isTrue,
        reason: 'either contact will do',
      );
    });

    testWidgets('the save switch appears only once the form is complete', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.consentDetailsForm('biometricKyc'),
      );
      expect(byId(UseSmileIDSampleTestIds.rememberDetailsSwitch), findsNothing);

      await _fillUserDetails(tester, byId);

      expect(byId(UseSmileIDSampleTestIds.rememberDetailsSwitch), findsOne);
      expect(find.text('Tap any field to edit.'), findsOne);
    });
  });

  test('a new run never carries the last run\'s ID details', () {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final UseSmileIDSampleFormsNotifier notifier = container.read(
      useSmileIDSampleFormsProvider.notifier,
    );
    notifier
      ..setCountry(kenya)
      ..setIdType(kenyaNationalId)
      ..setIdNumber('12345678');

    notifier.startRun(null);

    final UseSmileIDSampleIdDetails details = container
        .read(useSmileIDSampleFormsProvider)
        .idDetails;
    expect(details.country, isNull);
    expect(details.idType, isNull);
    expect(details.idNumber, isEmpty);
  });

  group('the ID form', () {
    Future<void> openForm(WidgetTester tester) =>
        pumpAt(tester, UseSmileIDSampleRoutes.idDetailsForm('biometricKyc'));

    testWidgets('the ID type waits for a country, and says so', (
      WidgetTester tester,
    ) async {
      await openForm(tester);

      expect(find.text('Choose a country first'), findsOne);
      expect(
        tester
            .widget<UseSmileIDSampleSelectTrigger>(
              find.byType(UseSmileIDSampleSelectTrigger).last,
            )
            .enabled,
        isFalse,
      );
    });

    testWidgets('choosing a country opens the types that country issues', (
      WidgetTester tester,
    ) async {
      await openForm(tester);
      await tester.tap(byId(UseSmileIDSampleTestIds.countryTrigger));
      await tester.pumpAndSettle();
      expect(byId(UseSmileIDSampleTestIds.countrySheet), findsOne);

      await _selectOption(tester, 'Ghana');

      expect(forms().idDetails.country?.code, 'GH');
      await tester.tap(byId(UseSmileIDSampleTestIds.idTypeTrigger));
      await tester.pumpAndSettle();

      // The phone number type needs an operator the form cannot collect, so the rules drop it.
      expect(find.text('GHANA CARD'), findsOne);
      expect(find.text('Phone Number'), findsNothing);
    });

    // The types the old country offered may not apply to the new one.
    testWidgets('changing the country clears the chosen type', (
      WidgetTester tester,
    ) async {
      await openForm(tester);
      await tester.tap(byId(UseSmileIDSampleTestIds.countryTrigger));
      await tester.pumpAndSettle();
      await _selectOption(tester, 'Kenya');
      await tester.tap(byId(UseSmileIDSampleTestIds.idTypeTrigger));
      await tester.pumpAndSettle();
      await _selectOption(tester, 'Passport');
      expect(forms().idDetails.idType?.type, 'PASSPORT');

      await tester.tap(byId(UseSmileIDSampleTestIds.countryTrigger));
      await tester.pumpAndSettle();
      await _selectOption(tester, 'Ghana');

      expect(forms().idDetails.idType, isNull);
    });

    testWidgets('continue waits for all three', (WidgetTester tester) async {
      await openForm(tester);
      expect(
        continueEnabled(tester, UseSmileIDSampleTestIds.kycContinue),
        isFalse,
      );

      await tester.tap(byId(UseSmileIDSampleTestIds.countryTrigger));
      await tester.pumpAndSettle();
      await _selectOption(tester, 'Kenya');
      await tester.tap(byId(UseSmileIDSampleTestIds.idTypeTrigger));
      await tester.pumpAndSettle();
      await _selectOption(tester, 'Passport');
      expect(
        continueEnabled(tester, UseSmileIDSampleTestIds.kycContinue),
        isFalse,
        reason: 'the number is still blank',
      );

      await tester.enterText(
        byId(UseSmileIDSampleTestIds.idNumberInput),
        'A1234567',
      );
      await tester.pumpAndSettle();
      expect(
        continueEnabled(tester, UseSmileIDSampleTestIds.kycContinue),
        isTrue,
      );
    });

    testWidgets(
      'a number outside the type\'s format says so and holds Continue',
      (WidgetTester tester) async {
        await openForm(tester);
        await tester.tap(byId(UseSmileIDSampleTestIds.countryTrigger));
        await tester.pumpAndSettle();
        await _selectOption(tester, 'Kenya');
        await tester.tap(byId(UseSmileIDSampleTestIds.idTypeTrigger));
        await tester.pumpAndSettle();
        await _selectOption(tester, 'National ID');
        expect(find.text('e.g. 000000000'), findsOne);

        await tester.enterText(
          byId(UseSmileIDSampleTestIds.idNumberInput),
          'AB',
        );
        await tester.pumpAndSettle();

        expect(byId(UseSmileIDSampleTestIds.idNumberError), findsOne);
        expect(
          continueEnabled(tester, UseSmileIDSampleTestIds.kycContinue),
          isFalse,
        );
      },
    );

    testWidgets(
      'a document product asks for a document and how to capture it',
      (WidgetTester tester) async {
        await pumpAt(
          tester,
          UseSmileIDSampleRoutes.idDetailsForm('documentVerification'),
        );
        expect(byId(UseSmileIDSampleTestIds.idTypeTrigger), findsNothing);
        expect(byId(UseSmileIDSampleTestIds.idNumberInput), findsNothing);

        await tester.tap(byId(UseSmileIDSampleTestIds.countryTrigger));
        await tester.pumpAndSettle();
        await _selectOption(tester, 'Kenya');
        await tester.tap(byId(UseSmileIDSampleTestIds.documentTrigger));
        await tester.pumpAndSettle();

        // "Others" has no code, so the rules drop it.
        expect(find.text('Others'), findsNothing);
        await _selectOption(tester, 'Identity Card');

        expect(forms().idDetails.document?.code, 'IDENTITY_CARD');
        expect(
          continueEnabled(tester, UseSmileIDSampleTestIds.kycContinue),
          isTrue,
        );
        expect(
          find.text('Generic document · landscape · front and back'),
          findsOne,
        );
      },
    );

    testWidgets(
      'choosing Generic document hands over to the generic-document sheet',
      (WidgetTester tester) async {
        await pumpAt(
          tester,
          UseSmileIDSampleRoutes.idDetailsForm('documentVerification'),
        );
        await tester.tap(byId(UseSmileIDSampleTestIds.countryTrigger));
        await tester.pumpAndSettle();
        await _selectOption(tester, 'Kenya');
        await tester.tap(byId(UseSmileIDSampleTestIds.documentTrigger));
        await tester.pumpAndSettle();
        await _selectOption(tester, 'Passport');
        await tester.tap(byId(UseSmileIDSampleTestIds.captureAsTrigger));
        await tester.pumpAndSettle();
        await tester.tap(
          byId(UseSmileIDSampleTestIds.captureAsOption('genericDocument')),
        );
        await tester.pumpAndSettle();

        expect(byId(UseSmileIDSampleTestIds.genericDocumentSheet), findsOne);
        await tester.enterText(
          byId(UseSmileIDSampleTestIds.genericDocumentName),
          'Work permit',
        );
        await tester.tap(byId(UseSmileIDSampleTestIds.genericDocumentDone));
        await tester.pumpAndSettle();

        expect(
          forms().idDetails.captureAsOverride,
          UseSmileIDSampleCaptureAs.genericDocument,
        );
        expect(forms().idDetails.genericDocument.displayName, 'Work permit');
        expect(
          find.text('Work permit · landscape · front and back · chosen'),
          findsOne,
        );
      },
    );
  });

  group('the pickers', () {
    testWidgets('the country search filters on the name, never the code', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.countryPicker('biometricKyc'),
      );
      expect(byId(UseSmileIDSampleTestIds.countrySheet), findsOne);

      await tester.enterText(byId(UseSmileIDSampleTestIds.countrySearch), 'ke');
      await tester.pumpAndSettle();

      expect(find.text('Kenya'), findsOne);
      expect(
        find.text('Nigeria'),
        findsNothing,
        reason: 'its code is NG, and codes are not searched',
      );
    });

    testWidgets(
      'a picker keeps its full height and title while its search filters',
      (WidgetTester tester) async {
        await pumpAt(
          tester,
          UseSmileIDSampleRoutes.countryPicker('biometricKyc'),
        );
        final double opened = tester
            .getSize(byId(UseSmileIDSampleTestIds.countrySheet))
            .height;
        expect(find.text('Country'), findsOne);

        await tester.enterText(
          byId(UseSmileIDSampleTestIds.countrySearch),
          'ke',
        );
        await tester.pumpAndSettle();

        expect(
          tester.getSize(byId(UseSmileIDSampleTestIds.countrySheet)).height,
          opened,
        );
      },
    );

    testWidgets('a picker sits above a raised keyboard', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.countryPicker('biometricKyc'),
      );
      const double keyboard = 300;
      tester.view.viewInsets = FakeViewPadding(
        bottom: keyboard * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      final double keyboardTop =
          tester.view.physicalSize.height / tester.view.devicePixelRatio -
          keyboard;
      expect(
        tester.getRect(byId(UseSmileIDSampleTestIds.countrySheet)).bottom,
        lessThanOrEqualTo(keyboardTop),
      );
    });

    testWidgets('a search matching nothing says what it looked for', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.countryPicker('biometricKyc'),
      );
      await tester.enterText(
        byId(UseSmileIDSampleTestIds.countrySearch),
        'Atlantis',
      );
      await tester.pumpAndSettle();

      expect(byId(UseSmileIDSampleTestIds.countryEmpty), findsOne);
      expect(find.text('No country matches “Atlantis”'), findsOne);
    });

    // Its trigger could not open it yet, so neither may a link.
    testWidgets('an ID type link with no country is refused', (
      WidgetTester tester,
    ) async {
      await pumpAt(tester, UseSmileIDSampleRoutes.idTypePicker('biometricKyc'));

      expect(byId(UseSmileIDSampleTestIds.kycFormScreen), findsOne);
      expect(byId(UseSmileIDSampleTestIds.idTypeSheet), findsNothing);
    });

    testWidgets('a generic-document link keeps nothing until Done', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.genericDocument('documentVerification'),
      );

      expect(byId(UseSmileIDSampleTestIds.genericDocumentSheet), findsOne);
      await tester.tap(
        byId(UseSmileIDSampleTestIds.genericDocumentOrientation('portrait')),
      );
      await tester.pumpAndSettle();
      expect(
        forms().idDetails.genericDocument.orientation,
        UseSmileIDSampleDocumentOrientation.landscape,
      );

      await tester.tap(byId(UseSmileIDSampleTestIds.genericDocumentDone));
      await tester.pumpAndSettle();
      expect(
        forms().idDetails.genericDocument.orientation,
        UseSmileIDSampleDocumentOrientation.portrait,
      );
    });

    // The picker is a layer over the form, so the form is behind the scrim rather than a grey void.
    testWidgets('a picker link opens the form with the sheet over it', (
      WidgetTester tester,
    ) async {
      await pumpAt(
        tester,
        UseSmileIDSampleRoutes.countryPicker('biometricKyc'),
      );

      // The form is drawn under the sheet, and a screen reader reads only the sheet.
      expect(find.byType(UseSmileIDSampleKycFormTab), findsOne);
      expect(byId(UseSmileIDSampleTestIds.kycFormScreen), findsNothing);
      expect(byId(UseSmileIDSampleTestIds.countrySheet), findsOne);
    });

    testWidgets(
      'the form under a picker link still loads its lists once the link is gone',
      (WidgetTester tester) async {
        await pumpAt(
          tester,
          UseSmileIDSampleRoutes.countryPicker('biometricKyc'),
        );
        await Navigator.of(
          tester.element(byId(UseSmileIDSampleTestIds.countrySheet)),
        ).maybePop();
        await tester.pumpAndSettle();
        expect(
          useSmileIDSampleTestTop(tester),
          UseSmileIDSampleStep.idDetailsForm,
        );

        await tester.tap(byId(UseSmileIDSampleTestIds.countryTrigger));
        await tester.pumpAndSettle();
        expect(find.text('Ghana'), findsOne);
      },
    );
  });
}

/// Fills the three fields the default requirement asks for.
Future<void> _fillUserDetails(
  WidgetTester tester,
  Finder Function(String) byId,
) async {
  await tester.enterText(
    byId(UseSmileIDSampleTestIds.userDetailsField('firstName')),
    'Njeri',
  );
  await tester.enterText(
    byId(UseSmileIDSampleTestIds.userDetailsField('lastName')),
    'Wanjiku',
  );
  await tester.enterText(
    byId(UseSmileIDSampleTestIds.userDetailsField('email')),
    'njeri@example.com',
  );
  await tester.pumpAndSettle();
}

/// Taps one option row by its words, then lets the sheet close.
Future<void> _selectOption(WidgetTester tester, String label) async {
  tester
      .widgetList<UseSmileIDSampleOptionRow>(
        find.byType(UseSmileIDSampleOptionRow),
      )
      .firstWhere((UseSmileIDSampleOptionRow row) => row.label == label)
      .onTap();
  await tester.pumpAndSettle();
}
