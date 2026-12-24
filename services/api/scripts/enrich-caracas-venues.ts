/**
 * Enriquecedor y descubridor de clubes de Caracas vía Google Places API (New).
 *
 * 1. Toma los clubes de `prisma/data/caracas_venues.json` y actualiza con datos
 *    reales de Google Maps: coordenadas exactas, dirección formateada, teléfono,
 *    horarios reales, valoración y `googlePlaceId`.
 * 2. Descubre clubes adicionales de Pádel, Tenis, Pickleball y Beach Tennis en
 *    Caracas (salvo que se pase `--no-discover`), los deduplica y los agrega al JSON.
 *
 * Requisitos:
 *   GOOGLE_PLACES_API_KEY en `.env` (con "Places API (New)" habilitada en GCP).
 *
 * Uso:
 *   npm run enrich:caracas
 *   npm run enrich:caracas -- --no-discover
 *   npm run enrich:caracas -- --dry-run
 */
import 'dotenv/config';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  type CaracasSportCode,
  type GoogleOpeningPeriod,
  type OpeningHoursMap,
  inferSportTypeFromTextSV,
  isInsideCaracasBoundsSV,
  normalizeClubNameSV,
  parseGoogleOpeningHoursSV,
  slugifyVenueNameSV,
} from '../src/domain/venues/caracas_venues_enrichment_helpers.js';

type CaracasCourtSeed = {
  name: string;
  sportType: CaracasSportCode;
  indoor: boolean;
  lighting: boolean;
  surfaceType: string | null;
  durationMinutes: number;
  pricePerHourCents: number;
  capacity: string | null;
};

type CaracasVenueSeed = {
  placeId: string;
  googlePlaceId?: string | null;
  name: string;
  address: string;
  addressLine1: string;
  addressCity: string;
  addressState: string;
  countryCode: string;
  latitude: number;
  longitude: number;
  phone: string | null;
  description: string | null;
  averageRating?: number | null;
  isPartner: boolean;
  verifiedSource?: string;
  verifiedAt?: string;
  openingHours: OpeningHoursMap;
  courts: CaracasCourtSeed[];
};

type GooglePlaceResult = {
  id?: string;
  displayName?: { text?: string };
  formattedAddress?: string;
  location?: { latitude?: number; longitude?: number };
  nationalPhoneNumber?: string;
  internationalPhoneNumber?: string;
  regularOpeningHours?: { periods?: GoogleOpeningPeriod[] };
  rating?: number;
  businessStatus?: string;
};

type GoogleSearchTextResponse = {
  places?: GooglePlaceResult[];
};

const CURRENT_DIR = dirname(fileURLToPath(import.meta.url));
const CATALOG_PATH = resolve(CURRENT_DIR, '../prisma/data/caracas_venues.json');

const PLACES_SEARCH_URL = 'https://places.googleapis.com/v1/places:searchText';
const PLACES_FIELD_MASK = [
  'places.id',
  'places.displayName',
  'places.formattedAddress',
  'places.location',
  'places.nationalPhoneNumber',
  'places.internationalPhoneNumber',
  'places.regularOpeningHours.periods',
  'places.rating',
  'places.businessStatus',
].join(',');

// Centro aproximado de Caracas con radio de 22 km.
const CARACAS_LOCATION_BIAS = {
  circle: {
    center: { latitude: 10.4806, longitude: -66.8536 },
    radius: 22000.0,
  },
};

const DISCOVERY_QUERIES: Array<{ query: string; sportType: CaracasSportCode }> = [
  { query: 'club de padel Caracas Venezuela', sportType: 'PADEL' },
  { query: 'canchas de padel Caracas Venezuela', sportType: 'PADEL' },
  { query: 'club de tenis Caracas Venezuela', sportType: 'TENNIS' },
  { query: 'canchas de tenis Caracas Venezuela', sportType: 'TENNIS' },
  { query: 'canchas de pickleball Caracas Venezuela', sportType: 'PICKLEBALL' },
  { query: 'beach tennis Caracas Venezuela', sportType: 'BEACH_TENNIS' },
];

const DEFAULT_OPENING_HOURS: OpeningHoursMap = {
  monday: { open: '07:00', close: '22:00' },
  tuesday: { open: '07:00', close: '22:00' },
  wednesday: { open: '07:00', close: '22:00' },
  thursday: { open: '07:00', close: '22:00' },
  friday: { open: '07:00', close: '22:00' },
  saturday: { open: '07:00', close: '21:00' },
  sunday: { open: '08:00', close: '20:00' },
};

