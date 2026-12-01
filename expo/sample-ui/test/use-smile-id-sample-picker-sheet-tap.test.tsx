import { fireEvent } from '@testing-library/react-native';

import { smileIDSampleSheetTopInWindow } from '../src/components/use-smile-id-sample-bottom-sheet';
import { CountryPickerSheet } from '../src/screens/country-picker-sheet';
import { UseSmileIDSampleSuffixedTestIds, UseSmileIDSampleTestIds } from '../src/use-smile-id-sample-test-ids';
import { fixtureCountries, KENYA } from './catalogue-fixtures';
import { renderInTheme } from './render-in-theme';

const noop = () => {};

describe('a picker sheet with the keyboard up', () => {
  it('selects a result on the first tap while the search has focus', async () => {
    const onSelect = jest.fn();
    const rendered = await renderInTheme(
      <CountryPickerSheet
        catalogue={{ kind: 'ready', items: fixtureCountries('kyc') }}
        selected={null}
        query=""
        onQueryChange={noop}
        onSelect={onSelect}
        onRetry={noop}
        onDismiss={noop}
      />,
      false,
    );

    fireEvent(rendered.getByTestId(UseSmileIDSampleTestIds.COUNTRY_SEARCH), 'focus');
    fireEvent.press(rendered.getByTestId(UseSmileIDSampleSuffixedTestIds.countryOption('KE')));

    expect(onSelect).toHaveBeenCalledTimes(1);
    expect(onSelect).toHaveBeenCalledWith(KENYA);
  });
});

describe('a full-height sheet in a frame that sits down the window', () => {
  it('lifts by where its top really is', () => {
    expect(smileIDSampleSheetTopInWindow(200, 0)).toBe(256);
    expect(smileIDSampleSheetTopInWindow(0, 44)).toBe(100);
  });
});
