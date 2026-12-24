/**
 * Catálogo base obligatorio para cualquier entorno (desarrollo y producción):
 * deportes de raqueta, presets de torneos, categorías ordinales 8va–1ra,
 * regla de comisión base y tasas de cambio iniciales.
 *
 * Totalmente idempotente: no sobreescribe configuraciones modificadas ni
 * cotizaciones reales existentes.
 */
import {
  RACKET_CATEGORY_DEFS,
  RACKET_SPORT_CODES,
  SPORT_NAMES,
} from '../src/domain/services/category/sport_classification_catalog.js';
import { FORMAT_PRESET_V1_PARAMETERS_SCHEMAS } from '../src/domain/services/tournament/format_preset_parameters_catalog.js';
import { GROUPS_PLUS_KNOCKOUT_DEFAULT_PARAMETERS } from '../src/domain/groups_plus_knockout/groups_plus_knockout_schedule_generator.js';
import { Prisma, type PrismaClient } from '../src/generated/prisma/client.js';

export async function seedCatalogSV(_prisma: PrismaClient): Promise<void> {
  const SPORTS_TO_SEED: Array<{ code: string; name: string }> = RACKET_SPORT_CODES.map(
    (_code) => ({ code: _code, name: SPORT_NAMES[_code] ?? _code }),
  );

  const PRESETS_V1: Array<{
    code: string;
    name: string;
    defaultParameters: Prisma.InputJsonValue;
    parametersSchema?: Prisma.InputJsonValue;
  }> = [
    {
      code: 'AMERICANO',
      name: 'Americano',
      defaultParameters: { rounds: 3, courts: 1 },
      parametersSchema: FORMAT_PRESET_V1_PARAMETERS_SCHEMAS.AMERICANO as Prisma.InputJsonValue,
    },
    {
      code: 'ROUND_ROBIN',
      name: 'Todos contra todos',
      defaultParameters: { doubleRound: false },
      parametersSchema: FORMAT_PRESET_V1_PARAMETERS_SCHEMAS.ROUND_ROBIN as Prisma.InputJsonValue,
    },
    {
      code: 'SINGLE_ELIMINATION',
      name: 'Eliminación simple',
      defaultParameters: { thirdPlaceMatch: false },
      parametersSchema:
        FORMAT_PRESET_V1_PARAMETERS_SCHEMAS.SINGLE_ELIMINATION as Prisma.InputJsonValue,
    },
    {
      code: 'GROUPS_PLUS_KNOCKOUT',
      name: 'Grupos + eliminación',
      defaultParameters: GROUPS_PLUS_KNOCKOUT_DEFAULT_PARAMETERS as Prisma.InputJsonValue,
      parametersSchema:
        FORMAT_PRESET_V1_PARAMETERS_SCHEMAS.GROUPS_PLUS_KNOCKOUT as Prisma.InputJsonValue,
    },
  ];

  const SEEDED_SPORTS = await Promise.all(
    SPORTS_TO_SEED.map(async (_sport) =>
      _prisma.sport.upsert({
        where: { code: _sport.code },
        create: { code: _sport.code, name: _sport.name },
        update: { name: _sport.name },
      }),
    ),
  );

  for (const SPORT of SEEDED_SPORTS) {
    for (const PRESET of PRESETS_V1) {
      const EXISTING = await _prisma.tournamentFormatPreset.findUnique({
        where: {
          sportId_code_version: {
            sportId: SPORT.id,
            code: PRESET.code,
            version: 1,
          },
        },
        select: { id: true },
      });

      if (EXISTING !== null) {
        // Si ya existe versionado, conserva isActive/effectiveFrom intactos.
        continue;
      }

      await _prisma.tournamentFormatPreset.create({
        data: {
          sportId: SPORT.id,
          code: PRESET.code,
          version: 1,
          name: PRESET.name,
          schemaVersion: 1,
          defaultParameters: PRESET.defaultParameters,
          ...(PRESET.parametersSchema ? { parametersSchema: PRESET.parametersSchema } : {}),
        },
      });
    }
  }

  console.log(
    `[seed] Catálogo: deportes ${SPORTS_TO_SEED.map((_s) => _s.code).join(', ')} y presets v1 ${PRESETS_V1.map((_p) => _p.code).join(', ')} por deporte.`,
  );

  const TENNIS_SPORT = SEEDED_SPORTS.find((_s) => _s.code === 'TENNIS');
  if (TENNIS_SPORT) {
    const TENNIS_V2_EXISTING = await _prisma.tournamentFormatPreset.findUnique({
      where: {
        sportId_code_version: {
          sportId: TENNIS_SPORT.id,
          code: 'ROUND_ROBIN',
          version: 2,
        },
      },
      select: { id: true },
    });

    if (TENNIS_V2_EXISTING === null) {
      await _prisma.tournamentFormatPreset.create({
        data: {
          sportId: TENNIS_SPORT.id,
          code: 'ROUND_ROBIN',
          version: 2,
          name: 'Todos contra todos (con formato)',
          schemaVersion: 1,
          defaultParameters: { doubleRound: false, format: 'SINGLES' },
          parametersSchema: [
            { key: 'doubleRound', type: 'boolean', label: 'Doble vuelta', required: false },
            {
              key: 'format',
              type: 'enum',
              label: 'Categoría de juego',
              required: true,
              options: [
                { value: 'SINGLES', label: 'Singles' },
                { value: 'DOUBLES', label: 'Dobles' },
              ],
            },
          ],
          isActive: true,
        },
      });
      console.log('[seed] Tennis ROUND_ROBIN v2 (con formato) creada.');
    }
  }
}

