import { notificationContentForTypeSV } from '../../domain/notifications/notification_content.js';
import type { NotificationDeliveryRepository } from '../../domain/ports/notification_delivery_repository.js';

function resolveNotificationBodySV(
  _type: string,
  _payload: unknown,
  _fallback: string,
): string {
  if (_type !== 'CHAT_MESSAGE' || _payload === null || typeof _payload !== 'object') {
    return _fallback;
  }
  const P = _payload as Record<string, unknown>;
  const NAME =
    typeof P.senderDisplayName === 'string' && P.senderDisplayName.trim().length > 0
      ? P.senderDisplayName.trim()
      : null;
  const PREVIEW =
    typeof P.textPreview === 'string' && P.textPreview.trim().length > 0
      ? P.textPreview.trim()
      : null;
  if (NAME !== null && PREVIEW !== null) {
    return `${NAME}: ${PREVIEW}`;
  }
  if (PREVIEW !== null) {
    return PREVIEW;
  }
  return _fallback;
}

/**
 * A dónde lleva tocar la notificación.
 *
 * Antes era siempre `/matches/${matchId}`, porque todo evento era de un
 * partido. Con los eventos de torneo ese link llevaba a ninguna parte.
 */
function deepLinkForEventSV(_event: {
  type: string;
  matchId: string | null;
  tournamentId: string | null;
  categoryId: string;
  payload: unknown;
}): string | null {
  if (_event.type === 'QUICK_MATCH_PROPOSAL') {
    const P = _event.payload !== null && typeof _event.payload === 'object' ? (_event.payload as Record<string, unknown>) : {};
    if (
      P.kind === 'QUEUE_DEMAND' &&
      typeof P.sportId === 'string' &&
      typeof P.targetDate === 'string' &&
      Array.isArray(P.slots) &&
      P.slots.length > 0
    ) {
      const SLOTS = P.slots.filter((_s): _s is string => typeof _s === 'string').join(',');
      if (SLOTS.length > 0) {
        return `/quick-match?join=1&sportId=${encodeURIComponent(P.sportId)}&categoryId=${encodeURIComponent(_event.categoryId)}&date=${encodeURIComponent(P.targetDate)}&slots=${encodeURIComponent(SLOTS)}`;
      }
    }
    return '/quick-match';
  }
  if (_event.tournamentId !== null) return `/tournaments/${_event.tournamentId}`;
  if (_event.matchId !== null) return `/matches/${_event.matchId}`;
  return null;
}

export class ListMyInAppNotificationsUseCase {
  constructor(private readonly _notificationDeliveryRepository: NotificationDeliveryRepository) {}

  async executeSV(_dto: {
    actorUserId: string;
    status: 'unread' | 'all';
    page: number;
    limit: number;
  }): Promise<{
    items: Array<{
      deliveryId: string;
      createdAt: Date;
      sentAt: Date | null;
      readAt: Date | null;
      type: string;
      title: string;
      body: string;
      deepLink: string | null;
      event: { type: string; matchId: string | null; tournamentId: string | null; categoryId: string; payload: unknown };
    }>;
    pageInfo: { page: number; limit: number; total: number };
  }> {
    const PAGE = Math.max(1, _dto.page);
    const LIMIT = Math.min(100, Math.max(1, _dto.limit));

    const RES = await this._notificationDeliveryRepository.listInAppByUserSV({
      userId: _dto.actorUserId,
      status: _dto.status,
      page: PAGE,
      limit: LIMIT,
    });

    return {
      items: RES.items.map((_n) => {
        const CONTENT = notificationContentForTypeSV(_n.event.type, _n.event.payload);
        const BODY = resolveNotificationBodySV(_n.event.type, _n.event.payload, CONTENT.body);
        return {
          deliveryId: _n.deliveryId,
          createdAt: _n.createdAt,
          sentAt: _n.sentAt,
          readAt: _n.readAt,
          type: _n.event.type,
          title: CONTENT.title,
          body: BODY,
          deepLink: deepLinkForEventSV(_n.event),
          event: _n.event,
        };
      }),
      pageInfo: { page: PAGE, limit: LIMIT, total: RES.total },
    };
  }
}

