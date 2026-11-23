self.addEventListener('install', (event) => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

self.addEventListener('push', (event) => {
  let data;
  try { data = event.data?.json(); } catch { return; }
  if (typeof data?.id !== 'string' || !/^[\w-]{1,200}$/.test(data.id)) return;
  const test = data.id.startsWith('test-');
  const urgent = data.urgent === true;
  event.waitUntil(self.registration.showNotification(urgent ? 'نداء عاجل من أكاديمية الدرون' : 'أكاديمية الدرون', {
    body: test ? 'وصل إشعار الاختبار إلى هذا المتصفح.' : urgent ? 'المشرف العام يطلب حضورك. افتح الإشعار للتفاصيل.' : 'لديك إشعار جديد في صندوق الأكاديمية.',
    ...(urgent ? {requireInteraction: true, vibrate: [0, ...Array.from({length: 25}, () => [800, 400]).flat()]} : {}),
    tag: 'academy-' + data.id,
    icon: '/icons/Icon-192.png',
    badge: '/icons/Icon-192.png',
    lang: 'ar',
    dir: 'rtl',
  }));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(self.clients.openWindow('/?academyInbox=1'));
});
