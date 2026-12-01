import type { ReactNode } from 'react';
import { ScrollView, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaFrame, useSafeAreaInsets } from 'react-native-safe-area-context';

import { UseSmileIDSampleIcon } from './use-smile-id-sample-icon';
import { UseSmileIDSampleKeyboardAvoidingScreen } from './use-smile-id-sample-keyboard-avoiding-screen';
import { UseSmileIDSampleTopAppBarButton } from './use-smile-id-sample-top-app-bar';
import { atSize } from '../theme/smile-type';
import { useSmileIDSampleTheme } from '../theme/use-smile-id-sample-theme';
import { useSmileIDSampleStrings } from '../use-smile-id-sample-strings-context';

/// The design's sheet margin is 20, which no spacing token carries.
const SHEET_PADDING_X = 20;
/// The gap between a full-height sheet's back control and its title, which no spacing token carries.
const SHEET_HEADER_GAP = 10;
/// The Compose app's 44×4 grab handle, which no size token names.
const GRAB_HANDLE = { width: 44, height: 4 } as const;
/// The scrim njia leaves between the status bar and a full-height sheet.
const SHEET_TOP_GAP = 56;
const PARTIAL_TITLE_SIZE = 18;
const FULL_TITLE_SIZE = 16;

/// Where a full-height sheet's top sits in the window, from its frame's origin and the top inset inside it.
export const smileIDSampleSheetTopInWindow = (frameY: number, insetTop: number): number => frameY + insetTop + SHEET_TOP_GAP;

type Props = {
  onDismiss: () => void;
  title?: string;
  /// A full-height sheet drops the grabber, takes a back header and leaves scrolling to its content; a partial one keeps the grabber and scrolls.
  fullHeight?: boolean;
  testID?: string;
  children: ReactNode;
};

/// A sheet's panel, sized to its content or, at full height, filling njia's panel above the keyboard; njia draws the scrim and gestures.
export const UseSmileIDSampleBottomSheet = ({ onDismiss, title, fullHeight = false, testID, children }: Props) => {
  const strings = useSmileIDSampleStrings();
  const theme = useSmileIDSampleTheme();
  const insets = useSafeAreaInsets();
  const frame = useSafeAreaFrame();

  if (fullHeight) {
    const top = insets.top + SHEET_TOP_GAP;
    return (
      <UseSmileIDSampleKeyboardAvoidingScreen
        // njia lays the panel out at its own origin, so the keyboard's overlap needs where it sits in the window.
        topInWindow={smileIDSampleSheetTopInWindow(frame.y, insets.top)}
        testID={testID}
        style={[
          styles.sheet,
          { backgroundColor: theme.colors.surface, height: Math.max(frame.height - top, 0), paddingHorizontal: SHEET_PADDING_X },
        ]}
      >
        {title !== undefined ? (
          <View style={[styles.header, { columnGap: SHEET_HEADER_GAP, paddingVertical: theme.dimens.spacing.xs }]}>
            <UseSmileIDSampleTopAppBarButton
              accessibilityLabel={strings.commonBack}
              onPress={onDismiss}
              emphasis="Filled"
              glyph={(tint) => <UseSmileIDSampleIcon name="arrowBack" tint={tint} />}
            />
            <Text style={[atSize(theme.type.textStyleTitle, FULL_TITLE_SIZE), { color: theme.colors.textTitle }]}>
              {title}
            </Text>
          </View>
        ) : null}
        <View style={[styles.fill, { rowGap: theme.dimens.spacing.sm }]}>{children}</View>
      </UseSmileIDSampleKeyboardAvoidingScreen>
    );
  }

  return (
    <View style={[styles.panel, { backgroundColor: theme.colors.surface }]}>
      <View testID={testID} style={[styles.sheet, { paddingHorizontal: SHEET_PADDING_X }]}>
        <GrabHandle />
        {title !== undefined ? (
          <Text style={[atSize(theme.type.textStyleTitle, PARTIAL_TITLE_SIZE), { color: theme.colors.textTitle }]}>
            {title}
          </Text>
        ) : null}
        {/* Scrolls rather than clips, so enlarged type cannot strand a call to action below the fold. */}
        {/* njia pins the panel to the screen's bottom edge, so the content clears the system bar itself. */}
        <ScrollView
          keyboardShouldPersistTaps="handled"
          style={title !== undefined ? { marginTop: theme.dimens.spacing.sm } : undefined}
          contentContainerStyle={{
            paddingBottom: theme.dimens.spacing.lg + insets.bottom,
            rowGap: theme.dimens.spacing.sm,
          }}
        >
          {children}
        </ScrollView>
      </View>
    </View>
  );
};

/// The pill the design puts on partial sheets.
const GrabHandle = () => {
  const theme = useSmileIDSampleTheme();
  return (
    <View style={[styles.handle, { paddingVertical: theme.dimens.spacing.sm }]}>
      <View
        style={{
          width: GRAB_HANDLE.width,
          height: GRAB_HANDLE.height,
          borderRadius: theme.dimens.radius.chip,
          backgroundColor: theme.colors.border,
        }}
      />
    </View>
  );
};

const styles = StyleSheet.create({
  handle: { alignItems: 'center' },
  // The host's panel takes the content's height, so the sheet shrinks to fit rather than filling it.
  panel: { flexShrink: 1, width: '100%' },
  sheet: { width: '100%' },
  fill: { flex: 1 },
  header: { alignItems: 'center', flexDirection: 'row' },
});
