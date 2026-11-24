{{flutter_js}}
{{flutter_build_config}}

// No service worker: an old cached copy on iPhones caused a blank page after updates.
// CanvasKit is served from this site instead of a third-party CDN.
_flutter.loader.load({
  config: { canvasKitBaseUrl: 'canvaskit/' },
  onEntrypointLoaded: async (engineInitializer) => {
    try {
      const appRunner = await engineInitializer.initializeEngine();
      await appRunner.runApp();
    } catch (e) {
      window.baidarShowError && window.baidarShowError(e);
    }
  },
}).catch((e) => window.baidarShowError && window.baidarShowError(e));
