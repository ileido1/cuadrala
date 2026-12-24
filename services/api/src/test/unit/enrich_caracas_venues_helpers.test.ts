import { describe, expect, it } from 'vitest';

import {
  inferSportTypeFromTextSV,
  isInsideCaracasBoundsSV,
  parseGoogleOpeningHoursSV,
  slugifyVenueNameSV,
} from '../../domain/venues/caracas_venues_enrichment_helpers.js';

describe('caracas_venues_enrichment_helpers', () => {
  it('should parse Google Places opening periods into Cuadrala weekday map', () => {
    const MAP = parseGoogleOpeningHoursSV([
      { open: { day: 1, hour: 7, minute: 0 }, close: { day: 1, hour: 22, minute: 30 } },
      { open: { day: 0, hour: 8, minute: 0 }, close: { day: 0, hour: 20, minute: 0 } },
      { open: { day: 6, hour: 7, minute: 30 }, close: { day: 0, hour: 0, minute: 0 } },
    ]);

    expect(MAP).toEqual({
      monday: { open: '07:00', close: '22:30' },
      sunday: { open: '08:00', close: '20:00' },
      saturday: { open: '07:30', close: '23:59' },
    });
  });

  it('should handle 24/7 Google Places period', () => {
    const MAP = parseGoogleOpeningHoursSV([{ open: { day: 0, hour: 0, minute: 0 } }]);
    expect(MAP?.monday).toEqual({ open: '00:00', close: '23:59' });
    expect(Object.keys(MAP ?? {})).toHaveLength(7);
  });

  it('should slugify Spanish names into stable caracas placeIds', () => {
    expect(slugifyVenueNameSV('Ávila Sports Center — Pádel')).toBe(
      'caracas:avila-sports-center-padel',
    );
  });

  it('should validate Caracas geographic bounding box', () => {
    expect(isInsideCaracasBoundsSV(10.4847, -66.8543)).toBe(true);
    expect(isInsideCaracasBoundsSV(10.162, -68.007)).toBe(false); // Valencia
  });

  it('should infer sportType from club display name with fallback', () => {
    expect(inferSportTypeFromTextSV('Picklebox Caracas', 'PADEL')).toBe('PICKLEBALL');
    expect(inferSportTypeFromTextSV('Playa Seca Beach Tennis', 'PADEL')).toBe('BEACH_TENNIS');
    expect(inferSportTypeFromTextSV('Miranda Tennis Club', 'PADEL')).toBe('TENNIS');
    expect(inferSportTypeFromTextSV('Club Deportivo Norte', 'PADEL')).toBe('PADEL');
  });
});
