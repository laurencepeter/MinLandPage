{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: {
    // Never fetch fallback fonts from Google's CDN: keeps all requests on our origin (privacy + strict CSP).
    fontFallbackBaseUrl: "/fonts-fallback/",
  },
  onEntrypointLoaded: async function (engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    document.getElementById("boot")?.remove();
    await appRunner.runApp();
  },
});
