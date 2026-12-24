/**
 * Seed idempotente de PRODUCCIÓN para Cuádrala (Fase 1).
 *
 * 1. Barre automáticamente restos del seed de desarrollo/QA si existieran
 *    (`placeId` con prefijo `seed:venue:` y usuarios `@test.dev`, junto con sus
 *    partidos, torneos y reservas QA). Nunca toca usuarios reales ni clubes
 *    del directorio de Caracas.
 * 2. Carga el catálogo base obligatorio (deportes, presets, categorías 8va–1ra,
 *    FeeRule base y tasas iniciales).
 * 3. Importa el directorio real de clubes de Caracas (`caracas_venues.json`,
 *    con `isPartner: false` y precios referenciales, sin sobrescribir clubes
 *    promovidos a Fase 2).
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
import type { Prisma, PrismaClient } from '../src/generated/prisma/client.js';
import { createPrismaPgAdapterSV } from '../src/infrastructure/prisma_pg_adapter.js';
import { importCaracasVenuesSV } from './seed-caracas-venues.js';

/**
 * Elimina únicamente fixtures del seed QA (`seed:venue:*` y `@test.dev`) en orden
 * seguro de claves foráneas (respetando `ON DELETE RESTRICT` en tablas financieras).
 */
async function purgeQaSeedDataSV(_prisma: PrismaClient): Promise<void> {
  const QA_VENUES = await _prisma.venue.findMany({
    where: { placeId: { startsWith: 'seed:venue:' } },
    select: { id: true },
  });
  const QA_USERS = await _prisma.user.findMany({
    where: { email: { endsWith: '@test.dev' } },
    select: { id: true },
  });

  if (QA_VENUES.length === 0 && QA_USERS.length === 0) {
    return;
  }

  const QA_VENUE_IDS = QA_VENUES.map((_v) => _v.id);
  const QA_USER_IDS = QA_USERS.map((_u) => _u.id);

  await _prisma.$transaction(async (_tx) => {
    const QA_COURTS =
      QA_VENUE_IDS.length > 0
        ? await _tx.court.findMany({
            where: { venueId: { in: QA_VENUE_IDS } },
            select: { id: true },
          })
        : [];
    const QA_COURT_IDS = QA_COURTS.map((_c) => _c.id);

    const MATCH_OR: Prisma.MatchWhereInput[] = [
      ...(QA_COURT_IDS.length > 0 ? [{ courtId: { in: QA_COURT_IDS } }] : []),
      ...(QA_USER_IDS.length > 0 ? [{ organizerUserId: { in: QA_USER_IDS } }] : []),
    ];
    const QA_MATCHES =
      MATCH_OR.length > 0
        ? await _tx.match.findMany({ where: { OR: MATCH_OR }, select: { id: true } })
        : [];
    const QA_MATCH_IDS = QA_MATCHES.map((_m) => _m.id);

    const TOURNAMENT_OR: Prisma.TournamentWhereInput[] = [
      ...(QA_VENUE_IDS.length > 0 ? [{ venueId: { in: QA_VENUE_IDS } }] : []),
      ...(QA_USER_IDS.length > 0 ? [{ organizerUserId: { in: QA_USER_IDS } }] : []),
    ];
    const QA_TOURNAMENTS =
      TOURNAMENT_OR.length > 0
        ? await _tx.tournament.findMany({ where: { OR: TOURNAMENT_OR }, select: { id: true } })
        : [];
    const QA_TOURNAMENT_IDS = QA_TOURNAMENTS.map((_t) => _t.id);

    const RESERVATION_OR: Prisma.ReservationWhereInput[] = [
      ...(QA_VENUE_IDS.length > 0 ? [{ venueId: { in: QA_VENUE_IDS } }] : []),
      ...(QA_USER_IDS.length > 0 ? [{ createdByUserId: { in: QA_USER_IDS } }] : []),
      ...(QA_USER_IDS.length > 0 ? [{ organizerUserId: { in: QA_USER_IDS } }] : []),
      ...(QA_MATCH_IDS.length > 0 ? [{ matchId: { in: QA_MATCH_IDS } }] : []),
    ];
    const QA_RESERVATIONS =
      RESERVATION_OR.length > 0
        ? await _tx.reservation.findMany({ where: { OR: RESERVATION_OR }, select: { id: true } })
        : [];
    const QA_RESERVATION_IDS = QA_RESERVATIONS.map((_r) => _r.id);

    // 1. Limpiar tablas financieras con ON DELETE RESTRICT antes de borrar reservas/partidos/usuarios.
    const TX_OR: Prisma.TransactionWhereInput[] = [
      ...(QA_USER_IDS.length > 0 ? [{ userId: { in: QA_USER_IDS } }] : []),
      ...(QA_MATCH_IDS.length > 0 ? [{ matchId: { in: QA_MATCH_IDS } }] : []),
      ...(QA_RESERVATION_IDS.length > 0 ? [{ reservationId: { in: QA_RESERVATION_IDS } }] : []),
    ];
    const QA_TRANSACTIONS =
      TX_OR.length > 0
        ? await _tx.transaction.findMany({ where: { OR: TX_OR }, select: { id: true } })
        : [];
    const QA_TX_IDS = QA_TRANSACTIONS.map((_t) => _t.id);

    const LEDGER_OR: Prisma.ReservationPaymentLedgerWhereInput[] = [
      ...(QA_RESERVATION_IDS.length > 0
        ? [{ reservationId: { in: QA_RESERVATION_IDS } }]
        : []),
      ...(QA_TX_IDS.length > 0 ? [{ transactionId: { in: QA_TX_IDS } }] : []),
      ...(QA_USER_IDS.length > 0 ? [{ actorUserId: { in: QA_USER_IDS } }] : []),
    ];
    if (LEDGER_OR.length > 0) {
      await _tx.reservationPaymentLedger.deleteMany({ where: { OR: LEDGER_OR } });
    }

    if (QA_TX_IDS.length > 0) {
      await _tx.currencyConversionRecord.deleteMany({
        where: { transactionId: { in: QA_TX_IDS } },
      });
    }

    const RECEIPT_OR: Prisma.TransactionReceiptWhereInput[] = [
      ...(QA_TX_IDS.length > 0 ? [{ transactionId: { in: QA_TX_IDS } }] : []),
      ...(QA_USER_IDS.length > 0 ? [{ uploaderUserId: { in: QA_USER_IDS } }] : []),
    ];
    if (RECEIPT_OR.length > 0) {
      await _tx.transactionReceipt.deleteMany({ where: { OR: RECEIPT_OR } });
    }

    if (QA_TX_IDS.length > 0) {
      await _tx.transaction.deleteMany({ where: { id: { in: QA_TX_IDS } } });
    }

    // 2. Borrar reservas, torneos, partidos, sedes y usuarios QA.
    if (QA_RESERVATION_IDS.length > 0) {
      await _tx.reservation.deleteMany({ where: { id: { in: QA_RESERVATION_IDS } } });
    }
    if (QA_TOURNAMENT_IDS.length > 0) {
      await _tx.tournament.deleteMany({ where: { id: { in: QA_TOURNAMENT_IDS } } });
    }
    if (QA_MATCH_IDS.length > 0) {
      await _tx.match.deleteMany({ where: { id: { in: QA_MATCH_IDS } } });
    }
    if (QA_VENUE_IDS.length > 0) {
      await _tx.venue.deleteMany({ where: { id: { in: QA_VENUE_IDS } } });
    }
    if (QA_USER_IDS.length > 0) {
      await _tx.user.deleteMany({ where: { id: { in: QA_USER_IDS } } });
    }
  });

  console.info(
    `[seed:prod] Barrido QA completado: ${QA_VENUE_IDS.length} clubes de prueba y ${QA_USER_IDS.length} usuarios @test.dev eliminados.`,
  );
}

async function seedProductionSV(): Promise<void> {
  const DATABASE_URL = process.env.DATABASE_URL;
  if (DATABASE_URL === undefined || DATABASE_URL === '') {
    throw new Error('DATABASE_URL es obligatoria para ejecutar seed:prod.');
  }

  const { prisma: PRISMA, pool: POOL } = createPrismaPgAdapterSV(DATABASE_URL);

  try {
    await purgeQaSeedDataSV(PRISMA);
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
