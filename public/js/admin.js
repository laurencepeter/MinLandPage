(async () => {
  "use strict";
  const { el, api, toast, topBar, iconTile, iconSrc } = Hub;

  const form = document.getElementById("link-form");
  const catSelect = document.getElementById("category");
  const newCat = document.getElementById("new-category");
  const picker = document.getElementById("icon-picker");
  const fileInput = document.getElementById("icon-file");
  const NEW = "__new__";

  let state = { links: [], categories: [], icons: [], builtinIcons: [], settings: {} };
  let editingId = null;
  let selectedIcon = "";
  let brandDraft = null;
  const brandForm = document.getElementById("brand-form");

  const [me, brand] = await Promise.all([api("/api/me"), Hub.loadBranding()]);
  document.getElementById("bar").replaceWith(topBar(me, "admin", brand));
  await reload();

  async function reload() {
    state = await api("/api/admin/data");
    renderCategorySelect();
    renderPicker();
    renderLinks();
    renderCategories();
    renderUploads();
    renderSettings();
    renderBranding();
  }

  // ---------- Form ----------
  function renderCategorySelect() {
    const current = catSelect.value;
    catSelect.replaceChildren(
      el("option", { value: "", text: "Choose a category…", disabled: true }),
      ...state.categories.map((c) => el("option", { value: String(c.id), text: c.name })),
      el("option", { value: NEW, text: "＋ New category…" })
    );
    catSelect.value = [...catSelect.options].some((o) => o.value === current) ? current : "";
    newCat.hidden = catSelect.value !== NEW;
  }

  catSelect.addEventListener("change", () => {
    newCat.hidden = catSelect.value !== NEW;
    if (!newCat.hidden) newCat.focus();
  });

  function renderPicker() {
    const opt = (value, label, child, cls = "") =>
      el("button", {
        type: "button", class: `icon-opt ${cls}`.trim(), title: label, "aria-label": label,
        "aria-pressed": String(selectedIcon === value),
        onclick: () => { selectedIcon = value; renderPicker(); },
      }, child);

    picker.replaceChildren(
      opt("", "No icon (shows first letter)", el("span", { text: "Aa" }), "none"),
      ...state.icons.map((i) => opt(`upload:${i.id}`, `Uploaded: ${i.name}`, el("img", { src: `/icons/${i.id}`, alt: "" }))),
      ...state.builtinIcons.map((f) => opt(f, f.replace(/\.svg$/, ""), el("img", { src: iconSrc(f), alt: "" }))),
      el("button", { type: "button", class: "icon-opt upload", title: "Upload icon", "aria-label": "Upload icon", text: "＋", onclick: () => fileInput.click() })
    );
  }

  fileInput.addEventListener("change", async () => {
    const file = fileInput.files[0];
    fileInput.value = "";
    if (!file) return;
    if (file.size > 1024 * 1024) return toast("Image too large (max 1 MB)", "error");
    try {
      const icon = await api(`/api/admin/icons?name=${encodeURIComponent(file.name)}`, { method: "POST", body: file, headers: { "Content-Type": "application/octet-stream" } });
      state.icons.unshift(icon);
      selectedIcon = `upload:${icon.id}`;
      renderPicker();
      renderUploads();
      toast("Icon uploaded");
    } catch (e) {
      toast(e.message, "error");
    }
  });

  function resetForm() {
    editingId = null;
    form.reset();
    selectedIcon = "";
    catSelect.value = "";
    newCat.hidden = true;
    document.getElementById("form-title").textContent = "Add link";
    document.getElementById("save").textContent = "Add link";
    renderPicker();
    renderLinks();
  }

  function editLink(l) {
    editingId = l.id;
    form.name.value = l.name;
    form.url.value = l.url;
    form.description.value = l.description;
    form.groups.value = l.groups.join(", ");
    form.sort.value = l.sort;
    catSelect.value = String(l.categoryId);
    newCat.hidden = true;
    selectedIcon = l.icon || "";
    document.getElementById("form-title").textContent = `Edit “${l.name}”`;
    document.getElementById("save").textContent = "Save changes";
    renderPicker();
    renderLinks();
    form.name.focus();
    form.scrollIntoView({ behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth", block: "start" });
  }

  document.getElementById("cancel").addEventListener("click", resetForm);

  form.addEventListener("submit", async (e) => {
    e.preventDefault();
    const payload = {
      name: form.name.value,
      url: form.url.value,
      description: form.description.value,
      icon: selectedIcon,
      groups: form.groups.value.split(",").map((s) => s.trim()).filter(Boolean),
      sort: form.sort.value,
    };
    if (catSelect.value === NEW) payload.newCategory = newCat.value;
    else payload.categoryId = catSelect.value;

    try {
      if (editingId) await api(`/api/admin/links/${editingId}`, { method: "PUT", json: payload });
      else await api("/api/admin/links", { method: "POST", json: payload });
      toast(editingId ? "Link updated" : "Link added");
      resetForm();
      await reload();
    } catch (err) {
      toast(err.message, "error");
    }
  });

  // ---------- Links list ----------
  function renderLinks() {
    const box = document.getElementById("links");
    document.getElementById("link-count").textContent = `(${state.links.length})`;
    const nodes = [];
    for (const c of state.categories) {
      const links = state.links.filter((l) => l.categoryId === c.id);
      if (!links.length) continue;
      nodes.push(el("div", { class: "list-group-title", text: c.name }));
      for (const l of links) {
        nodes.push(el("div", { class: `item ${editingId === l.id ? "editing" : ""}`.trim() },
          iconTile(l.icon, l.name, "sm"),
          el("div", { class: "text" },
            el("span", { class: "name", text: l.name }),
            el("span", { class: "host", text: l.url }),
            el("div", { class: "chips" },
              l.groups.length
                ? l.groups.map((g) => el("span", { class: "chip", text: g }))
                : el("span", { class: "chip everyone", text: "Everyone" }))),
          el("div", { class: "actions" },
            el("button", { class: "btn btn-sm", type: "button", text: "Edit", "aria-label": `Edit ${l.name}`, onclick: () => editLink(l) }),
            el("button", {
              class: "btn btn-sm btn-danger", type: "button", text: "Delete", "aria-label": `Delete ${l.name}`,
              onclick: async () => {
                if (!confirm(`Delete “${l.name}”?`)) return;
                try {
                  await api(`/api/admin/links/${l.id}`, { method: "DELETE" });
                  if (editingId === l.id) resetForm();
                  toast("Link deleted");
                  await reload();
                } catch (err) { toast(err.message, "error"); }
              },
            }))));
      }
    }
    box.replaceChildren(...(nodes.length ? nodes : [el("p", { class: "muted", text: "No links yet. Add one with the form." })]));
  }

  // ---------- Categories ----------
  function renderCategories() {
    const box = document.getElementById("cats");
    box.replaceChildren(...state.categories.map((c) => {
      const count = state.links.filter((l) => l.categoryId === c.id).length;
      const name = el("input", { class: "input", value: c.name, maxlength: "60", "aria-label": `Name for category ${c.name}` });
      const sort = el("input", { class: "input", type: "number", step: "1", value: String(c.sort), "aria-label": `Order for category ${c.name}` });
      return el("div", { class: "cat-row" },
        name, sort,
        el("button", {
          class: "btn btn-sm", type: "button", text: "Save",
          onclick: async () => {
            try {
              await api(`/api/admin/categories/${c.id}`, { method: "PUT", json: { name: name.value, sort: sort.value } });
              toast("Category saved");
              await reload();
            } catch (err) { toast(err.message, "error"); }
          },
        }),
        el("button", {
          class: "btn btn-sm btn-danger", type: "button", text: "Delete", disabled: count > 0,
          title: count ? `${count} link(s) still in this category` : "Delete category",
          onclick: async () => {
            if (!confirm(`Delete category “${c.name}”?`)) return;
            try {
              await api(`/api/admin/categories/${c.id}`, { method: "DELETE" });
              toast("Category deleted");
              await reload();
            } catch (err) { toast(err.message, "error"); }
          },
        }));
    }));
  }

  document.getElementById("cat-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const input = e.target.name;
    try {
      await api("/api/admin/categories", { method: "POST", json: { name: input.value } });
      input.value = "";
      toast("Category added");
      await reload();
    } catch (err) { toast(err.message, "error"); }
  });

  // ---------- Uploaded icons ----------
  function renderUploads() {
    const box = document.getElementById("uploads");
    if (!state.icons.length) return box.replaceChildren(el("p", { class: "muted", text: "None yet — use ＋ in the icon picker." }));
    box.replaceChildren(...state.icons.map((i) =>
      el("div", { class: "upload-item" },
        iconTile(`upload:${i.id}`, i.name, "sm"),
        el("span", { text: i.name, title: `${i.name} · ${Math.ceil(i.size / 1024)} KB` }),
        el("button", {
          class: "btn btn-sm btn-danger", type: "button", text: "✕", "aria-label": `Delete icon ${i.name}`,
          onclick: async () => {
            if (!confirm(`Delete icon “${i.name}”?`)) return;
            try {
              await api(`/api/admin/icons/${i.id}`, { method: "DELETE" });
              if (selectedIcon === `upload:${i.id}`) selectedIcon = "";
              toast("Icon deleted");
              await reload();
            } catch (err) { toast(err.message, "error"); }
          },
        }))));
  }

  // ---------- Branding ----------

  function renderBranding() {
    brandDraft ??= { ...state.branding };
    brandForm.ministryName.value = brandDraft.ministryName || "";
    for (const slot of ["logo", "coatOfArms"]) {
      const box = brandForm.querySelector(`[data-slot="${slot}"]`);
      const preview = box.querySelector(".brand-preview");
      const ref = brandDraft[slot];
      const m = ref && /^upload:(\d+)$/.exec(ref);
      preview.replaceChildren(m
        ? el("img", { src: `/icons/${m[1]}`, alt: slot === "logo" ? "Ministry logo preview" : "Coat of arms preview" })
        : el("span", { class: "muted", text: "None" }));
      box.querySelector(".brand-remove").hidden = !ref;
    }
  }

  brandForm.ministryName.addEventListener("input", (e) => { brandDraft.ministryName = e.target.value; });

  brandForm.addEventListener("click", (e) => {
    const box = e.target.closest("[data-slot]");
    if (!box) return;
    const slot = box.dataset.slot;
    if (e.target.closest(".brand-upload")) box.querySelector("input[type=file]").click();
    if (e.target.closest(".brand-remove")) { brandDraft[slot] = null; renderBranding(); }
  });

  brandForm.addEventListener("change", async (e) => {
    if (e.target.type !== "file") return;
    const slot = e.target.closest("[data-slot]").dataset.slot;
    const file = e.target.files[0];
    e.target.value = "";
    if (!file) return;
    if (file.size > 1024 * 1024) return toast("Image too large (max 1 MB)", "error");
    try {
      const icon = await api(`/api/admin/icons?name=${encodeURIComponent(file.name)}`, { method: "POST", body: file, headers: { "Content-Type": "application/octet-stream" } });
      state.icons.unshift(icon);
      brandDraft[slot] = `upload:${icon.id}`;
      renderBranding();
      renderPicker();
      renderUploads();
      toast("Image uploaded — click Save branding to apply");
    } catch (err) { toast(err.message, "error"); }
  });

  brandForm.addEventListener("submit", async (e) => {
    e.preventDefault();
    try {
      brandDraft.ministryName = brandForm.ministryName.value;
      state.branding = await api("/api/admin/branding", { method: "PUT", json: brandDraft });
      brandDraft = { ...state.branding };
      toast("Branding saved");
      setTimeout(() => location.reload(), 600);
    } catch (err) { toast(err.message, "error"); }
  });

  // ---------- Settings ----------
  function renderSettings() {
    const box = document.getElementById("show-locked");
    box.checked = !!state.settings.showLocked;
  }
  document.getElementById("show-locked").addEventListener("change", async (e) => {
    try {
      await api("/api/admin/settings", { method: "PUT", json: { showLocked: e.target.checked } });
      toast(e.target.checked ? "Locked services now shown greyed out" : "Locked services now hidden");
    } catch (err) {
      e.target.checked = !e.target.checked;
      toast(err.message, "error");
    }
  });
})().catch((err) => {
  console.error(err);
  Hub.toast(err.message || "Failed to load admin data", "error");
});
