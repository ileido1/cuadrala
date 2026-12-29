import type {
  PlayerSportProfileDTO,
  PlayerSportProfileRepository,
  UpsertPlayerSportProfileDTO,
} from '../../domain/ports/player_sport_profile_repository.js';
import { Prisma } from '../../generated/prisma/client.js';

import { PRISMA } from '../prisma_client.js';

async function ensurePlayerProfileIdSV(_userId: string): Promise<string> {
  try {
    const PROFILE = await PRISMA.playerProfile.upsert({
      where: { userId: _userId },
      create: { userId: _userId, updatedAt: new Date() },
      update: {},
      select: { id: true },
    });
    return PROFILE.id;
  } catch (_error) {
    // Bajo concurrencia (onboarding paralelo), upsert puede colisionar en (userId).
    if (_error instanceof Prisma.PrismaClientKnownRequestError && _error.code === 'P2002') {
      const EXISTING = await PRISMA.playerProfile.findUniqueOrThrow({
        where: { userId: _userId },
        select: { id: true },
      });
      return EXISTING.id;
    }
    throw _error;
  }
}

export class PrismaPlayerSportProfileRepository implements PlayerSportProfileRepository {
  async listByUserIdSV(_userId: string): Promise<PlayerSportProfileDTO[]> {
    const ROWS = await PRISMA.playerSportProfile.findMany({
      where: { playerProfile: { userId: _userId } },
      select: { id: true, sportId: true, skillLevel: true, sidePreference: true },
    });
    return ROWS.map((_r) => ({
      id: _r.id,
      sportId: _r.sportId,
      skillLevel: Number(_r.skillLevel),
      sidePreference: _r.sidePreference,
    }));
  }

  async replaceForUserSV(
    _userId: string,
    _items: UpsertPlayerSportProfileDTO[],
  ): Promise<PlayerSportProfileDTO[]> {
    // Asegura PlayerProfile fuera de la transacción para poder recuperar P2002 sin abortar el tx.
    const PROFILE_ID = await ensurePlayerProfileIdSV(_userId);

    return PRISMA.$transaction(async (_tx) => {
      await _tx.playerSportProfile.deleteMany({ where: { playerProfileId: PROFILE_ID } });

      if (_items.length > 0) {
        await _tx.playerSportProfile.createMany({
          data: _items.map((_i) => ({
            playerProfileId: PROFILE_ID,
            sportId: _i.sportId,
            skillLevel: _i.skillLevel,
            sidePreference: _i.sidePreference ?? 'ANY',
            updatedAt: new Date(),
          })),
        });
      }

      const ROWS = await _tx.playerSportProfile.findMany({
        where: { playerProfileId: PROFILE_ID },
        select: { id: true, sportId: true, skillLevel: true, sidePreference: true },
      });
      return ROWS.map((_r) => ({
        id: _r.id,
        sportId: _r.sportId,
        skillLevel: Number(_r.skillLevel),
        sidePreference: _r.sidePreference,
      }));
    });
  }
}
