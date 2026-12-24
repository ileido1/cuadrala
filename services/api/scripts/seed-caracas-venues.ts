/**
 * Importador idempotente del directorio de clubes de Caracas (Fase 1).
 *
 * Crea o actualiza los clubes definidos en `prisma/data/caracas_venues.json`
 * usando `placeId` como llave natural única, sin sobreescribir `isPartner`
 * ni `phone` cuando una sede ya fue actualizada manualmente en producción.
 *
 * Ejecutar: `npm run seed:caracas` (requiere DATABASE_URL).
 */
import 'dotenv/config';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import type { Prisma, PrismaClient, SportType } from '../src/generated/prisma/client.js';
import { createPrismaPgAdapterSV } from '../src/infrastructure/prisma_pg_adapter.js';

type CaracasCourtSeed = {
  name: string;
  sportType: SportType;
  indoor: boolean;
  lighting: boolean;
  surfaceType: string | null;
  durationMinutes: number;
  pricePerHourCents: number;
  capacity: string | null;
};

type CaracasVenueSeed = {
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
  averageRating?: number | null;
  verifiedAt?: string;
  isPartner: boolean;
  openingHours: Record<string, { open: string; close: string }>;
  courts: CaracasCourtSeed[];
};

const CURRENT_DIR = dirname(fileURLToPath(import.meta.url));
const CATALOG_PATH = resolve(CURRENT_DIR, '../prisma/data/caracas_venues.json');

export async function importCaracasVenuesSV(_prisma: PrismaClient): Promise<{
  venuesCreated: number;
  venuesUpdated: number;
  courtsCreated: number;
  totalCatalog: number;
}> {
  const RAW = readFileSync(CATALOG_PATH, 'utf-8');
  const VENUES = JSON.parse(RAW) as CaracasVenueSeed[];

  let venuesCreated = 0;
  let venuesUpdated = 0;
  let courtsCreated = 0;

  for (const ITEM of VENUES) {
    const EXISTING = await _prisma.venue.findUnique({
      where: { placeId: ITEM.placeId },
      select: { id: true, phone: true },
    });

    const VENUE = await _prisma.venue.upsert({
      where: { placeId: ITEM.placeId },
      create: {
        placeId: ITEM.placeId,
        name: ITEM.name,
        address: ITEM.address,
        formattedAddress: ITEM.address,
        addressLine1: ITEM.addressLine1,
        addressCity: ITEM.addressCity,
        addressState: ITEM.addressState,
        addressCountry: 'Venezuela',
        countryCode: ITEM.countryCode,
        latitude: ITEM.latitude,
        longitude: ITEM.longitude,
        phone: ITEM.phone,
        description: ITEM.description,
        averageRating: ITEM.averageRating ?? null,
        geocodedAt: ITEM.verifiedAt ? new Date(ITEM.verifiedAt) : null,
        openingHours: ITEM.openingHours as Prisma.InputJsonValue,
        isPartner: ITEM.isPartner,
        displayCurrency: 'USD',
        pricingCurrency: 'USD',
      },
      update: {
        name: ITEM.name,
        address: ITEM.address,
        formattedAddress: ITEM.address,
        addressLine1: ITEM.addressLine1,
        addressCity: ITEM.addressCity,
        addressState: ITEM.addressState,
        latitude: ITEM.latitude,
        longitude: ITEM.longitude,
        description: ITEM.description,
        ...(ITEM.averageRating !== undefined ? { averageRating: ITEM.averageRating } : {}),
        ...(ITEM.verifiedAt ? { geocodedAt: new Date(ITEM.verifiedAt) } : {}),
        openingHours: ITEM.openingHours as Prisma.InputJsonValue,
        // Conserva el teléfono cargado manualmente si el JSON aún tiene null.
        ...(EXISTING?.phone == null && ITEM.phone !== null ? { phone: ITEM.phone } : {}),
      },
      select: { id: true },
    });

    if (EXISTING === null) {
      venuesCreated += 1;
    } else {
      venuesUpdated += 1;
    }

    // Asegura configuración de zona horaria de Caracas para el cálculo de bloques.
    await _prisma.venueMonetizationSettings.upsert({
      where: { venueId: VENUE.id },
      create: {
        venueId: VENUE.id,
        timezone: 'America/Caracas',
      },
      update: {},
    });

    const EXISTING_COURTS = await _prisma.court.findMany({
      where: { venueId: VENUE.id },
      select: { id: true, name: true, pricePerHourCents: true },
    });
    const EXISTING_BY_NAME = new Map(EXISTING_COURTS.map((_c) => [_c.name, _c]));

    for (const COURT of ITEM.courts) {
      const EXISTING_COURT = EXISTING_BY_NAME.get(COURT.name);
      if (EXISTING_COURT !== undefined) {
        // Si la cancha estaba sin precio (0/null), carga el precio referencial del catálogo.
        if ((EXISTING_COURT.pricePerHourCents ?? 0) === 0 && COURT.pricePerHourCents > 0) {
          await _prisma.court.update({
            where: { id: EXISTING_COURT.id },
            data: { pricePerHourCents: COURT.pricePerHourCents },
          });
        }
        continue;
      }
      await _prisma.court.create({
        data: {
          venueId: VENUE.id,
          name: COURT.name,
          sportType: COURT.sportType,
          indoor: COURT.indoor,
          lighting: COURT.lighting,
          surfaceType: COURT.surfaceType,
          durationMinutes: COURT.durationMinutes,
          pricePerHourCents: COURT.pricePerHourCents,
          capacity: COURT.capacity,
          status: 'ACTIVE',
        },
      });
      courtsCreated += 1;
    }
  }

  console.info(
    `[seed:caracas] Listo: ${venuesCreated} clubes creados, ${venuesUpdated} actualizados, ${courtsCreated} canchas nuevas (total catálogo: ${VENUES.length}).`,
  );

  return { venuesCreated, venuesUpdated, courtsCreated, totalCatalog: VENUES.length };
}

async function seedCaracasVenuesCliSV(): Promise<void> {
  const DATABASE_URL = process.env.DATABASE_URL;
  if (DATABASE_URL === undefined || DATABASE_URL === '') {
    throw new Error('DATABASE_URL es obligatoria para importar los clubes de Caracas.');
  }

  const { prisma: PRISMA, pool: POOL } = createPrismaPgAdapterSV(DATABASE_URL);
  try {
    await importCaracasVenuesSV(PRISMA);
  } finally {
    await PRISMA.$disconnect();
    await POOL.end();
  }
}

const IS_DIRECT_RUN =
  process.argv[1] !== undefined &&
  resolve(process.argv[1]) === fileURLToPath(import.meta.url);

if (IS_DIRECT_RUN) {
  seedCaracasVenuesCliSV().catch((_err) => {
    console.error('[seed:caracas] Error importando clubes de Caracas:', _err);
    process.exitCode = 1;
  });
}
