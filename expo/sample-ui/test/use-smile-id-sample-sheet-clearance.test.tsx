import { View } from 'react-native';

import { UseSmileIDSampleBottomSheet } from '../src/components/use-smile-id-sample-bottom-sheet';
import { UseSmileIDSamplePickerList } from '../src/components/use-smile-id-sample-picker-list';
import { layoutTree } from './layout/layout-tree';
import { loadLayoutEngine, renderForLayout } from './layout/render-for-layout';
import { NARROW_WIDTH, WIDE_WIDTH } from './layout/text-scale';
import { PINNED_BOTTOM_INSET } from './render-in-theme';

const noop = () => {};

const partialSheet = (
  <UseSmileIDSampleBottomSheet onDismiss={noop} title="Theme">
    <View style={{ height: 48 }} />
  </UseSmileIDSampleBottomSheet>
);

/// A full-height sheet fills njia's panel, so its list is what clears the bar.
const fullHeightList = (
  <UseSmileIDSamplePickerList empty={false} emptyLabel="" emptyTestID="empty">
    <View style={{ height: 48 }} />
  </UseSmileIDSamplePickerList>
);

const height = async (element: React.ReactElement, width: number, bottom?: number) => {
  const tree = await renderForLayout(element, bottom === undefined ? {} : { insets: { bottom } });
  return layoutTree(tree, { width }).height;
};

beforeAll(loadLayoutEngine);

describe('a sheet clears the system navigation area', () => {
  // njia pins the sheet's panel to the screen's bottom edge, so the last row sits under a three-button bar unless the sheet reserves the inset.
  it.each([
    ['partial sheet', partialSheet],
    ['full-height list', fullHeightList],
  ])('carries the bottom inset exactly once (%s)', async (_, element) => {
    for (const width of [NARROW_WIDTH, WIDE_WIDTH]) {
      const withInset = await height(element, width);
      const without = await height(element, width, 0);
      expect({ width, difference: withInset - without }).toEqual({ width, difference: PINNED_BOTTOM_INSET });
    }
  });
});
