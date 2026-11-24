{{flutter_js}}
{{flutter_build_config}}

// No service worker: an old cached copy on iPhones caused a blank page after updates.
// CanvasKit is served from this site instead of a third-party CDN.
window.baidarStage && window.baidarStage('engine');
_flutter.loader.load({
  config: { canvasKitBaseUrl: 'canvaskit/' },
  onEntrypointLoaded: async (engineInitializer) => {
    try {
      window.baidarStage && window.baidarStage('engine_init');
      const appRunner = await engineInitializer.initializeEngine();
      window.baidarStage && window.baidarStage('run');
      await appRunner.runApp();
    } catch (e) {
      window.baidarShowError && window.baidarShowError(e);
    }
  },
}).catch((e) => window.baidarShowError && window.baidarShowError(e));
