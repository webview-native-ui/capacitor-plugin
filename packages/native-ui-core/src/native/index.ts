// Compatibility Ionic entrypoint. Standard HTML consumers can import /core without Ionic.
import { startNativeUI as activate } from './startup.js';
import type { NativeUIOptions, VerticalControlAreaOptions, VerticalControlAreaHandle } from '@webview-native-ui/engine/controls';
import { setVerticalControlAreaPlacement } from '@webview-native-ui/engine/controls';
export { setVerticalControlAreaPlacement } from '@webview-native-ui/engine/controls';
export { configureNativeTransition, NativeUI } from './startup.js';
export { defineNativeUI } from '@webview-native-ui/engine/controls';
export type { NativeUIExtension, NativeUIValue, NativeUIReadContext, NativeUIImageReference } from '@webview-native-ui/engine/controls';
export type {
  NativeUIVerticalBarsOptions,
  NativeUIComponent,
  NativeUIControls,
  ControlProjection,
  IonicProjectionOptions,
  NativeUIHandle,
  NativeUIOptions,
  NativeUIStatus,
  NativeUISuspension,
  VerticalBarEdge,
  VerticalBarPlacement,
  VerticalControlAreaHandle,
  VerticalControlAreaOptions,
  WebViewMetrics,
} from '@webview-native-ui/engine/controls';

export const enableNativeUI = (options: NativeUIOptions = {}) =>
  activate(options, async (...args) => (await import('@webview-native-ui/engine/controls/ionic')).createOverlayController(...args));

export const enableVerticalControlArea = async (options: VerticalControlAreaOptions = {}): Promise<VerticalControlAreaHandle> => {
  const handle = await enableNativeUI({ ...options, controls: options.controls ?? 'verticalOnly' });
  return { ...handle, setPlacement: setVerticalControlAreaPlacement };
};
