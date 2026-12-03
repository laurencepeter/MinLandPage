{{flutter_js}}
{{flutter_build_config}}

// Shows a readable message in place of the loading text if the app can't start,
// so a failure is never just a blank page.
(function () {
  var boot = document.getElementById("boot");
  function show(title, detail) {
    if (!boot) return;
    boot.replaceChildren();
    var box = document.createElement("div");
    box.className = "msg";
    var h = document.createElement("p");
    h.textContent = title;
    var p = document.createElement("p");
    p.style.whiteSpace = "pre-wrap";
    p.textContent = detail;
    box.append(h, p);
    boot.append(box);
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
          // Flutter's splash starts on the same frame underneath; cross-fade to it, then remove ours.
          if (boot) {
            requestAnimationFrame(function () {
              boot.classList.add("leaving");
              setTimeout(function () { boot.remove(); }, 220);
            });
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