function defaultCourtsForSportSV(_sport: CaracasSportCode): CaracasCourtSeed[] {
  if (_sport === 'PADEL') {
    return [
      { name: 'Cancha 1', sportType: 'PADEL', indoor: false, lighting: true, surfaceType: 'Césped sintético', durationMinutes: 90, pricePerHourCents: 4000, capacity: '2v2' },
      { name: 'Cancha 2', sportType: 'PADEL', indoor: false, lighting: true, surfaceType: 'Césped sintético', durationMinutes: 90, pricePerHourCents: 4000, capacity: '2v2' },
    ];
  }
  if (_sport === 'TENNIS') {
    return [
      { name: 'Cancha Tenis 1', sportType: 'TENNIS', indoor: false, lighting: true, surfaceType: 'Dura', durationMinutes: 60, pricePerHourCents: 2500, capacity: '1v1 / 2v2' },
      { name: 'Cancha Tenis 2', sportType: 'TENNIS', indoor: false, lighting: true, surfaceType: 'Dura', durationMinutes: 60, pricePerHourCents: 2500, capacity: '1v1 / 2v2' },
    ];
  }
  if (_sport === 'PICKLEBALL') {
    return [
      { name: 'Cancha Pickleball 1', sportType: 'PICKLEBALL', indoor: false, lighting: true, surfaceType: 'Acrílico', durationMinutes: 60, pricePerHourCents: 2500, capacity: '2v2' },
      { name: 'Cancha Pickleball 2', sportType: 'PICKLEBALL', indoor: false, lighting: true, surfaceType: 'Acrílico', durationMinutes: 60, pricePerHourCents: 2500, capacity: '2v2' },
    ];
  }
  return [
    { name: 'Cancha Arena 1', sportType: 'BEACH_TENNIS', indoor: false, lighting: true, surfaceType: 'Arena', durationMinutes: 60, pricePerHourCents: 3000, capacity: '2v2' },
    { name: 'Cancha Arena 2', sportType: 'BEACH_TENNIS', indoor: false, lighting: true, surfaceType: 'Arena', durationMinutes: 60, pricePerHourCents: 3000, capacity: '2v2' },
  ];
}

async function searchPlacesSV(
  _apiKey: string,
  _textQuery: string,
  _maxResultCount: number,
): Promise<GooglePlaceResult[]> {
  const RES = await fetch(PLACES_SEARCH_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Goog-Api-Key': _apiKey,
      'X-Goog-FieldMask': PLACES_FIELD_MASK,
    },
    body: JSON.stringify({
      textQuery: _textQuery,
      languageCode: 'es',
      regionCode: 'VE',
      maxResultCount: _maxResultCount,
      locationBias: CARACAS_LOCATION_BIAS,
    }),
  });

  if (!RES.ok) {
    const BODY = await RES.text();
    throw new Error(`Google Places HTTP ${RES.status}: ${BODY.slice(0, 300)}`);
  }

  const DATA = (await RES.json()) as GoogleSearchTextResponse;
  return DATA.places ?? [];
}

function sleepSV(_ms: number): Promise<void> {
  return new Promise((_resolve) => setTimeout(_resolve, _ms));
}

