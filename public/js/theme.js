// Loaded synchronously in <head> so saved theme + accessibility prefs apply before first paint.
(() => {
  const root = document.documentElement;
  try {
    const t = localStorage.getItem("hub-theme");
    if (t === "light" || t === "dark") root.dataset.theme = t;
    const a = JSON.parse(localStorage.getItem("hub-a11y") || "{}");
    if ([115, 130, 150].includes(a.text)) root.dataset.text = String(a.text);
    for (const k of ["contrast", "motion", "readable", "underline", "focus"]) if (a[k] === true) root.dataset[k] = "on";
  } catch { /* storage blocked: defaults */ }
})();
