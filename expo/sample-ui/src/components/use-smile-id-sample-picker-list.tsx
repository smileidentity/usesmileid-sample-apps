import type { ReactNode } from 'react';
import { ScrollView } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { UseSmileIDSampleEmptyState } from './use-smile-id-sample-empty-state';
import { useSmileIDSampleTheme } from '../theme/use-smile-id-sample-theme';

type Props = {
  empty: boolean;
  emptyLabel: string;
  emptyTestID: string;
  children: ReactNode;
};

/// An empty result is a state a search must have, or a typo looks like a broken sheet.
export const UseSmileIDSamplePickerList = ({ empty, emptyLabel, emptyTestID, children }: Props) => (
  <UseSmileIDSamplePickerScroll>
    {empty ? <UseSmileIDSampleEmptyState text={emptyLabel} testID={emptyTestID} /> : children}
  </UseSmileIDSamplePickerScroll>
);

/// What scrolls under a picker's search, whatever its state, and keeps a tap while the keyboard is up.
export const UseSmileIDSamplePickerScroll = ({ children }: { children: ReactNode }) => {
  const theme = useSmileIDSampleTheme();
  const insets = useSafeAreaInsets();
  return (
    <ScrollView
      keyboardShouldPersistTaps="handled"
      keyboardDismissMode="on-drag"
      contentContainerStyle={{ paddingBottom: theme.dimens.spacing.lg + insets.bottom, rowGap: theme.dimens.spacing.xxs }}
    >
      {children}
    </ScrollView>
  );
};
