import { createNativeUI } from '@webview-native-ui/engine/controls';
import { nativeUIHost, nativeUIPlugin } from '../host.js';

// All entry points share one session, including calls made before host installation.
const runtime = createNativeUI({
  plugin: nativeUIPlugin,
  getPlatform: nativeUIHost.getPlatform,
  isAvailable: () => nativeUIHost.isPluginAvailable('NativeUI'),
});
export const startNativeUI: ReturnType<typeof createNativeUI>['startNativeUI'] = runtime.startNativeUI;
export const { enableNativeUI, configureNativeTransition } = runtime;
export const NativeUI = nativeUIPlugin;
