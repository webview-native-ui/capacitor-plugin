/** Standard native UI and app-local SwiftUI and Compose extensions. No Ionic runtime import. */
export { enableNativeUI } from './native/startup.js';
export { defineNativeUI } from '@webview-native-ui/engine/controls';
export type { NativeUIExtension, NativeUIValue, NativeUIReadContext, NativeUIImageReference } from '@webview-native-ui/engine/controls';
export type {
  NativeUIOptions,
  NativeUIVerticalBarsOptions,
  NativeUIControls,
  ControlProjection,
  IonicProjectionOptions,
  NativeUIHandle,
  NativeUIStatus,
  NativeUISuspension,
} from '@webview-native-ui/engine/controls';
