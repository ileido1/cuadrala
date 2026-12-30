import { CreateQuickMatchProposalNotificationEventUseCase } from '../../application/use_cases/create_quick_match_proposal_notification_event.use_case.js';
import { CreateMatchResultReminderNotificationEventUseCase } from '../../application/use_cases/create_match_result_reminder_notification_event.use_case.js';
import { CreateMatchCancelledNotificationEventUseCase } from '../../application/use_cases/create_match_cancelled_notification_event.use_case.js';
import { CreateChatMessageNotificationEventUseCase } from '../../application/use_cases/create_chat_message_notification_event.use_case.js';
import { CreatePaymentPendingNotificationEventUseCase } from '../../application/use_cases/create_payment_pending_notification_event.use_case.js';
import { CreateMatchPlayerJoinedNotificationEventUseCase } from '../../application/use_cases/create_match_player_joined_notification_event.use_case.js';
import { CreatePaymentConfirmedNotificationEventUseCase } from '../../application/use_cases/create_payment_confirmed_notification_event.use_case.js';
import { CreateTournamentNotificationEventUseCase } from '../../application/use_cases/create_tournament_notification_event.use_case.js';
import { DispatchNotificationsUseCase } from '../../application/use_cases/dispatch_notifications.use_case.js';
import { DisableMyNotificationSubscriptionUseCase } from '../../application/use_cases/disable_my_notification_subscription.use_case.js';
import { ListMyNotificationSubscriptionsUseCase } from '../../application/use_cases/list_my_notification_subscriptions.use_case.js';
import { ListMyInAppNotificationsUseCase } from '../../application/use_cases/list_my_in_app_notifications.use_case.js';
import { MarkAllMyInAppNotificationsReadUseCase } from '../../application/use_cases/mark_all_my_in_app_notifications_read.use_case.js';
import { MarkMyInAppNotificationReadUseCase } from '../../application/use_cases/mark_my_in_app_notification_read.use_case.js';
import { UpsertMyNotificationSubscriptionUseCase } from '../../application/use_cases/upsert_my_notification_subscription.use_case.js';
import { PrismaMatchNotificationContextReadRepository } from '../../infrastructure/adapters/prisma_match_notification_context_read_repository.js';
import { PrismaMatchParticipationRepository } from '../../infrastructure/adapters/prisma_match_participation_repository.js';
import { PrismaDistributedLockRepository } from '../../infrastructure/adapters/prisma_distributed_lock_repository.js';
import { PrismaDevicePushTokenRepository } from '../../infrastructure/adapters/prisma_device_push_token_repository.js';
import { FcmPushNotificationProvider } from '../../infrastructure/adapters/fcm_push_notification_provider.js';
import { NoopPushNotificationProvider } from '../../infrastructure/adapters/noop_push_notification_provider.js';
import { PrismaNotificationDeliveryRepository } from '../../infrastructure/adapters/prisma_notification_delivery_repository.js';
import { PrismaNotificationEventRepository } from '../../infrastructure/adapters/prisma_notification_event_repository.js';
import { PrismaNotificationSubscriptionRepository } from '../../infrastructure/adapters/prisma_notification_subscription_repository.js';
import { ENV_CONST } from '../../config/env.js';
import { NOTIFICATIONS_OBSERVABILITY } from '../observability/notifications_metrics.js';
import { ExpireTournamentSlotHoldsUseCase } from '../../application/use_cases/expire_tournament_slot_holds.use_case.js';
import { PrismaTournamentHoldSweepRepository } from '../../infrastructure/adapters/prisma_tournament_hold_sweep_repository.js';

const NOTIFICATION_SUBSCRIPTION_REPOSITORY = new PrismaNotificationSubscriptionRepository();
const NOTIFICATION_EVENT_REPOSITORY = new PrismaNotificationEventRepository();
const NOTIFICATION_DELIVERY_REPOSITORY = new PrismaNotificationDeliveryRepository();
const MATCH_NOTIFICATION_CONTEXT_READ_REPOSITORY = new PrismaMatchNotificationContextReadRepository();
const MATCH_PARTICIPATION_REPOSITORY = new PrismaMatchParticipationRepository();
const DEVICE_PUSH_TOKEN_REPOSITORY = new PrismaDevicePushTokenRepository();

const PUSH_PROVIDER =
  ENV_CONST.FCM_SERVICE_ACCOUNT_JSON_BASE64 !== undefined &&
  ENV_CONST.FCM_SERVICE_ACCOUNT_JSON_BASE64 !== ''
    ? new FcmPushNotificationProvider(
        ENV_CONST.FCM_SERVICE_ACCOUNT_JSON_BASE64,
        ENV_CONST.FCM_DRY_RUN ?? false,
      )
    : new NoopPushNotificationProvider();

export const UPSERT_MY_NOTIFICATION_SUBSCRIPTION_UC = new UpsertMyNotificationSubscriptionUseCase(
  NOTIFICATION_SUBSCRIPTION_REPOSITORY,
);
export const LIST_MY_NOTIFICATION_SUBSCRIPTIONS_UC = new ListMyNotificationSubscriptionsUseCase(
  NOTIFICATION_SUBSCRIPTION_REPOSITORY,
);
export const DISABLE_MY_NOTIFICATION_SUBSCRIPTION_UC = new DisableMyNotificationSubscriptionUseCase(
  NOTIFICATION_SUBSCRIPTION_REPOSITORY,
);

