import { TOURNAMENT_NOTIFICATION_EVENT_TYPES } from './tournament_notification_events.js';

/** Qué anuncia un evento QUICK_MATCH_PROPOSAL (va en `payload.kind`). */
export type QuickMatchNotificationKind = 'READY_CHECK' | 'INVITATION' | 'LOBBY_JOINED' | 'QUEUE_DEMAND';

const QUICK_MATCH_SLOT_LABELS: Record<string, string> = {
  MORNING: 'mañana',
  AFTERNOON: 'tarde',
  EVENING: 'noche',
};

function quickMatchSlotLabelSV(_slots: unknown): string {
  if (!Array.isArray(_slots)) return '';
  const LABELS = _slots
    .map((_s) => (typeof _s === 'string' ? QUICK_MATCH_SLOT_LABELS[_s] : undefined))
    .filter((_label): _label is string => _label !== undefined);
  return [...new Set(LABELS)].join(' / ');
}

/**
 * Partida rápida comparte un solo tipo de evento: el payload dice si es el
 * ready check, una invitación por disponibilidad (S12), que se sumó alguien
 * al lobby (S13) o una alerta abierta de demanda en la cola (`QUEUE_DEMAND`).
 * Sin `kind` (eventos viejos) se lee como propuesta.
 */
function quickMatchContentSV(_payload: unknown): { title: string; body: string } {
  const PAYLOAD = _payload !== null && typeof _payload === 'object' ? _payload as Record<string, unknown> : {};
  if (PAYLOAD.kind === 'QUEUE_DEMAND') {
    const SPORT = typeof PAYLOAD.sportName === 'string' && PAYLOAD.sportName.trim().length > 0 ? PAYLOAD.sportName.trim() : null;
    const SLOT_LABEL = quickMatchSlotLabelSV(PAYLOAD.slots);
    const IS_DUO = PAYLOAD.isDuo === true;
    const TITLE = SPORT !== null
      ? IS_DUO
        ? `Una dupla busca 2 jugadores para ${SPORT}${SLOT_LABEL.length > 0 ? ` (${SLOT_LABEL})` : ''}`
        : `Alguien busca jugar ${SPORT}${SLOT_LABEL.length > 0 ? ` (${SLOT_LABEL})` : ''}`
      : IS_DUO
        ? 'Una dupla busca 2 jugadores en tu horario'
        : 'Alguien busca partida en tu horario';
    return {
      title: TITLE,
      body: 'Coincide con tu disponibilidad. Toca para entrar a la cola.',
    };
  }
  if (PAYLOAD.kind === 'INVITATION') {
    return { title: 'Hay un grupo armándose a tu horario, ¿te sumás?', body: 'Aceptá la invitación para entrar al grupo de partida rápida.' };
  }
  if (PAYLOAD.kind === 'LOBBY_JOINED') {
    const COUNT = typeof PAYLOAD.memberCount === 'number' ? PAYLOAD.memberCount : null;
    return { title: COUNT === null ? 'Se sumó un jugador' : `Se sumó un jugador (${COUNT} de 4)`, body: 'Tu grupo de partida rápida se está armando.' };
  }
  return { title: 'Encontramos una partida', body: 'Tenés una propuesta lista para confirmar.' };
}

/**
 * Cancelación de partida. Cuando la cancela el worker al llegar la hora, el
 * payload trae `reason` y el texto dice por qué; las demás cancelaciones
 * (organizador, admin) no lo traen y conservan el texto genérico.
 */
function matchCancelledContentSV(_payload: unknown): { title: string; body: string } {
  const PAYLOAD = _payload !== null && typeof _payload === 'object' ? _payload as Record<string, unknown> : {};
  if (PAYLOAD.reason === 'INCOMPLETE') {
    return { title: 'Partida cancelada', body: 'La partida se canceló porque no se completó a la hora de empezar.' };
  }
  if (PAYLOAD.reason === 'UNPAID') {
    return { title: 'Partida cancelada', body: 'La partida se canceló porque faltaban pagos confirmados a la hora de empezar.' };
  }
  return { title: 'Partida cancelada', body: 'Una partida fue cancelada.' };
}

