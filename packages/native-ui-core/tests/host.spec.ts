import { expect, test } from 'vitest';

test('Core works without an installed host and rejects accidental host replacement', async () => {
  const { nativeUIHost, installNativeUIHost, nativeUIPlugin } = await import('../src/host');
  const { enableNativeUI } = await import('../src/core');
  expect(nativeUIHost.getPlatform()).toBe('web');
  const fallback = await enableNativeUI({ controls: false });
  expect(fallback.getStatus().state).toBe('web');
  const ionic = await import('../src/index');
  expect(await ionic.enableNativeUI({ controls: false })).toBe(fallback);
  const integration = await import('../src/native-integration/index');
  const engine = await import('@webview-native-ui/engine/integration');
  expect(integration.setNativeUIIntegration).toBe(engine.setNativeUIIntegration);
  await fallback.destroy();
  const plugin = {
    marker: 42,
    getWebViewMetrics() {
      return Promise.resolve({ radius: this.marker });
    },
  };
  const host = {
    plugin: plugin as unknown as Parameters<typeof installNativeUIHost>[0]['plugin'],
    getPlatform: () => 'ios',
    isPluginAvailable: () => true,
  };
  installNativeUIHost(host);
  installNativeUIHost(host);
  expect(await nativeUIPlugin.getWebViewMetrics()).toEqual({ radius: 42 });
  installNativeUIHost({ ...host, getPlatform: () => 'unexpected-replacement' });
  expect(nativeUIHost.getPlatform()).toBe('ios');
  expect(() => installNativeUIHost({ ...host, plugin: {} as typeof host.plugin })).toThrow('already installed');
});
