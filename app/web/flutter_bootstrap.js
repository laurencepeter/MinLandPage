{{flutter_js}}
{{flutter_build_config}}

// Shows a readable message in place of the loading text if the app can't start,
// so a failure is never just a blank page.
(function () {
  var boot = document.getElementById("boot");
  function show(title, detail) {
    if (!boot) return;
    // Keep the splash backdrop; swap only the centre content for the message.
    var stage = boot.querySelector(".stage, .msg");
    var box = document.createElement("div");
    box.className = "msg";
    var h = document.createElement("p");
    h.style.fontWeight = "700";
    h.style.margin = "0 0 8px";
    h.textContent = title;
    var p = document.createElement("p");
    p.style.margin = "0";
    p.style.whiteSpace = "pre-wrap";
    p.textContent = detail;
    box.append(h, p);
    if (stage) stage.replaceWith(box); else boot.append(box);
  }

  var started = false;
  var slow = setTimeout(function () {
    if (!started) show("RDLG Apps is taking too long to start",
      "Refresh with Ctrl+Shift+R. If it still doesn't load, open the browser console (F12 → Console) and send the red error lines to your administrator.");
  }, 15000);

  // Capture phase also catches files that failed to download (script/wasm 404, blocked by a proxy, etc.).
  window.addEventListener("error", function (e) {
    if (started) return;
    var t = e && e.target;
    if (t && t !== window && (t.src || t.href)) {
      show("RDLG Apps couldn't start", "A required file didn't load:\n" + (t.src || t.href) + "\n\nCheck that the proxy forwards all paths to the hub, then refresh.");
    } else {
      show("RDLG Apps couldn't start", String((e && (e.message || (e.error && e.error.message))) || "Unknown error"));
    }
  }, true);

  try {
    _flutter.loader.load({
      config: {
        // Never fetch fallback fonts from Google's CDN: keeps all requests on our origin (privacy + strict CSP).
        fontFallbackBaseUrl: "/fonts-fallback/",
      },
      onEntrypointLoaded: async function (engineInitializer) {
        try {
          var appRunner = await engineInitializer.initializeEngine();
          started = true;
          clearTimeout(slow);
          await appRunner.runApp();
          // Flutter's own splash (same look) is now underneath: fade the HTML one out over it.
          if (boot) {
            var done = function () { boot.remove(); };
            requestAnimationFrame(function () { boot.classList.add("out"); });
            boot.addEventListener("transitionend", done, { once: true });
            setTimeout(done, 800);
          }
        } catch (err) {
          show("RDLG Apps couldn't start", String((err && err.message) || err));
        }
      },
    });
  } catch (err) {
    show("RDLG Apps couldn't start", String((err && err.message) || err));
  }
})();
