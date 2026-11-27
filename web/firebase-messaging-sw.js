importScripts("https://www.gstatic.com/firebasejs/11.6.0/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/11.6.0/firebase-messaging-compat.js");

firebase.initializeApp({
  apiKey: "AIzaSyDaa8ajBhX16fckOCI0x2CVfzvUnrbPNT4",
  authDomain: "trucks-9ba6d.firebaseapp.com",
  databaseURL: "https://trucks-9ba6d-default-rtdb.firebaseio.com",
  projectId: "trucks-9ba6d",
  storageBucket: "trucks-9ba6d.firebasestorage.app",
  messagingSenderId: "674897217546",
  appId: "1:674897217546:web:d4f380d2cedc35617777f3",
  measurementId: "G-GPK22PCK0C"
});

const messaging = firebase.messaging();

// Handle background web push notifications with Haujzo Pro branding
messaging.onBackgroundMessage(function (payload) {
  const notification = payload.notification || {};
  const data = payload.data || {};
  const title = notification.title || data.title || "Haujzo Pro Alert";
  const body = notification.body || data.message || data.body || "You have a new freight dispatch update.";
  const targetUrl = data.route || data.url || "/";

  const options = {
    body: body,
    icon: "/icons/Icon-192.png",
    badge: "/icons/Icon-192.png",
    image: notification.image || undefined,
    tag: data.tag || data.bookingId || "haujzo-pro-notification",
    renotify: true,
    requireInteraction: data.type === "job" || data.type === "freight",
    data: {
      url: targetUrl,
      ...data
    }
  };

  return self.registration.showNotification(title, options);
});

// Focus existing tab or open Haujzo Pro when user clicks a browser notification
self.addEventListener("notificationclick", function (event) {
  event.notification.close();
  const targetUrl = (event.notification.data && event.notification.data.url) || "/";

  event.waitUntil(
    clients.matchAll({ type: "window", includeUncontrolled: true }).then(function (clientList) {
      for (const client of clientList) {
        if ("focus" in client) {
          client.focus();
          if (targetUrl && targetUrl !== "/" && "navigate" in client) {
            client.navigate(targetUrl).catch(function () {});
          }
          return;
        }
      }
      if (clients.openWindow) {
        return clients.openWindow(targetUrl);
      }
    })
  );
});