async function enrichCaracasVenuesSV(): Promise<void> {
  const API_KEY = process.env.GOOGLE_PLACES_API_KEY;
  if (API_KEY === undefined || API_KEY.trim() === '') {
    throw new Error(
      'Falta GOOGLE_PLACES_API_KEY en el entorno (.env). Habilita "Places API (New)" en Google Cloud y vuelve a correr `npm run enrich:caracas`.',
    );
  }

  const ARGS = new Set(process.argv.slice(2));
  const DRY_RUN = ARGS.has('--dry-run');
  const SKIP_DISCOVER = ARGS.has('--no-discover');

  const VENUES = JSON.parse(readFileSync(CATALOG_PATH, 'utf-8')) as CaracasVenueSeed[];
  const NOW_ISO = new Date().toISOString();

  const KNOWN_GOOGLE_IDS = new Set<string>();
  const KNOWN_NORMALIZED_NAMES = new Set<string>();
  const KNOWN_PLACE_IDS = new Set<string>();

  let enrichedCount = 0;
  let skippedCount = 0;

  // Fase 1: enriquecer clubes existentes con coordenadas, dirección, teléfono y horarios reales.
  for (const VENUE of VENUES) {
    KNOWN_PLACE_IDS.add(VENUE.placeId);
    KNOWN_NORMALIZED_NAMES.add(normalizeClubNameSV(VENUE.name));
    if (VENUE.googlePlaceId) KNOWN_GOOGLE_IDS.add(VENUE.googlePlaceId);

    const PLACES = await searchPlacesSV(API_KEY, `${VENUE.name} Caracas Venezuela`, 3);
    const MATCH = PLACES.find((_p) => {
      const LAT = _p.location?.latitude;
      const LNG = _p.location?.longitude;
      return (
        _p.businessStatus !== 'CLOSED_PERMANENTLY' &&
        LAT !== undefined &&
        LNG !== undefined &&
        isInsideCaracasBoundsSV(LAT, LNG)
      );
    });

    if (MATCH === undefined || MATCH.location?.latitude === undefined || MATCH.location?.longitude === undefined) {
      skippedCount += 1;
      console.warn(`[enrich:caracas] Sin coincidencia verificada para "${VENUE.name}".`);
      await sleepSV(150);
      continue;
    }

    if (MATCH.id !== undefined) {
      VENUE.googlePlaceId = MATCH.id;
      KNOWN_GOOGLE_IDS.add(MATCH.id);
    }
    VENUE.latitude = Number(MATCH.location.latitude.toFixed(6));
    VENUE.longitude = Number(MATCH.location.longitude.toFixed(6));

    if (MATCH.formattedAddress !== undefined && MATCH.formattedAddress.trim() !== '') {
      VENUE.address = MATCH.formattedAddress;
      VENUE.addressLine1 = MATCH.formattedAddress.split(',')[0]?.trim() || VENUE.addressLine1;
    }

    const REAL_PHONE = MATCH.internationalPhoneNumber ?? MATCH.nationalPhoneNumber ?? null;
    if (REAL_PHONE !== null && REAL_PHONE.trim() !== '') {
      VENUE.phone = REAL_PHONE.trim();
    }

    const PARSED_HOURS = parseGoogleOpeningHoursSV(MATCH.regularOpeningHours?.periods);
    if (PARSED_HOURS !== null) {
      VENUE.openingHours = PARSED_HOURS;
    }

    if (typeof MATCH.rating === 'number') {
      VENUE.averageRating = MATCH.rating;
    }

    VENUE.verifiedSource = 'google_places';
    VENUE.verifiedAt = NOW_ISO;
    enrichedCount += 1;
    await sleepSV(150);
  }

  // Fase 2: descubrir clubes adicionales en Caracas.
  let discoveredCount = 0;
  if (!SKIP_DISCOVER) {
    for (const ITEM of DISCOVERY_QUERIES) {
      const PLACES = await searchPlacesSV(API_KEY, ITEM.query, 20);
      for (const PLACE of PLACES) {
        const NAME = PLACE.displayName?.text?.trim();
        const LAT = PLACE.location?.latitude;
        const LNG = PLACE.location?.longitude;
        if (
          NAME === undefined ||
          NAME.length < 3 ||
          LAT === undefined ||
          LNG === undefined ||
          PLACE.businessStatus === 'CLOSED_PERMANENTLY' ||
          !isInsideCaracasBoundsSV(LAT, LNG)
        ) {
          continue;
        }

        const NORM_NAME = normalizeClubNameSV(NAME);
        if (
          (PLACE.id !== undefined && KNOWN_GOOGLE_IDS.has(PLACE.id)) ||
          KNOWN_NORMALIZED_NAMES.has(NORM_NAME)
        ) {
          continue;
        }

        const BASE_SLUG = slugifyVenueNameSV(NAME);
        let candidatePlaceId = BASE_SLUG;
        let suffix = 2;
        while (KNOWN_PLACE_IDS.has(candidatePlaceId)) {
          candidatePlaceId = `${BASE_SLUG}-${suffix}`;
          suffix += 1;
        }

        const SPORT = inferSportTypeFromTextSV(NAME, ITEM.sportType);
        const FORMATTED = PLACE.formattedAddress?.trim() || 'Caracas, Venezuela';
        const LINE1 = FORMATTED.split(',')[0]?.trim() || FORMATTED;

        VENUES.push({
          placeId: candidatePlaceId,
          googlePlaceId: PLACE.id ?? null,
          name: NAME,
          address: FORMATTED,
          addressLine1: LINE1,
          addressCity: 'Caracas',
          addressState: FORMATTED.includes('Distrito Capital') ? 'Distrito Capital' : 'Miranda',
          countryCode: 'VE',
          latitude: Number(LAT.toFixed(6)),
          longitude: Number(LNG.toFixed(6)),
          phone: (PLACE.internationalPhoneNumber ?? PLACE.nationalPhoneNumber)?.trim() ?? null,
          description: `Club deportivo en Caracas descubierto vía Google Places.`,
          averageRating: typeof PLACE.rating === 'number' ? PLACE.rating : null,
          isPartner: false,
          verifiedSource: 'google_places',
          verifiedAt: NOW_ISO,
          openingHours:
            parseGoogleOpeningHoursSV(PLACE.regularOpeningHours?.periods) ??
            DEFAULT_OPENING_HOURS,
          courts: defaultCourtsForSportSV(SPORT),
        });

        KNOWN_PLACE_IDS.add(candidatePlaceId);
        KNOWN_NORMALIZED_NAMES.add(NORM_NAME);
        if (PLACE.id !== undefined) KNOWN_GOOGLE_IDS.add(PLACE.id);
        discoveredCount += 1;
      }
      await sleepSV(200);
    }
  }

  if (DRY_RUN) {
    console.info(
      `[enrich:caracas] Dry-run: ${enrichedCount} enriquecidos, ${skippedCount} sin match, ${discoveredCount} nuevos descubiertos (total: ${VENUES.length}). No se modificó el archivo.`,
    );
    return;
  }

  writeFileSync(CATALOG_PATH, `${JSON.stringify(VENUES, null, 2)}\n`, 'utf-8');
  console.info(
    `[enrich:caracas] Listo: ${enrichedCount} enriquecidos, ${skippedCount} sin match, ${discoveredCount} nuevos descubiertos (total catálogo: ${VENUES.length}).`,
  );
}

enrichCaracasVenuesSV().catch((_err) => {
  console.error('[enrich:caracas] Error:', _err);
  process.exitCode = 1;
});
