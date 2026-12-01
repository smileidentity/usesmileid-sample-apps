import { fireEvent } from '@testing-library/react-native';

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
