import { defineConfig } from 'vitest/config';

export default defineConfig({
  resolve: {
    alias: {
      '@webview-native-ui/capacitor-plugin/integration': new URL('./src/native-integration/index.ts', import.meta.url).pathname,
    },
  },
  test: { environment: 'jsdom', include: ['tests/**/*.spec.ts'], isolate: true, setupFiles: ['../../tests/test-setup.ts'] },
});