/** Títulos y cuerpos de notificaciones in-app / push por tipo de evento (y payload cuando hace falta). */
export function notificationContentForTypeSV(
  _type: string,
  _payload?: unknown,
): { title: string; body: string } {
  switch (_type) {
    case 'QUICK_MATCH_PROPOSAL':
      return quickMatchContentSV(_payload);
    case 'MATCH_SLOT_OPENED':
      return {
        title: 'Se abrió una vacante',
        body:
          'Hay una vacante disponible en una partida que coincide con tus preferencias.',
      };
    case 'MATCH_CANCELLED':
      return matchCancelledContentSV(_payload);
    case 'MATCH_RESULT_REMINDER':
      return {
        title: '¿Cómo salió la partida?',
        body: 'Cargá el resultado para que todos lo confirmen.',
      };
    case 'CHAT_MESSAGE':
      return {
        title: 'Nuevo mensaje',
        body: 'Tienes un nuevo mensaje en el chat de la partida.',
      };
    case 'PAYMENT_PENDING':
      return {
        title: 'Pago pendiente',
        body: 'Hay un pago pendiente de revisión en tu partida.',
      };
    case 'MATCH_PLAYER_JOINED':
      return {
        title: 'Nuevo jugador',
        body: 'Alguien se unió a tu partida.',
      };
    case 'PAYMENT_CONFIRMED':
      return {
        title: 'Pago confirmado',
        body: 'Tu pago fue confirmado por el club.',
      };
    case 'TOURNAMENT_REGISTRATION_RECEIVED':
      return {
        title: 'Nueva inscripción',
        body: 'Alguien se anotó a tu torneo y espera tu confirmación.',
      };
    case 'TOURNAMENT_REGISTRATION_CONFIRMED':
      return {
        title: 'Estás dentro',
        body: 'El organizador confirmó tu inscripción al torneo.',
      };
    case 'TOURNAMENT_SCHEDULE_PUBLISHED':
      return {
        title: 'Ya está el calendario',
        body: 'Se publicó el calendario del torneo. Mirá cuándo te toca jugar.',
      };
    case 'TOURNAMENT_STARTED':
      return {
        title: 'Arrancó el torneo',
        body: 'Tu torneo comenzó. Seguí los resultados y la tabla desde la app.',
      };
    case 'TOURNAMENT_CANCELLED':
      return {
        title: 'Torneo cancelado',
        body: 'El organizador canceló el torneo. Tu inscripción queda sin efecto.',
      };
    case 'TOURNAMENT_MATCH_NEEDS_ATTENTION':
      return {
        title: 'Un partido necesita horario',
        body: 'Un partido de tu torneo se quedó sin cancha. Reubicalo desde el calendario.',
      };
    //? Copia exacta del handoff (`cuadrala-torneo-org.jsx:342`, requisito
    //? "Result notification"): no se inventa un cuerpo distinto al título.
    case 'TOURNAMENT_MATCH_RESULT_RECORDED':
      return { title: 'Resultado cargado', body: 'Resultado cargado' };
    default:
      return { title: 'Notificación', body: 'Tienes una nueva notificación.' };
  }
}

/** Eventos con deliveries creados explícitamente (no audiencia geo). */
export const DIRECT_NOTIFICATION_EVENT_TYPES = new Set<string>([
  'CHAT_MESSAGE',
  'PAYMENT_PENDING',
  'MATCH_CANCELLED',
  'MATCH_PLAYER_JOINED',
  'PAYMENT_CONFIRMED',
  'QUICK_MATCH_PROPOSAL',
  'MATCH_RESULT_REMINDER',
  //? Los de torneo no tienen `matchId`: si salieran de este conjunto, el
  //? despachador buscaría contexto de partido, no lo encontraría y los daría
  //? por procesados sin enviar nada.
  ...TOURNAMENT_NOTIFICATION_EVENT_TYPES,
]);
