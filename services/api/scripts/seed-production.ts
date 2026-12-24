/**
 * Seed idempotente de PRODUCCIÓN para Cuádrala (Fase 1).
 *
 * Carga únicamente los datos reales necesarios para operar:
 *  1. Catálogo base: deportes de raqueta, presets de torneos, categorías 8va–1ra,
 *     regla de comisión base y tasas de cambio iniciales.
 *  2. Directorio real de clubes de Caracas (`prisma/data/caracas_venues.json`,
 *     con `isPartner: false` y sin sobrescribir clubes ya promovidos a Fase 2).
 *
 * NO crea clubes de prueba, usuarios `@test.dev`, partidos ni torneos ficticios.
 *
 * Ejecutar: `npm run seed:prod` (requiere DATABASE_URL).
 */
import 'dotenv/config';

import {
  seedCatalogSV,
  seedExchangeRatesSV,
  seedFeeRuleSV,
  seedSportCategoriesSV,
} from '../prisma/seed_base_catalog.js';
import { createPrismaPgAdapterSV } from '../src/infrastructure/prisma_pg_adapter.js';
import { importCaracasVenuesSV } from './seed-caracas-venues.js';

async function seedProductionSV(): Promise<void> {
  const DATABASE_URL = process.env.DATABASE_URL;
  if (DATABASE_URL === undefined || DATABASE_URL === '') {
    throw new Error('DATABASE_URL es obligatoria para ejecutar seed:prod.');
  }

  const { prisma: PRISMA, pool: POOL } = createPrismaPgAdapterSV(DATABASE_URL);

  try {
    await seedCatalogSV(PRISMA);
    await seedSportCategoriesSV(PRISMA);
    await seedFeeRuleSV(PRISMA);
    await seedExchangeRatesSV(PRISMA);
    await importCaracasVenuesSV(PRISMA);

    console.info(
      '[seed:prod] Base de datos lista para producción (catálogo base + clubes reales de Caracas, sin datos QA).',
    );
  } finally {
    await PRISMA.$disconnect();
    await POOL.end();
  }
}

seedProductionSV().catch((_err) => {
  console.error('[seed:prod] Error ejecutando seed de producción:', _err);
  process.exitCode = 1;
});