export const DISPATCH_NOTIFICATIONS_UC = new DispatchNotificationsUseCase(
  NOTIFICATION_EVENT_REPOSITORY,
  NOTIFICATION_SUBSCRIPTION_REPOSITORY,
  NOTIFICATION_DELIVERY_REPOSITORY,
  MATCH_NOTIFICATION_CONTEXT_READ_REPOSITORY,
  MATCH_PARTICIPATION_REPOSITORY,
  DEVICE_PUSH_TOKEN_REPOSITORY,
  PUSH_PROVIDER,
  NOTIFICATIONS_OBSERVABILITY,
);

export const LIST_MY_IN_APP_NOTIFICATIONS_UC = new ListMyInAppNotificationsUseCase(
  NOTIFICATION_DELIVERY_REPOSITORY,
);
export const MARK_MY_IN_APP_NOTIFICATION_READ_UC = new MarkMyInAppNotificationReadUseCase(
  NOTIFICATION_DELIVERY_REPOSITORY,
);
export const MARK_ALL_MY_IN_APP_NOTIFICATIONS_READ_UC = new MarkAllMyInAppNotificationsReadUseCase(
  NOTIFICATION_DELIVERY_REPOSITORY,
);

export const CREATE_MATCH_CANCELLED_NOTIFICATION_EVENT_UC = new CreateMatchCancelledNotificationEventUseCase(
  NOTIFICATION_EVENT_REPOSITORY,
  NOTIFICATION_DELIVERY_REPOSITORY,
);

export const CREATE_CHAT_MESSAGE_NOTIFICATION_EVENT_UC = new CreateChatMessageNotificationEventUseCase(
  NOTIFICATION_EVENT_REPOSITORY,
  NOTIFICATION_DELIVERY_REPOSITORY,
);

export const CREATE_PAYMENT_PENDING_NOTIFICATION_EVENT_UC = new CreatePaymentPendingNotificationEventUseCase(
  NOTIFICATION_EVENT_REPOSITORY,
  NOTIFICATION_DELIVERY_REPOSITORY,
);

/** Único para los cuatro momentos del torneo; el tipo viaja como dato. */
export const CREATE_TOURNAMENT_NOTIFICATION_EVENT_UC =
  new CreateTournamentNotificationEventUseCase(
    NOTIFICATION_EVENT_REPOSITORY,
    NOTIFICATION_DELIVERY_REPOSITORY,
  );

/** Suelta los turnos apartados que nadie confirmo y avisa al organizador. */
export const EXPIRE_TOURNAMENT_SLOT_HOLDS_UC = new ExpireTournamentSlotHoldsUseCase(
  new PrismaTournamentHoldSweepRepository(),
  CREATE_TOURNAMENT_NOTIFICATION_EVENT_UC,
);

export const CREATE_MATCH_PLAYER_JOINED_NOTIFICATION_EVENT_UC =
  new CreateMatchPlayerJoinedNotificationEventUseCase(
    NOTIFICATION_EVENT_REPOSITORY,
    NOTIFICATION_DELIVERY_REPOSITORY,
  );

export const CREATE_PAYMENT_CONFIRMED_NOTIFICATION_EVENT_UC =
  new CreatePaymentConfirmedNotificationEventUseCase(
    NOTIFICATION_EVENT_REPOSITORY,
    NOTIFICATION_DELIVERY_REPOSITORY,
  );


export const CREATE_QUICK_MATCH_PROPOSAL_NOTIFICATION_EVENT_UC = new CreateQuickMatchProposalNotificationEventUseCase(
  NOTIFICATION_EVENT_REPOSITORY,
  NOTIFICATION_DELIVERY_REPOSITORY,
  NOTIFICATION_SUBSCRIPTION_REPOSITORY,
);

/** Pide cargar el resultado cuando la partida termina por el bloque (respeta preferencias). */
export const CREATE_MATCH_RESULT_REMINDER_NOTIFICATION_EVENT_UC =
  new CreateMatchResultReminderNotificationEventUseCase(
    NOTIFICATION_EVENT_REPOSITORY,
    NOTIFICATION_DELIVERY_REPOSITORY,
    NOTIFICATION_SUBSCRIPTION_REPOSITORY,
  );

const IMMEDIATE_DISPATCH_LOCK_REPOSITORY = new PrismaDistributedLockRepository();

/**
 * Dispara un despacho inmediato y no bloqueante de notificaciones pendientes
 * usando el mismo lock transaccional que el worker periódico para evitar
 * envíos duplicados y reducir el delay de push de 15s a ~1s.
 */
export function triggerImmediateNotificationsDispatchSV(): void {
  if (ENV_CONST.NODE_ENV === 'test' || !ENV_CONST.NOTIFICATIONS_WORKER_ENABLED) {
    return;
  }
  void IMMEDIATE_DISPATCH_LOCK_REPOSITORY.withLockSV(
    'notifications_dispatch_worker',
    async () => {
      await DISPATCH_NOTIFICATIONS_UC.executeSV(25, 200, 500);
    },
    15_000,
  ).catch(() => {
    // El worker periódico reintenta automáticamente en el siguiente tick.
  });
}
