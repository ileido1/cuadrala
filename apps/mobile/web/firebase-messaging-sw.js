/* global firebase, importScripts */

(() => {
  const fallbackRoute = '/avisos';
  const firebaseConfig = self.__FIREBASE_WEB_CONFIG__;
  const isSafeId = (value) =>
    typeof value === 'string' && /^[A-Za-z0-9_-]+$/.test(value);

  const routeForPayload = (data = {}) => {
    const eventType = data.eventType;
    const matchId = data.matchId;
    const tournamentId = data.tournamentId;

    const tournamentEvents = new Set([
      'TOURNAMENT_REGISTRATION_RECEIVED',
      'TOURNAMENT_REGISTRATION_CONFIRMED',
      'TOURNAMENT_SCHEDULE_PUBLISHED',
      'TOURNAMENT_STARTED',
      'TOURNAMENT_MATCH_NEEDS_ATTENTION',
    ]);
    if (tournamentEvents.has(eventType) && isSafeId(tournamentId)) {
      return `/tournaments/${tournamentId}?invitation=pending`;
    }
    if (eventType === 'QUICK_MATCH_PROPOSAL') {
      const sportId = data.sportId;
      const categoryId = data.categoryId;
      const targetDate = data.targetDate;
      const slots = data.slots;
      if (
        data.kind === 'QUEUE_DEMAND' &&
        isSafeId(sportId) &&
        isSafeId(categoryId) &&
        typeof targetDate === 'string' &&
        /^\d{4}-\d{2}-\d{2}$/.test(targetDate) &&
        typeof slots === 'string' &&
        /^(MORNING|AFTERNOON|EVENING)(,(MORNING|AFTERNOON|EVENING))*$/.test(slots)
      ) {
        return `/quick-match?join=1&sportId=${sportId}&categoryId=${categoryId}&date=${targetDate}&slots=${slots}`;
      }
      return '/quick-match';
    }
    if (!isSafeId(matchId)) return fallbackRoute;

    switch (eventType) {
      case 'CHAT_MESSAGE':
        return `/matches/${matchId}/chat`;
      case 'MATCH_PLAYER_JOINED':
      case 'MATCH_SLOT_OPENED':
      case 'PAYMENT_CONFIRMED':
      case 'PAYMENT_PENDING':
      case 'MATCH_CANCELLED':
        return `/matches/${matchId}`;
      default:
        return fallbackRoute;
    }
  };

  const isSafeRoute = (value) =>
    value === fallbackRoute ||
    value === '/quick-match' ||
    /^\/quick-match\?join=1&sportId=[A-Za-z0-9_-]+&categoryId=[A-Za-z0-9_-]+&date=\d{4}-\d{2}-\d{2}&slots=(?:MORNING|AFTERNOON|EVENING)(?:(?:,|%2C)(?:MORNING|AFTERNOON|EVENING))*$/.test(
      value,
    ) ||
    /^\/matches\/[A-Za-z0-9_-]+(?:\/chat)?$/.test(value) ||
    /^\/tournaments\/[A-Za-z0-9_-]+\?invitation=pending$/.test(value);

  self.addEventListener('install', () => {
    if (typeof self.skipWaiting === 'function') self.skipWaiting();
  });

  self.addEventListener('activate', (event) => {
    if (typeof self.clients?.claim === 'function') {
      event.waitUntil(self.clients.claim());
    }
  });

  self.addEventListener('notificationclick', (event) => {
    if (typeof event.stopImmediatePropagation === 'function') {
      event.stopImmediatePropagation();
    }
    event.notification.close();
    const fcmLink = event.notification.data?.FCM_MSG?.fcmOptions?.link;
    let routeFromFcmLink;
    if (typeof fcmLink === 'string') {
      try {
        const parsed = new URL(fcmLink);
        if (parsed.hash && parsed.hash.startsWith('#/')) {
          routeFromFcmLink = parsed.hash.slice(1);
        }
      } catch {
        // ignore invalid URL
      }
    }
    const rawUrl =
      event.notification.data?.url ??
      (event.notification.data?.FCM_MSG?.data
        ? routeForPayload(event.notification.data.FCM_MSG.data)
        : undefined) ??
      routeFromFcmLink;
    const route = isSafeRoute(rawUrl) ? rawUrl : fallbackRoute;

    event.waitUntil(
      self.clients.matchAll({type: 'window', includeUncontrolled: true}).then((clients) => {
        // Flutter Web usa HashUrlStrategy por defecto (`/#/...`); sin `#`, GoRouter cae en `/home`.
        const destination = new URL(`/#${route}`, self.location.origin).href;
        for (const client of clients) {
          if (typeof client.url === 'string' && client.url.startsWith(self.location.origin)) {
            if (typeof client.postMessage === 'function') {
              client.postMessage({type: 'CUADRALA_NAVIGATE', route});
            }
            if ('focus' in client) {
              return Promise.resolve(client.focus()).catch(() => self.clients.openWindow(destination));
            }
          }
        }
        return self.clients.openWindow(destination);
      }),
    );
  });

  const requiredConfigKeys = ['apiKey', 'appId', 'messagingSenderId', 'projectId'];
  if (!firebaseConfig || !requiredConfigKeys.every((key) => firebaseConfig[key])) return;

  importScripts(
    'https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js',
    'https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js',
  );

  firebase.initializeApp(firebaseConfig);
  firebase.messaging().onBackgroundMessage((payload) => {
    const notification = payload.notification || {};
    const data = payload.data || {};
    const tag = data.eventType
      ? `${data.eventType}:${data.matchId || data.tournamentId || data.categoryId || 'default'}`
      : undefined;
    return self.registration.showNotification(notification.title || 'Cuádrala', {
      body: notification.body || 'Tienes una nueva notificación',
      ...(tag ? {tag} : {}),
      data: {url: routeForPayload(data)},
    });
  });
})();
