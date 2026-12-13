// A re-signed app can't claim Spotify's universal links, so Safari keeps them for the web player. The app
// still answers spotify: URIs: a link to something it can show is handed over before the page loads.
// Shared short links (spotify.link) are redirected by their server to open.spotify.com, so they end up here too.
(() => {
  const TYPES = new Set(["track", "album", "playlist", "artist", "show", "episode", "user"]);

  function uriFor(url) {
    const parts = url.pathname.split("/").filter(Boolean);
    if (parts[0] && parts[0].startsWith("intl-")) parts.shift();
    if (parts[0] === "embed") parts.shift();
    // Older links keep a playlist under its owner: /user/<name>/playlist/<id>.
    if (parts[0] === "user" && parts[2] === "playlist") parts.splice(0, 2);
    const [type, id] = parts;
    if (!TYPES.has(type) || !id) return null;
    if (type === "user") return `spotify:user:${id}`;
    return /^[A-Za-z0-9]{22}$/.test(id) ? `spotify:${type}:${id}` : null;
  }

  // A reload or a step back is someone who turned the app down and wants the web player.
  const navigation = performance.getEntriesByType ? performance.getEntriesByType("navigation")[0] : null;
  if (navigation && navigation.type !== "navigate") return;

  // Campaign links (Wrapped's "Open in app") land on the link service's page instead, which sends a phone
  // without Spotify to the App Store once it loads. Its target isn't on that page, so the app opens on Home.
  if (location.hostname.endsWith(".app.link")) {
    addEventListener("load", (event) => {
      const page = Array.from(document.scripts, (script) => script.textContent).join("\n");
      if (!/apps\.apple\.com|itms-apps/.test(page)) return;
      event.stopImmediatePropagation();
      location.replace("spotify:home");
    }, true);
    return;
  }

  const uri = uriFor(location);
  if (uri) location.replace(uri);
})();
