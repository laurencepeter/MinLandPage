(() => {
  "use strict";
  const params = new URLSearchParams(location.search);
  document.getElementById("theme").append(Hub.a11yButton(), Hub.themeButton());

  const returnTo = params.get("returnTo");
  if (returnTo && returnTo.startsWith("/") && !returnTo.startsWith("//")) {
    document.getElementById("signin").href = `/auth/login?returnTo=${encodeURIComponent(returnTo)}`;
  }

  Hub.loadBranding().then((b) => {
    if (b.ministryName) {
      document.getElementById("ministry").textContent = b.ministryName;
      document.title = `Sign in · ${b.ministryName}`;
    }
    if (b.coatOfArms) {
      const img = document.getElementById("coat");
      img.src = b.coatOfArms;
      img.alt = b.ministryName ? `Coat of arms — ${b.ministryName}` : "Coat of arms";
      img.hidden = false;
    }
    if (b.logo) {
      const img = document.getElementById("org-logo");
      img.src = b.logo;
      img.alt = b.ministryName ? `${b.ministryName} logo` : "Ministry logo";
      img.hidden = false;
    }
    document.getElementById("org").hidden = !(b.ministryName || b.coatOfArms);
  });

  const messages = {
    denied: "Sign-in failed or was cancelled. Try again.",
    expired: "Your sign-in took too long. Try again.",
  };
  const msg = messages[params.get("error")];
  if (msg) {
    const a = document.getElementById("alert");
    a.textContent = msg;
    a.hidden = false;
  }
})();
