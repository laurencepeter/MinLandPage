(() => {
  "use strict";
  const params = new URLSearchParams(location.search);
  document.getElementById("theme").append(Hub.a11yButton(), Hub.themeButton());

  const returnTo = params.get("returnTo");
  if (returnTo && returnTo.startsWith("/") && !returnTo.startsWith("//")) {
    document.getElementById("signin").href = `/auth/login?returnTo=${encodeURIComponent(returnTo)}`;
  }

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
