// Shared helpers: DOM builder, API client, toast, theme toggle, sign-out.
window.Hub = (() => {
  "use strict";

  const el = (tag, props = {}, ...children) => {
    const n = document.createElement(tag);
    for (const [k, v] of Object.entries(props)) {
      if (v == null || v === false) continue;
      if (k === "class") n.className = v;
      else if (k === "text") n.textContent = v; // text only, never innerHTML
      else if (k === "dataset") Object.assign(n.dataset, v);
      else if (k.startsWith("on")) n.addEventListener(k.slice(2), v);
      else if (k in n && typeof v !== "string") n[k] = v;
      else n.setAttribute(k, v === true ? "" : v);
    }
    n.append(...children.flat().filter((c) => c != null));
    return n;
  };

  const SVG_NS = "http://www.w3.org/2000/svg";
  const svg = (paths) => {
    const s = document.createElementNS(SVG_NS, "svg");
    s.setAttribute("viewBox", "0 0 24 24");
    s.setAttribute("fill", "none");
    s.setAttribute("stroke", "currentColor");
    s.setAttribute("stroke-width", "2");
    s.setAttribute("stroke-linecap", "round");
    s.setAttribute("stroke-linejoin", "round");
    s.setAttribute("aria-hidden", "true");
    for (const d of paths) {
      const p = document.createElementNS(SVG_NS, "path");
      p.setAttribute("d", d);
      s.append(p);
    }
    return s;
  };
  const ICONS = {
    system: ["M3 5h18v11H3z", "M8 20h8", "M12 16v4"],
    light: ["M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8z", "M12 2v2", "M12 20v2", "M4.9 4.9l1.4 1.4", "M17.7 17.7l1.4 1.4", "M2 12h2", "M20 12h2", "M4.9 19.1l1.4-1.4", "M17.7 6.3l1.4-1.4"],
    dark: ["M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"],
    logout: ["M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4", "M16 17l5-5-5-5", "M21 12H9"],
    install: ["M12 3v12", "M7 10l5 5 5-5", "M5 21h14"],
    a11y: ["M12 2a2 2 0 1 0 0 4 2 2 0 0 0 0-4z", "M4 8l8 2 8-2", "M12 10v5", "M9 22l3-7 3 7"],
    lock: ["M5 11h14v10H5z", "M8 11V7a4 4 0 0 1 8 0v4"],
  };

  async function api(path, { method = "GET", json, body, headers = {} } = {}) {
    const init = { method, headers: { ...headers }, credentials: "same-origin" };
    if (json !== undefined) {
      init.headers["Content-Type"] = "application/json";
      init.body = JSON.stringify(json);
    } else if (body !== undefined) init.body = body;
    const res = await fetch(path, init);
    if (res.status === 401) {
      location.href = `/login?returnTo=${encodeURIComponent(location.pathname)}`;
      throw new Error("Signed out");
    }
    const data = res.status === 204 ? null : await res.json().catch(() => null);
    if (!res.ok) throw new Error(data?.error || `Request failed (${res.status})`);
    return data;
  }

  let toastTimer;
  function toast(msg, type = "ok") {
    document.querySelector(".toast")?.remove();
    const t = el("div", { class: `toast ${type}`, role: type === "error" ? "alert" : "status", text: msg });
    document.body.append(t);
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => t.remove(), type === "error" ? 5000 : 2500);
  }

  // Theme: system -> light -> dark -> system
  const ORDER = ["system", "light", "dark"];
  const LABEL = { system: "Theme: system", light: "Theme: light", dark: "Theme: dark" };
  const getTheme = () => document.documentElement.dataset.theme || "system";
  function setTheme(t) {
    if (t === "system") delete document.documentElement.dataset.theme;
    else document.documentElement.dataset.theme = t;
    try { t === "system" ? localStorage.removeItem("hub-theme") : localStorage.setItem("hub-theme", t); } catch { /* ignore */ }
  }
  function themeButton() {
    const btn = el("button", { class: "btn btn-icon", type: "button" });
    const paint = () => {
      const t = getTheme();
      btn.replaceChildren(svg(ICONS[t]));
      btn.title = `${LABEL[t]} (click to change)`;
      btn.setAttribute("aria-label", btn.title);
    };
    btn.addEventListener("click", () => {
      setTheme(ORDER[(ORDER.indexOf(getTheme()) + 1) % ORDER.length]);
      paint();
    });
    paint();
    return btn;
  }

  // ---------- Accessibility preferences ----------
  const A11Y_FLAGS = [
    ["contrast", "High contrast", "Stronger text and border contrast"],
    ["readable", "Readable font", "Atkinson Hyperlegible with wider spacing"],
    ["underline", "Underline links", "Make every link visibly underlined"],
    ["focus", "Large focus outline", "Thicker outline on the focused element"],
    ["motion", "Reduce motion", "Turn off hover and transition animations"],
  ];
  const TEXT_SIZES = [[100, "Default"], [115, "Large"], [130, "Larger"], [150, "Largest"]];

  function readA11y() {
    try { return JSON.parse(localStorage.getItem("hub-a11y") || "{}"); } catch { return {}; }
  }
  function applyA11y(prefs) {
    const root = document.documentElement;
    if (prefs.text && prefs.text !== 100) root.dataset.text = String(prefs.text);
    else delete root.dataset.text;
    for (const [k] of A11Y_FLAGS) prefs[k] ? (root.dataset[k] = "on") : delete root.dataset[k];
    try { localStorage.setItem("hub-a11y", JSON.stringify(prefs)); } catch { /* ignore */ }
  }

  let dialog;
  function a11yDialog() {
    if (dialog) return dialog;
    const prefs = readA11y();
    const sizeGroup = el("fieldset", { class: "seg" },
      el("legend", { text: "Text size" }),
      TEXT_SIZES.map(([v, label]) => el("label", {},
        el("input", {
          type: "radio", name: "text-size", value: String(v), checked: (prefs.text || 100) === v,
          onchange: () => { prefs.text = v; applyA11y(prefs); },
        }),
        el("span", { text: label }))));
    const toggles = A11Y_FLAGS.map(([k, label, hint]) =>
      el("label", { class: "toggle" },
        el("input", { type: "checkbox", role: "switch", checked: !!prefs[k], onchange: (e) => { prefs[k] = e.target.checked; applyA11y(prefs); } }),
        el("span", { class: "toggle-text" }, el("strong", { text: label }), el("small", { text: hint }))));

    const themeRow = el("div", { class: "toggle-row" }, el("span", {}, el("strong", { text: "Theme" })), themeButton());

    dialog = el("dialog", { class: "dialog", "aria-labelledby": "a11y-title" },
      el("form", { method: "dialog", class: "dialog-body" },
        el("div", { class: "dialog-head" },
          el("h2", { id: "a11y-title", text: "Display & accessibility" }),
          el("button", { class: "btn btn-icon", value: "close", "aria-label": "Close", text: "✕" })),
        themeRow,
        sizeGroup,
        el("div", { class: "toggles" }, toggles),
        el("div", { class: "form-actions" },
          el("button", {
            class: "btn", type: "button", text: "Reset to defaults",
            onclick: () => {
              for (const k of Object.keys(prefs)) delete prefs[k];
              applyA11y(prefs);
              dialog.remove();
              dialog = null;
              openA11y();
            },
          }),
          el("button", { class: "btn btn-primary", value: "close", text: "Done" }))));
    document.body.append(dialog);
    return dialog;
  }
  function openA11y() { a11yDialog().showModal(); }
  function a11yButton() {
    return el("button", { class: "btn btn-icon", type: "button", title: "Display & accessibility", "aria-label": "Display and accessibility options", "aria-haspopup": "dialog", onclick: openA11y }, svg(ICONS.a11y));
  }

  async function signOut() {
    try {
      const { redirect } = await api("/auth/logout", { method: "POST" });
      location.href = redirect || "/login";
    } catch {
      location.href = "/login";
    }
  }

  // ---------- Installable app (PWA) ----------
  if ("serviceWorker" in navigator) {
    addEventListener("load", () => navigator.serviceWorker.register("/sw.js").catch(() => {}));
  }
  let deferredInstall = null;
  const installButtons = new Set();
  addEventListener("beforeinstallprompt", (e) => {
    e.preventDefault(); // show our own button instead of the browser mini-bar
    deferredInstall = e;
    installButtons.forEach((b) => (b.hidden = false));
  });
  addEventListener("appinstalled", () => {
    deferredInstall = null;
    installButtons.forEach((b) => (b.hidden = true));
  });
  function installButton() {
    const btn = el("button", {
      class: "btn btn-sm install-btn", type: "button", hidden: !deferredInstall,
      title: "Install Systems Hub as an app", "aria-label": "Install app",
      onclick: async () => {
        if (!deferredInstall) return;
        deferredInstall.prompt();
        await deferredInstall.userChoice.catch(() => null);
        deferredInstall = null;
        btn.hidden = true;
      },
    }, svg(ICONS.install), el("span", { text: "Install app" }));
    installButtons.add(btn);
    return btn;
  }
  const isStandalone = () => matchMedia("(display-mode: standalone)").matches || navigator.standalone === true;
  const isIOS = () => /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);

  // iOS has no install prompt: show a one-time, dismissible hint instead.
  function iosInstallHint() {
    let dismissed = false;
    try { dismissed = localStorage.getItem("hub-ios-hint") === "1"; } catch { /* ignore */ }
    if (!isIOS() || isStandalone() || dismissed) return null;
    const box = el("aside", { class: "install-hint", "aria-label": "Install tip" },
      el("img", { src: "/assets/app/icon-192.png", alt: "", width: 36, height: 36 }),
      el("p", {}, el("strong", { text: "Add Systems Hub to your Home Screen" }), el("br"),
        "Tap ", el("strong", { text: "Share" }), " then ", el("strong", { text: "Add to Home Screen" }), "."),
      el("button", {
        class: "btn btn-icon", type: "button", "aria-label": "Dismiss tip", text: "✕",
        onclick: () => { try { localStorage.setItem("hub-ios-hint", "1"); } catch { /* ignore */ } box.remove(); },
      }));
    return box;
  }

  // Branding (public endpoint, also used on the login page).
  async function loadBranding() {
    try {
      const b = await (await fetch("/api/branding", { credentials: "same-origin" })).json();
      return {
        ministryName: b.ministryName || "",
        logo: b.logo ? `/brand/logo?v=${b.v}` : null,
        coatOfArms: b.coatOfArms ? `/brand/coat-of-arms?v=${b.v}` : null,
      };
    } catch {
      return { ministryName: "", logo: null, coatOfArms: null };
    }
  }

  // Top bar shared by dashboard and admin.
  function topBar(me, current, brand = {}) {
    if (brand.ministryName) document.title = `${document.title} · ${brand.ministryName}`;
    const initials = (me.name || "?").split(/\s+/).map((w) => w[0]).join("").slice(0, 2).toUpperCase();
    const org = brand.logo || brand.ministryName
      ? el("span", { class: "org" },
          brand.logo ? el("img", { class: "org-logo", src: brand.logo, alt: brand.ministryName ? `${brand.ministryName} logo` : "Ministry logo" }) : null,
          brand.ministryName ? el("span", { class: "org-name", text: brand.ministryName }) : null)
      : null;
    return el("header", { class: "bar" },
      el("a", { class: "brand", href: "/", "aria-label": "Systems Hub home" },
        el("img", { class: "brand-logo", src: "/assets/logo.svg", alt: "", width: 30, height: 30 }), "Systems Hub"),
      org,
      el("nav", { "aria-label": "Main" },
        el("a", { href: "/", "aria-current": current === "home" ? "page" : null, text: "Dashboard" }),
        me.isAdmin ? el("a", { href: "/admin", "aria-current": current === "admin" ? "page" : null, text: "Admin" }) : null),
      el("span", { class: "spacer" }),
      installButton(),
      el("span", { class: "user", title: me.email || me.name },
        el("span", { class: "avatar", text: initials, "aria-hidden": "true" }),
        el("span", { class: "user-name", text: me.name })),
      a11yButton(),
      themeButton(),
      el("button", { class: "btn btn-icon", type: "button", title: "Sign out", "aria-label": "Sign out", onclick: signOut }, svg(ICONS.logout)));
  }

  function iconTile(icon, name, size = "") {
    const tile = el("span", { class: `icon ${size}`.trim() });
    const src = iconSrc(icon);
    if (src) tile.append(el("img", { src, alt: "", width: 28, height: 28, decoding: "async", loading: "lazy" }));
    else tile.append(el("span", { class: "letter", text: (name || "?").trim()[0]?.toUpperCase() || "?" }));
    return tile;
  }
  function iconSrc(icon) {
    if (!icon) return null;
    const m = /^upload:(\d+)$/.exec(icon);
    if (m) return `/icons/${m[1]}`;
    return /^[a-z0-9-]+\.svg$/.test(icon) ? `/assets/icons/${icon}` : null;
  }

  return { el, svg, ICONS, api, toast, themeButton, a11yButton, topBar, loadBranding, iconTile, iconSrc, iosInstallHint, isStandalone };
})();
