import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

type CaracasCourtEntry = {
  name: string;
  sportType: string;
  indoor: boolean;
  lighting: boolean;
  surfaceType: string | null;
  durationMinutes: number;
  pricePerHourCents: number;
  capacity: string | null;
};

type CaracasVenueEntry = {
  placeId: string;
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
  isPartner: boolean;
  openingHours: Record<string, { open: string; close: string }>;
  courts: CaracasCourtEntry[];
};

const ALLOWED_SPORTS = new Set(['PADEL', 'TENNIS', 'PICKLEBALL', 'BEACH_TENNIS']);
const TIME_RE = /^\d{2}:\d{2}$/;

const CURRENT_DIR = dirname(fileURLToPath(import.meta.url));
const CATALOG_PATH = resolve(CURRENT_DIR, '../../../prisma/data/caracas_venues.json');

describe('caracas_venues.json catalog', () => {
  const VENUES = JSON.parse(readFileSync(CATALOG_PATH, 'utf-8')) as CaracasVenueEntry[];

  it('should contain at least 35 unique Caracas clubs in directory mode', () => {
    expect(VENUES.length).toBeGreaterThanOrEqual(35);

    const PLACE_IDS = new Set<string>();
    const NAMES = new Set<string>();

    for (const VENUE of VENUES) {
      expect(VENUE.placeId).toMatch(/^caracas:[a-z0-9-]+$/);
      expect(PLACE_IDS.has(VENUE.placeId)).toBe(false);
      PLACE_IDS.add(VENUE.placeId);

      expect(VENUE.name.trim().length).toBeGreaterThan(2);
      expect(NAMES.has(VENUE.name)).toBe(false);
      NAMES.add(VENUE.name);

      expect(VENUE.addressCity).toBe('Caracas');
      expect(VENUE.countryCode).toBe('VE');
      expect(VENUE.isPartner).toBe(false);
    }
  });

  it('should have valid Caracas geographic coordinates and valid opening hours', () => {
    for (const VENUE of VENUES) {
      expect(VENUE.latitude).toBeGreaterThanOrEqual(10.35);
      expect(VENUE.latitude).toBeLessThanOrEqual(10.56);
      expect(VENUE.longitude).toBeGreaterThanOrEqual(-67.05);
      expect(VENUE.longitude).toBeLessThanOrEqual(-66.75);

      const DAYS = Object.keys(VENUE.openingHours);
      expect(DAYS.length).toBe(7);
      for (const DAY of DAYS) {
        const HOURS = VENUE.openingHours[DAY];
        expect(HOURS?.open).toMatch(TIME_RE);
        expect(HOURS?.close).toMatch(TIME_RE);
      }
    }
  });

  it('should define at least one active-ready court with reference price and valid sport per club', () => {
    const SPORTS_COVERED = new Set<string>();

    for (const VENUE of VENUES) {
      expect(VENUE.courts.length).toBeGreaterThanOrEqual(1);
      const COURT_NAMES = new Set<string>();

      for (const COURT of VENUE.courts) {
        expect(COURT.name.trim().length).toBeGreaterThan(0);
        expect(COURT_NAMES.has(COURT.name)).toBe(false);
        COURT_NAMES.add(COURT.name);

        expect(ALLOWED_SPORTS.has(COURT.sportType)).toBe(true);
        SPORTS_COVERED.add(COURT.sportType);

        expect(COURT.durationMinutes).toBeGreaterThanOrEqual(60);
        expect(COURT.pricePerHourCents).toBeGreaterThan(0);
      }
    }

    // Verifica cobertura de los 4 deportes de raqueta de Cuádrala.
    expect(SPORTS_COVERED).toEqual(ALLOWED_SPORTS);
  });
});
