{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load(
    {
        onEntrypointLoaded: async function(engineInitializer) {
            // Initialize the Flutter engine
            let appRunner = await engineInitializer.initializeEngine({useColorEmoji: true,});
            // Run the app
            await appRunner.runApp();
            startAutoUpdateWatcher();
          }
    }
);

function startAutoUpdateWatcher() {
  var currentVersion = null;
  var reloading = false;

  async function fetchVersionSignature() {
    try {
      var res = await fetch('/version.json?_=' + Date.now(), { cache: 'no-store' });
      if (!res.ok) return null;
      var data = await res.json();
      return (data.version || '') + '|' + (data.build_number || '') + '|' + (data.commit || '');
    } catch (_) {
      return null;
    }
  }

  async function checkForUpdate() {
    if (reloading) return;
    var latest = await fetchVersionSignature();
    if (!latest) return;
    if (currentVersion === null) {
      currentVersion = latest;
      return;
    }
    if (latest !== currentVersion) {
      reloading = true;
      try {
        if ('serviceWorker' in navigator) {
          var regs = await navigator.serviceWorker.getRegistrations();
          await Promise.all(regs.map(function(r) { return r.unregister(); }));
        }
        if ('caches' in window) {
          var keys = await caches.keys();
          await Promise.all(keys.map(function(k) { return caches.delete(k); }));
        }
      } catch (_) {}
      window.location.reload();
    }
  }

  checkForUpdate();
  setInterval(checkForUpdate, 60000);
  document.addEventListener('visibilitychange', function() {
    if (document.visibilityState === 'visible') {
      checkForUpdate();
    }
  });
}
