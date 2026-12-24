/**
 * Funciones puras de normalización y mapeo para el enriquecimiento
 * del catálogo de clubes de Caracas con Google Places API (New).
 */

export type CaracasSportCode = 'PADEL' | 'TENNIS' | 'PICKLEBALL' | 'BEACH_TENNIS';

export type OpeningHoursMap = Record<string, { open: string; close: string }>;

export type GoogleOpeningPeriod = {
  open?: { day?: number; hour?: number; minute?: number };
  close?: { day?: number; hour?: number; minute?: number };
};

const DAY_INDEX_TO_KEY: Record<number, string> = {
  0: 'sunday',
  1: 'monday',
  2: 'tuesday',
  3: 'wednesday',
  4: 'thursday',
  5: 'friday',
  6: 'saturday',
};

const ORDERED_DAYS = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
] as const;

function pad2SV(_n: number): string {
  return String(_n).padStart(2, '0');
}

/**
 * Valida si unas coordenadas caen dentro del Área Metropolitana de Caracas.
 */
export function isInsideCaracasBoundsSV(_lat: number, _lng: number): boolean {
  return _lat >= 10.35 && _lat <= 10.56 && _lng >= -67.05 && _lng <= -66.75;
}

/**
 * Genera una llave estable `caracas:<slug>` a partir del nombre del club.
 */
export function slugifyVenueNameSV(_name: string): string {
  const SLUG = _name
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 64);

  return `caracas:${SLUG || 'club'}`;
}

/**
 * Normaliza un nombre para comparar duplicados entre fuentes.
 */
export function normalizeClubNameSV(_name: string): string {
  return _name
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();
}

/**
 * Convierte `regularOpeningHours.periods` de Google Places API (New) al formato
 * `{ monday: { open: "HH:MM", close: "HH:MM" }, ... }` usado por Cuádrala.
 * Retorna `null` si no hay períodos utilizables.
 */
export function parseGoogleOpeningHoursSV(
  _periods: GoogleOpeningPeriod[] | undefined,
): OpeningHoursMap | null {
  if (_periods === undefined || _periods.length === 0) return null;

  // Caso especial de Google Places: abierto 24/7 (un solo período sin `close`).
  if (
    _periods.length === 1 &&
    _periods[0]?.open?.day === 0 &&
    _periods[0]?.open?.hour === 0 &&
    _periods[0]?.close === undefined
  ) {
    const ALL_DAY: OpeningHoursMap = {};
    for (const DAY of ORDERED_DAYS) {
      ALL_DAY[DAY] = { open: '00:00', close: '23:59' };
    }
    return ALL_DAY;
  }

  const RESULT: OpeningHoursMap = {};

  for (const PERIOD of _periods) {
    const OPEN_DAY = PERIOD.open?.day;
    const OPEN_HOUR = PERIOD.open?.hour;
    const OPEN_MIN = PERIOD.open?.minute ?? 0;
    const CLOSE_HOUR = PERIOD.close?.hour;
    const CLOSE_MIN = PERIOD.close?.minute ?? 0;

    if (
      OPEN_DAY === undefined ||
      OPEN_HOUR === undefined ||
      CLOSE_HOUR === undefined
    ) {
      continue;
    }

    const DAY_KEY = DAY_INDEX_TO_KEY[OPEN_DAY];
    if (DAY_KEY === undefined) continue;

    const OPEN_STR = `${pad2SV(OPEN_HOUR)}:${pad2SV(OPEN_MIN)}`;
    // Si cierra a las 00:00 del día siguiente, normalizamos a 23:59 para el día actual.
    const CLOSE_STR =
      CLOSE_HOUR === 0 && CLOSE_MIN === 0
        ? '23:59'
        : `${pad2SV(CLOSE_HOUR)}:${pad2SV(CLOSE_MIN)}`;

    // Si hay varios bloques en el mismo día, conserva apertura más temprana y cierre más tardío.
    const PREV = RESULT[DAY_KEY];
    if (PREV === undefined) {
      RESULT[DAY_KEY] = { open: OPEN_STR, close: CLOSE_STR };
    } else {
      RESULT[DAY_KEY] = {
        open: OPEN_STR < PREV.open ? OPEN_STR : PREV.open,
        close: CLOSE_STR > PREV.close ? CLOSE_STR : PREV.close,
      };
    }
  }

  return Object.keys(RESULT).length > 0 ? RESULT : null;
}

/**
 * Infiere el deporte principal de un club descubierto por Google Places.
 */
export function inferSportTypeFromTextSV(
  _displayName: string,
  _fallbackSport: CaracasSportCode,
): CaracasSportCode {
  const TEXT = normalizeClubNameSV(_displayName);
  if (TEXT.includes('beach tennis') || TEXT.includes('beachtennis') || TEXT.includes('playa')) {
    return 'BEACH_TENNIS';
  }
  if (TEXT.includes('pickleball') || TEXT.includes('pickle')) {
    return 'PICKLEBALL';
  }
  if (TEXT.includes('padel')) {
    return 'PADEL';
  }
  if (TEXT.includes('tenis') || TEXT.includes('tennis') || TEXT.includes('racquet')) {
    return 'TENNIS';
  }
  return _fallbackSport;
}
