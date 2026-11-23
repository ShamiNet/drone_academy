(() => {
  const supported = window.isSecureContext && 'serviceWorker' in navigator &&
    'PushManager' in window && 'Notification' in window;
  let registration;
  const ready = () => registration ??= navigator.serviceWorker
    .register('/academy-push-worker.js').then(() => navigator.serviceWorker.ready)
    .catch((error) => { registration = undefined; throw error; });
  if (supported) ready().catch(() => {});
  const encode = (value) => value ? JSON.stringify(value.toJSON()) : '';
  window.academyBrowserPush = {
    supported: () => supported,
    async current() {
      return supported ? encode(await (await ready()).pushManager.getSubscription()) : '';
    },
    async enable(key) {
      if (!supported) throw new Error('unsupported');
      if (await Notification.requestPermission() !== 'granted') throw new Error('permission-denied');
      const reg = await ready();
      const existing = await reg.pushManager.getSubscription();
      if (existing) return encode(existing);
      const base64 = key.replace(/-/g, '+').replace(/_/g, '/');
      const bytes = Uint8Array.from(atob(base64), (ch) => ch.charCodeAt(0));
      return encode(await reg.pushManager.subscribe({userVisibleOnly: true, applicationServerKey: bytes}));
    },
    async disable() {
      if (!supported) return;
      const reg = await ready();
      await (await reg.pushManager.getSubscription())?.unsubscribe();
      for (const notification of await reg.getNotifications()) notification.close();
    },
    consumeInboxLink() {
      const url = new URL(window.location.href);
      if (url.searchParams.get('academyInbox') !== '1') return false;
      url.searchParams.delete('academyInbox');
      window.history.replaceState(window.history.state, '', url);
      return true;
    },
  };
})();
