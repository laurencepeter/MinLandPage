(async () => {
  "use strict";
  const { el, api, toast, topBar, iconTile } = Hub;
  const grid = document.getElementById("services");
  const search = document.getElementById("search");
  const empty = document.getElementById("empty");

  const [me, data, brand] = await Promise.all([api("/api/me"), api("/api/links"), Hub.loadBranding()]);
  document.getElementById("bar").replaceWith(topBar(me, "home", brand));
  const hint = Hub.iosInstallHint();
  if (hint) grid.before(hint);
  document.getElementById("greeting").textContent = `Hi, ${me.name.split(" ")[0]}`;
  if (new URLSearchParams(location.search).get("denied") === "admin") {
    toast("You don't have admin access.", "error");
    history.replaceState(null, "", "/");
  }

  const hostOf = (u) => { try { return new URL(u).host; } catch { return ""; } };
  const sections = [];

  // Greyed-out card for a service the user can't open. Not a link: no URL is ever sent for these.
  const lockedCard = (l, cat) =>
    el("div", { class: "card locked", "aria-disabled": "true", title: "You don't have access to this service", dataset: { search: `${l.name} ${cat.name}`.toLowerCase() } },
      iconTile(l.icon, l.name),
      el("span", { class: "text" },
        el("span", { class: "name", text: l.name }),
        el("span", { class: "lock-label" }, Hub.svg(Hub.ICONS.lock), "No access"),
        el("span", { class: "sr-only", text: " (locked)" })));

  for (const cat of data.categories) {
    const links = data.links.filter((l) => l.categoryId === cat.id);
    if (!links.length) continue;
    const list = el("ul", { class: "cards" },
      links.map((l) => el("li", {}, l.locked ? lockedCard(l, cat) :
        el("a", {
          class: "card", href: l.url, target: "_blank", rel: "noopener noreferrer",
          dataset: { search: `${l.name} ${l.description} ${cat.name}`.toLowerCase() },
        },
          iconTile(l.icon, l.name),
          el("span", { class: "text" },
            el("span", { class: "name", text: l.name }),
            l.description ? el("span", { class: "desc", text: l.description }) : null,
            el("span", { class: "host", text: hostOf(l.url) }))))));
    const section = el("section", { class: "group" }, el("h2", { class: "group-title", text: cat.name }), list);
    sections.push({ section, list });
    grid.append(section);
  }

  if (!sections.length) {
    empty.textContent = me.isAdmin ? "No links yet — add some in Admin." : "No services have been shared with you yet.";
    empty.hidden = false;
  }

  function filter() {
    const q = search.value.trim().toLowerCase();
    let shown = 0;
    for (const { section, list } of sections) {
      let n = 0;
      for (const li of list.children) {
        const hit = !q || li.firstChild.dataset.search.includes(q);
        li.hidden = !hit;
        if (hit) n++;
      }
      section.hidden = n === 0;
      shown += n;
    }
    if (sections.length) {
      empty.textContent = "No services match.";
      empty.hidden = shown !== 0;
    }
  }

  search.addEventListener("input", filter);
  search.addEventListener("keydown", (e) => {
    if (e.key === "Enter") grid.querySelector("li:not([hidden]) a.card")?.click();
    else if (e.key === "Escape") { search.value = ""; filter(); search.blur(); }
  });
  document.addEventListener("keydown", (e) => {
    if (e.key === "/" && document.activeElement !== search && !e.ctrlKey && !e.metaKey) {
      e.preventDefault();
      search.focus();
    }
  });
})().catch((err) => console.error(err));
