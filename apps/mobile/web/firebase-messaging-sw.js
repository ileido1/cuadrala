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

  self.addEventListener('notificationclick', (event) => {
    event.notification.close();
    const rawUrl =
      event.notification.data?.url ??
      (event.notification.data?.FCM_MSG?.data
        ? routeForPayload(event.notification.data.FCM_MSG.data)
        : undefined);
    const route = isSafeRoute(rawUrl) ? rawUrl : fallbackRoute;

    event.waitUntil(
      self.clients.matchAll({type: 'window', includeUncontrolled: true}).then((clients) => {
        // Flutter Web usa HashUrlStrategy por defecto (`/#/...`); sin `#`, GoRouter cae en `/home`.
        const destination = new URL(`/#${route}`, self.location.origin).href;
        for (const client of clients) {
          if (client.url === destination && 'focus' in client) return client.focus();
        }
        for (const client of clients) {
          if (
            typeof client.url === 'string' &&
            client.url.startsWith(self.location.origin) &&
            'navigate' in client &&
            'focus' in client
          ) {
            return client.navigate(destination).then(() => client.focus());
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
    return self.registration.showNotification(notification.title || 'Cuádrala', {
      body: notification.body || 'Tenés una nueva notificación',
      data: {url: routeForPayload(payload.data)},
    });
  });
})();
