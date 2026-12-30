import { Buffer } from 'node:buffer';
import type { Messaging } from 'firebase-admin/messaging';
import { ENV_CONST } from '../../config/env.js';
import { AppError } from '../../domain/errors/app_error.js';
import type {
  PushNotificationMessageDTO,
  PushNotificationProvider,
  PushSendResultDTO,
} from '../../domain/ports/push_notification_provider.js';

type ServiceAccountDTO = {
  project_id: string;
  client_email: string;
  private_key: string;
};

function parseServiceAccountFromBase64SV(_b64: string): ServiceAccountDTO {
  let json = '';
  try {
    json = Buffer.from(_b64, 'base64').toString('utf8');
  } catch (_error) {
    throw new AppError('FCM_CREDENCIALES_INVALIDAS', 'Credenciales FCM inválidas.', 500, {
      cause: _error,
    });
  }

  try {
    return JSON.parse(json) as ServiceAccountDTO;
  } catch (_error) {
    throw new AppError('FCM_CREDENCIALES_INVALIDAS', 'Credenciales FCM inválidas.', 500, {
      cause: _error,
    });
  }
}

function webPushLinkForDataSV(_data?: Record<string, string>): string | undefined {
  const BASE = ENV_CONST.PUBLIC_WEB_URL.replace(/\/+$/, '');
  if (!BASE.startsWith('https://')) return undefined;
  const EVENT_TYPE = _data?.eventType ?? '';
  const MATCH_ID = _data?.matchId;
  const TOURNAMENT_ID = _data?.tournamentId;
  let route = '/avisos';
  if (TOURNAMENT_ID !== undefined && TOURNAMENT_ID.length > 0) {
    route = `/tournaments/${TOURNAMENT_ID}?invitation=pending`;
  } else if (EVENT_TYPE === 'QUICK_MATCH_PROPOSAL') {
    const SPORT_ID = _data?.sportId;
    const CATEGORY_ID = _data?.categoryId;
    const TARGET_DATE = _data?.targetDate;
    const SLOTS = _data?.slots;
    if (
      _data?.kind === 'QUEUE_DEMAND' &&
      SPORT_ID &&
      CATEGORY_ID &&
      TARGET_DATE &&
      SLOTS
    ) {
      route = `/quick-match?join=1&sportId=${encodeURIComponent(SPORT_ID)}&categoryId=${encodeURIComponent(CATEGORY_ID)}&date=${encodeURIComponent(TARGET_DATE)}&slots=${encodeURIComponent(SLOTS)}`;
    } else {
      route = '/quick-match';
    }
  } else if (MATCH_ID !== undefined && MATCH_ID.length > 0) {
    route = EVENT_TYPE === 'CHAT_MESSAGE' ? `/matches/${MATCH_ID}/chat` : `/matches/${MATCH_ID}`;
  }
  // Flutter Web usa HashUrlStrategy (`/#/...`); sin `#`, GoRouter ignora la ruta y abre `/home`.
  return `${BASE}/#${route}`;
}

export class FcmPushNotificationProvider implements PushNotificationProvider {
  private _initialized = false;
  private _messaging: Messaging | null = null;

  constructor(
    private readonly _serviceAccountJsonBase64: string,
    private readonly _dryRun: boolean,
  ) {}

  private async initSV(): Promise<void> {
    if (this._initialized) {
      return;
    }

    const SERVICE_ACCOUNT = parseServiceAccountFromBase64SV(this._serviceAccountJsonBase64);

    // Import diferido para evitar requerir firebase-admin en contextos unit/contract.
    // En ESM ("type": "module"), firebase-admin expone el SDK bajo `.default`.
    const ADMIN_MOD = await import('firebase-admin');
    const ADMIN = ADMIN_MOD.default ?? ADMIN_MOD;

    if (ADMIN.apps.length === 0) {
      ADMIN.initializeApp({
        credential: ADMIN.credential.cert({
          projectId: SERVICE_ACCOUNT.project_id,
          clientEmail: SERVICE_ACCOUNT.client_email,
          privateKey: SERVICE_ACCOUNT.private_key,
        }),
      });
    }

    this._messaging = ADMIN.messaging();
    this._initialized = true;
  }

  async sendToDeviceTokensSV(
    _deviceTokens: string[],
    _message: PushNotificationMessageDTO,
  ): Promise<PushSendResultDTO> {
    if (_deviceTokens.length === 0) {
      return { successCount: 0, failureCount: 0, failures: [] };
    }

    await this.initSV();
    if (this._messaging === null) {
      return {
        successCount: 0,
        failureCount: _deviceTokens.length,
        failures: _deviceTokens.map((_t) => ({ token: _t, error: 'No inicializado' })),
      };
    }

    const WEB_LINK = webPushLinkForDataSV(_message.data);
    const EVENT_TYPE = _message.data?.eventType;
    const DEDUP_TAG =
      EVENT_TYPE !== undefined && EVENT_TYPE.length > 0
        ? `${EVENT_TYPE}:${_message.data?.matchId ?? _message.data?.tournamentId ?? _message.data?.categoryId ?? 'default'}`
        : undefined;
    const RES = await this._messaging.sendEachForMulticast(
      {
        tokens: _deviceTokens,
        notification: { title: _message.title, body: _message.body },
        data: _message.data,
        android: {
          priority: 'high',
          ...(DEDUP_TAG === undefined ? {} : { notification: { tag: DEDUP_TAG } }),
        },
        apns: {
          headers: {
            'apns-priority': '10',
            ...(DEDUP_TAG === undefined ? {} : { 'apns-collapse-id': DEDUP_TAG.slice(0, 64) }),
          },
        },
        ...(WEB_LINK === undefined && DEDUP_TAG === undefined
          ? {}
          : {
              webpush: {
                ...(WEB_LINK === undefined ? {} : { fcmOptions: { link: WEB_LINK } }),
                ...(DEDUP_TAG === undefined ? {} : { notification: { tag: DEDUP_TAG } }),
              },
            }),
        fcmOptions: { analyticsLabel: 'dispatch' },
      },
      this._dryRun,
    );

    const failures: Array<{ token: string; error: string; errorCode?: string | undefined }> = [];
    for (let i = 0; i < RES.responses.length; i += 1) {
      const R = RES.responses[i];
      if (R !== undefined && !R.success) {
        failures.push({
          token: _deviceTokens[i] ?? 'unknown',
          error: R.error?.message ?? 'Error desconocido',
          errorCode: R.error?.code,
        });
      }
    }

    return {
      successCount: RES.successCount ?? (_deviceTokens.length - failures.length),
      failureCount: RES.failureCount ?? failures.length,
      failures,
    };
  }
}

