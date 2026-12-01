import { CountryPickerSheet } from '../src/screens/country-picker-sheet';
import type { UseSmileIDSampleCatalogue } from '../src/state/use-smile-id-sample-catalogue';
import type { UseSmileIDSampleCountry } from '../src/state/use-smile-id-sample-id-details';
import { UseSmileIDSampleTestIds } from '../src/use-smile-id-sample-test-ids';
import { fixtureCountries } from './catalogue-fixtures';
import { KEYBOARD_HEIGHT, placed, withKeyboard } from './keyboard-avoidance-cases';
import { loadLayoutEngine, type LaidOutNode } from './layout/layout-tree';
import { PINNED_FRAME } from './render-in-theme';

const noop = () => {};

const sheet = (
  catalogue: UseSmileIDSampleCatalogue<UseSmileIDSampleCountry> = { kind: 'ready', items: fixtureCountries('kyc') },
) => (
  <CountryPickerSheet
    catalogue={catalogue}
    selected={null}
    query=""
    onQueryChange={noop}
    onSelect={noop}
    onRetry={noop}
    onDismiss={noop}
  />
);

/// Every scroll view in [node], outermost first, each with the top it sits at in the frame.
const scrollViews = (node: LaidOutNode, originTop = 0): { node: LaidOutNode; top: number }[] => {
  const top = originTop + node.top;
  const here = node.type === 'RCTScrollView' ? [{ node, top }] : [];
  return [...here, ...node.children.flatMap((child) => scrollViews(child, top))];
};

/// Whether [testID] sits inside a scroll view in [node].
const scrolls = (node: LaidOutNode, testID: string, inside = false): boolean => {
  if (node.props.testID === testID) return inside;
  return node.children.some((child) => scrolls(child, testID, inside || node.type === 'RCTScrollView'));
};

beforeAll(loadLayoutEngine);

describe('a picker sheet with the keyboard up', () => {
  it('keeps its search where it is, outside the list', async () => {
    const tree = await withKeyboard(sheet(), UseSmileIDSampleTestIds.COUNTRY_SHEET);

    expect(scrolls(tree, UseSmileIDSampleTestIds.COUNTRY_SEARCH)).toBe(false);
  });

  it('ends its results above the keyboard', async () => {
    const tree = await withKeyboard(sheet(), UseSmileIDSampleTestIds.COUNTRY_SHEET);
    const lists = scrollViews(tree);

    expect(lists).toHaveLength(1);
    expect(lists[0]!.top + lists[0]!.node.height).toBeLessThanOrEqual(PINNED_FRAME.height - KEYBOARD_HEIGHT);
    expect(placed(tree, UseSmileIDSampleTestIds.COUNTRY_SEARCH)!.bottom).toBeLessThanOrEqual(
      PINNED_FRAME.height - KEYBOARD_HEIGHT,
    );
  });

  it('takes a tap on a result without first closing the keyboard', async () => {
    const tree = await withKeyboard(sheet(), UseSmileIDSampleTestIds.COUNTRY_SHEET);

    expect(scrollViews(tree).map(({ node }) => node.props.keyboardShouldPersistTaps)).toEqual(['handled']);
  });
});

describe('a picker sheet that has no results to list', () => {
  // A short screen at the largest type can't fit the header, the search and the state, so the state scrolls rather than clip its Retry.
  it.each([
    ['failed', { kind: 'failed', reason: 'offline' }, UseSmileIDSampleTestIds.CATALOGUE_RETRY],
    ['empty', { kind: 'empty' }, UseSmileIDSampleTestIds.COUNTRY_EMPTY],
  ] as const)('scrolls its %s state', async (_, catalogue, testID) => {
    const tree = await withKeyboard(sheet(catalogue as UseSmileIDSampleCatalogue<UseSmileIDSampleCountry>), UseSmileIDSampleTestIds.COUNTRY_SHEET);

    expect(scrolls(tree, testID)).toBe(true);
  });
});
