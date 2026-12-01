// Push notifications for the web app (the iPhone home-screen app, or any browser). The Flutter app calls these through
// window.seoccPush (lib/core/push_web.dart). On iPhone, notifications only work once the app is on the Home Screen
// (iOS 16.4+), and the permission must be asked after a tap.
(function () {
  const supported = () => "serviceWorker" in navigator && "PushManager" in window && "Notification" in window;
  const worker = () => navigator.serviceWorker.register("push-sw.js", { scope: "./" });
  const keyBytes = (b64) => {
    const pad = "=".repeat((4 - (b64.length % 4)) % 4);
    const raw = atob((b64 + pad).replace(/-/g, "+").replace(/_/g, "/"));
    return Uint8Array.from(raw, (c) => c.charCodeAt(0));
  };
  // Standalone = opened from the Home Screen icon (iPhone needs this for push).
  const standalone = () => window.matchMedia("(display-mode: standalone)").matches || window.navigator.standalone === true;
  if (supported()) worker().catch(() => {});

  window.seoccPush = {
    // "unsupported" | "needs-home-screen" | "default" | "granted" | "denied"
    state() {
      if (!supported()) return /iPhone|iPad/.test(navigator.userAgent) && !standalone() ? "needs-home-screen" : "unsupported";
      return Notification.permission;
    },
    // Asks permission (must follow a tap), subscribes with the server's key, returns the subscription as JSON text.
    async subscribe(serverKey) {
      const permission = await Notification.requestPermission();
      if (permission !== "granted") throw new Error(permission);
      const reg = await worker();
      await navigator.serviceWorker.ready;
      let sub = await reg.pushManager.getSubscription();
      if (!sub) sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: keyBytes(serverKey) });
      return JSON.stringify(sub.toJSON());
    },
    // The current subscription's endpoint, or "".
    async current() {
      if (!supported()) return "";
      const reg = await navigator.serviceWorker.getRegistration("./");
      const sub = reg && (await reg.pushManager.getSubscription());
      return sub ? sub.endpoint : "";
    },
    async unsubscribe() {
      const reg = await navigator.serviceWorker.getRegistration("./");
      const sub = reg && (await reg.pushManager.getSubscription());
      if (!sub) return "";
      const endpoint = sub.endpoint;
      await sub.unsubscribe();
      return endpoint;
    },
  };
})();
