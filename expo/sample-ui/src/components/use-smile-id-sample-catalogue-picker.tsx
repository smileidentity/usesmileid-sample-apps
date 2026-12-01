import type { ReactNode } from 'react';

import { UseSmileIDSampleEmptyState } from './use-smile-id-sample-empty-state';
import { UseSmileIDSamplePickerList, UseSmileIDSamplePickerScroll } from './use-smile-id-sample-picker-list';
import { UseSmileIDSampleSearchField } from './use-smile-id-sample-search-field';
import { useSmileIDSampleSkeletonGate, UseSmileIDSampleSkeletonRows } from './use-smile-id-sample-skeleton';
import {
  smileIDSampleCatalogueAdviceText,
  smileIDSampleCatalogueDefaultAdvice,
  type UseSmileIDSampleCatalogue } from '../state/use-smile-id-sample-catalogue';
import { smileIDSampleOptionMatches } from '../state/use-smile-id-sample-id-details';
import { useSmileIDSampleStrings } from '../use-smile-id-sample-strings-context';
import { UseSmileIDSampleTestIds } from '../use-smile-id-sample-test-ids';
import { UseSmileIDSampleFadeIn } from './use-smile-id-sample-entrance';

type Props<T> = {
  catalogue: UseSmileIDSampleCatalogue<T>;
  /// What a screen reader hears while the list loads, e.g. "Loading countries".
  loadingLabel: string;
  /// The error state's title, e.g. "Couldn't load countries".
  failedLabel: string;
  query: string;
  onQueryChange: (query: string) => void;
  searchPlaceholder: string;
  searchTestID: string;
  label: (item: T) => string;
  emptyTestID: string;
  /// What a search that matched nothing says.
  emptyLabel: (query: string) => string;
  /// What an empty list says, and what to do about it.
  nothingToList: readonly [string, string];
  onRetry: () => void;
  row: (item: T) => ReactNode;
  /// Whether the skeleton leads each row with a flag-sized circle.
  leadingCircle?: boolean;
};

/// One picker's body: skeleton rows while loading, an error with Retry, an empty state without one, and a search.
export const UseSmileIDSampleCataloguePicker = <T,>({
  catalogue,
  loadingLabel,
  failedLabel,
  query,
  onQueryChange,
  searchPlaceholder,
  searchTestID,
  label,
  emptyTestID,
  emptyLabel,
  nothingToList,
  onRetry,
  row,
  leadingCircle = false,
}: Props<T>) => {
  const strings = useSmileIDSampleStrings();
  const skeleton = useSmileIDSampleSkeletonGate(catalogue.kind === 'loading');
  const search = (
    <UseSmileIDSampleSearchField
      query={query}
      onQueryChange={onQueryChange}
      placeholder={searchPlaceholder}
      enabled={catalogue.kind === 'ready' && !skeleton}
      testID={searchTestID}
    />
  );
  if (skeleton) {
    return (
      <>
        {search}
        <UseSmileIDSamplePickerScroll>
          <UseSmileIDSampleSkeletonRows
            announcement={loadingLabel}
            leadingCircle={leadingCircle}
            testID={UseSmileIDSampleTestIds.CATALOGUE_LOADING}
          />
        </UseSmileIDSamplePickerScroll>
      </>
    );
  }
  switch (catalogue.kind) {
    // The first 300 ms draw nothing, so a fast answer never flashes a skeleton.
    case 'loading':
      return search;
    case 'failed':
      return (
        <>
          {search}
          <UseSmileIDSampleFadeIn key="failed" style={{ flexShrink: 1 }}>
            <UseSmileIDSamplePickerScroll>
              <UseSmileIDSampleEmptyState
                text={failedLabel}
                supportingText={smileIDSampleCatalogueAdviceText(catalogue.advice ?? smileIDSampleCatalogueDefaultAdvice, strings)}
                testID={UseSmileIDSampleTestIds.CATALOGUE_ERROR}
                onRetry={onRetry}
                retryTestID={UseSmileIDSampleTestIds.CATALOGUE_RETRY}
              />
            </UseSmileIDSamplePickerScroll>
          </UseSmileIDSampleFadeIn>
        </>
      );
    case 'empty':
      return (
        <>
          {search}
          <UseSmileIDSampleFadeIn key="empty" style={{ flexShrink: 1 }}>
            <UseSmileIDSamplePickerScroll>
              <UseSmileIDSampleEmptyState text={nothingToList[0]} supportingText={nothingToList[1]} testID={emptyTestID} />
            </UseSmileIDSamplePickerScroll>
          </UseSmileIDSampleFadeIn>
        </>
      );
    case 'ready': {
      const matches = catalogue.items.filter((item) => smileIDSampleOptionMatches(label(item), query));
      return (
        <>
          {search}
          <UseSmileIDSampleFadeIn key="ready" style={{ flexShrink: 1 }}>
            <UseSmileIDSamplePickerList
              empty={matches.length === 0}
              emptyLabel={emptyLabel(query)}
              emptyTestID={emptyTestID}
            >
              {matches.map(row)}
            </UseSmileIDSamplePickerList>
          </UseSmileIDSampleFadeIn>
        </>
      );
    }
  }
};
