// The phone app's service worker (scope /app/): shows push notifications sent by the server (seo/notifications/push.py)
// and opens the right screen when one is tapped. It keeps nothing offline: the app always asks the server.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));

self.addEventListener("push", (event) => {
  let data = {};
  try { data = event.data ? event.data.json() : {}; } catch { data = { title: event.data && event.data.text() }; }
  const title = data.title || "SEO Command Center";
  event.waitUntil(self.registration.showNotification(title, {
    body: data.body || "",
    tag: data.tag || undefined, // a newer alert about the same thing replaces the older one
    icon: "icons/Icon-192.png",
    badge: "icons/Icon-maskable-192.png",
    data: { link: data.link || "/today" },
  }));
});

self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const link = (event.notification.data && event.notification.data.link) || "/today";
  const target = new URL(link.replace(/^\//, ""), self.registration.scope).href; // /app/<link>
  event.waitUntil((async () => {
    const open = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of open) {
      if (client.url.startsWith(self.registration.scope)) {
        await client.focus();
        if ("navigate" in client) return client.navigate(target);
        return undefined;
      }
    }
    return self.clients.openWindow(target);
  })());
});