export async function seedSportCategoriesSV(_prisma: PrismaClient): Promise<void> {
  // Todos los deportes soportados usan el esquema ordinal 8va–1ra.
  for (const CODE of RACKET_SPORT_CODES) {
    const SPORT = await _prisma.sport.findUnique({ where: { code: CODE } });
    if (SPORT === null) continue;

    for (const DEF of RACKET_CATEGORY_DEFS) {
      await _prisma.category.upsert({
        where: { sportId_slug: { sportId: SPORT.id, slug: DEF.slug } },
        create: {
          sportId: SPORT.id,
          slug: DEF.slug,
          name: DEF.name,
          scheme: 'RACKET_ORDINAL',
          skillBand: DEF.skillBand,
          sortOrder: DEF.sortOrder,
        },
        update: {
          name: DEF.name,
          scheme: 'RACKET_ORDINAL',
          skillBand: DEF.skillBand,
          sortOrder: DEF.sortOrder,
        },
      });
    }
  }

  console.log(
    `[seed] Categorías ordinales 8va–1ra para ${RACKET_SPORT_CODES.join(', ')}.`,
  );
}

export async function seedFeeRuleSV(_prisma: PrismaClient): Promise<void> {
  const EXISTING = await _prisma.feeRule.findFirst({
    where: { scope: 'MATCH', isActive: true },
  });

  if (EXISTING !== null) {
    console.log('[seed] Ya existe una FeeRule MATCH activa; no se crea otra.');
    return;
  }

  await _prisma.feeRule.create({
    data: {
      scope: 'MATCH',
      type: 'PERCENTAGE',
      value: new Prisma.Decimal('5.0000'),
      isActive: true,
    },
  });

  console.log('[seed] FeeRule por defecto creada: MATCH, 5% (porcentaje).');
}

export async function seedExchangeRatesSV(_prisma: PrismaClient): Promise<void> {
  // Valores de arranque (source=seed); el worker de tasas los reemplaza por las cotizaciones reales.
  const EXCHANGE_RATES = [
    { countryCode: 'VE', currency: 'USD', rateToBs: 50.0000, source: 'seed' },
    { countryCode: 'VE', currency: 'EUR', rateToBs: 55.0000, source: 'seed' },
  ];

  const EFFECTIVE_DATE = new Date(
    new Intl.DateTimeFormat('en-CA', {
      timeZone: 'America/Caracas',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).format(new Date()) + 'T00:00:00.000Z',
  );

  await Promise.all(
    EXCHANGE_RATES.map(async (_rate) =>
      _prisma.exchangeRate.upsert({
        where: {
          countryCode_currency_effectiveDate: {
            countryCode: _rate.countryCode,
            currency: _rate.currency,
            effectiveDate: EFFECTIVE_DATE,
          },
        },
        create: {
          countryCode: _rate.countryCode,
          currency: _rate.currency,
          rateToBs: new Prisma.Decimal(_rate.rateToBs.toString()),
          source: _rate.source,
          effectiveDate: EFFECTIVE_DATE,
        },
        // Conserva cotizaciones reales ya obtenidas para la fecha.
        update: {},
      }),
    ),
  );

  console.log(
    '[seed] Tasas de arranque creadas (source=seed): VE/USD @ 50 BS, VE/EUR @ 55 BS. '
    + 'El worker de tasas las reemplaza por las reales al arrancar la API.',
  );
}
