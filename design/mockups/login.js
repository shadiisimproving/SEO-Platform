/* The sign-in page, and the first-login password change. It talks only to /api/auth. */
(() => {
  "use strict";
  const $ = (id) => document.getElementById(id);
  let csrf = "";
  // French when the app was last used in French (its choice is kept in this browser).
  const fr = document.documentElement.lang === "fr";
  const FR = {
    "Sign in": "Connexion", "Username or email": "Nom d'utilisateur ou e-mail", "Password": "Mot de passe",
    "Forgot password?": "Mot de passe oublié ?", "Reset your password": "Réinitialiser le mot de passe", "Email me a link": "M'envoyer un lien", "Back to sign in": "Retour à la connexion",
    "We'll email you a link to choose a new one.": "Nous vous enverrons un lien pour en choisir un nouveau.", "Enter your username or email.": "Saisissez votre nom d'utilisateur ou votre e-mail.",
    "Check your email": "Consultez vos e-mails", "If this account has an email address, a link is on its way. It works for 30 minutes. Nothing after a few minutes? Check spam, or ask your admin.": "Si ce compte a une adresse e-mail, un lien est en route. Il marche pendant 30 minutes. Rien après quelques minutes ? Regardez les indésirables ou demandez à votre admin.",
    "Save and sign in": "Enregistrer et se connecter", "Ask for a new link": "Demander un nouveau lien", "This link has expired or was already used. Ask for a new one.": "Ce lien a expiré ou a déjà servi. Demandez-en un nouveau.",
    "Show password": "Afficher le mot de passe", "Hide password": "Masquer le mot de passe", "Use at least 10 characters.": "Utilisez au moins 10 caractères.",
    "Wrong current password.": "Mot de passe actuel incorrect.", "Choose a different password.": "Choisissez un mot de passe différent.", "Password too long.": "Mot de passe trop long.",
    "Temporary password": "Mot de passe temporaire", "New password": "Nouveau mot de passe", "At least 10 characters.": "Au moins 10 caractères.", "Save and continue": "Enregistrer et continuer",
    "Choose your password": "Choisissez votre mot de passe", "Your temporary password only works once.": "Votre mot de passe temporaire ne sert qu'une fois.",
    "Enter your username and password.": "Saisissez votre nom d'utilisateur et votre mot de passe.", "That didn't work. Try again.": "Cela n'a pas marché. Réessayez.",
    "Can't reach the app. Check it's running, then try again.": "L'application est injoignable. Vérifiez qu'elle tourne, puis réessayez.",
    "Wrong username or password, or too many tries: wait 15 minutes.": "Nom d'utilisateur ou mot de passe incorrect, ou trop d'essais : attendez 15 minutes.",
  };
  const t = (text) => (fr && FR[text]) || text;
  if (fr) {
    document.title = `${t("Sign in")} · SEO Command Center`;
    [["title", "Sign in"], ["go", "Sign in"], ["l-email", "Username or email"], ["l-password", "Password"], ["forgot", "Forgot password?"], ["l-who", "Username or email"], ["ask-go", "Email me a link"], ["l-fresh", "New password"], ["l-help2", "At least 10 characters."], ["reset-go", "Save and sign in"], ["again", "Ask for a new link"], ["current-label", "Temporary password"], ["l-next", "New password"], ["l-help", "At least 10 characters."], ["l-save", "Save and continue"]]
      .forEach(([id, words]) => { if ($(id)) $(id).textContent = t(words); });
    document.querySelectorAll("[data-back]").forEach((b) => { b.textContent = t("Back to sign in"); });
  }
  // The eye: shows what's typed, and says which way it is.
  const EYE = '<path d="M2.062 12.348a1 1 0 0 1 0-.696 10.75 10.75 0 0 1 19.876 0 1 1 0 0 1 0 .696 10.75 10.75 0 0 1-19.876 0"/><circle cx="12" cy="12" r="3"/>';
  const drawEye = (button, shown) => {
    button.innerHTML = `<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${EYE}${shown ? '<path d="M3 3l18 18"/>' : ""}</svg>`;
    button.setAttribute("aria-label", t(shown ? "Hide password" : "Show password"));
    button.title = t(shown ? "Hide password" : "Show password");
  };
  document.querySelectorAll("[data-eye]").forEach((button) => {
    button.removeAttribute("aria-pressed"); // the name itself changes
    drawEye(button, false);
    button.addEventListener("click", () => {
      const input = button.parentElement.querySelector("input"), shown = input.type === "password";
      input.type = shown ? "text" : "password"; drawEye(button, shown); input.focus();
    });
  });
  const fail = (text) => { $("err").textContent = t(text); $("err").hidden = !text; };
  async function send(path, body) {
    let reply;
    try {
      reply = await fetch(`api/auth/${path}`, { method: "POST", credentials: "same-origin", headers: { "Content-Type": "application/json", "X-CSRF-Token": csrf }, body: JSON.stringify(body) });
    } catch { throw new Error("Can't reach the app. Check it's running, then try again."); }
    const data = await reply.json().catch(() => ({}));
    if (!reply.ok) throw new Error(data.error || "That didn't work. Try again.");
    return data;
  }
  function show(id, title, sub) {
    ["sign-in", "change", "ask", "sent", "reset"].forEach((x) => { $(x).hidden = x !== id; });
    $("title").textContent = t(title); $("sub").textContent = t(sub); fail("");
  }
  function askForNewPassword(known) {
    show("change", "Choose your password", "Your temporary password only works once.");
    if (known) { $("current").value = known; $("current").closest(".field").hidden = true; $("next").focus(); } else $("current").focus();
  }
  /* Back to where the person was going: the screen in the address (kept through the server's redirect), or the one the
     app noted when the session ended. Only an address inside the app. */
  function returnTo() {
    let hash = location.hash;
    try { hash = hash || sessionStorage.getItem("seocc-return") || ""; sessionStorage.removeItem("seocc-return"); } catch { /* private mode */ }
    return /^#[\w/%?=&.:+~,-]*$/.test(hash) ? hash : "";
  }
  const enter = () => location.replace(`./${returnTo()}`);
  $("sign-in").addEventListener("submit", async (e) => {
    e.preventDefault(); fail("");
    const email = $("email").value.trim(), password = $("password").value;
    if (!email || !password) { fail("Enter your username and password."); return; }
    $("go").disabled = true;
    try {
      const data = await send("login", { email, password });
      csrf = data.csrf;
      if (data.user.must_change_password) askForNewPassword(password); else enter();
    } catch (err) { fail(err.message); $("password").value = ""; $("password").focus(); } finally { $("go").disabled = false; }
  });
  $("change").addEventListener("submit", async (e) => {
    e.preventDefault(); fail("");
    if (e.submitter) e.submitter.disabled = true; // a second click would be refused: the first has already changed the session
    try { await send("password", { current: $("current").value, new: $("next").value }); enter(); } catch (err) { fail(err.message); $("next").focus(); } finally { if (e.submitter) e.submitter.disabled = false; }
  });
  // Forgotten password: ask for the emailed link, then choose a new one from it.
  const forgot = () => { show("ask", "Reset your password", "We'll email you a link to choose a new one."); $("who").value = $("email").value.trim(); $("who").focus(); };
  $("forgot").addEventListener("click", forgot);
  $("again").addEventListener("click", forgot);
  document.querySelectorAll("[data-back]").forEach((b) => b.addEventListener("click", () => { show("sign-in", "Sign in", "SEO Command Center"); $("email").focus(); }));
  $("ask").addEventListener("submit", async (e) => {
    e.preventDefault(); fail("");
    const email = $("who").value.trim();
    if (!email) { fail("Enter your username or email."); $("who").focus(); return; }
    $("ask-go").disabled = true;
    try {
      await send("forgot", { email, lang: fr ? "fr" : "en" });
      show("sent", "Check your email", "SEO Command Center");
      // The same words whether or not the account exists.
      $("sent-words").textContent = t("If this account has an email address, a link is on its way. It works for 30 minutes. Nothing after a few minutes? Check spam, or ask your admin.");
      $("sent-words").focus();
    } catch (err) { fail(err.message); } finally { $("ask-go").disabled = false; }
  });
  let token = "";
  function readLink() {
    const found = /^#reset=([\w-]+)$/.exec(location.hash);
    if (!found) return;
    token = found[1];
    history.replaceState(null, "", location.pathname); // the secret doesn't stay in the address bar or the history
    show("reset", "Choose your password", "SEO Command Center"); $("fresh").focus();
  }
  $("reset").addEventListener("submit", async (e) => {
    e.preventDefault(); fail("");
    $("reset-go").disabled = true;
    try { await send("reset", { token, new: $("fresh").value }); enter(); } catch (err) { fail(err.message); $("fresh").focus(); } finally { $("reset-go").disabled = false; }
  });
  window.addEventListener("hashchange", readLink);
  readLink();
  // Sent here with a temporary password still to change, by a session that's already signed in.
  if (new URLSearchParams(location.search).has("change")) {
    fetch("api/auth/me").then((r) => (r.ok ? r.json() : null)).then((me) => { if (me?.user?.must_change_password) { csrf = me.csrf; askForNewPassword(""); } });
  }
})();
