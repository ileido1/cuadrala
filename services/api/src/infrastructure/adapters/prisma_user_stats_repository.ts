import type { UserStatsDTO, UserStatsRepository } from '../../domain/ports/user_stats_repository.js';

import { PRISMA } from '../prisma_client.js';

export class PrismaUserStatsRepository implements UserStatsRepository {
  async getUserStatsSV(_userId: string): Promise<UserStatsDTO | null> {
    const USER = await PRISMA.user.findUnique({ where: { id: _userId }, select: { id: true } });
    if (USER === null) return null;

    // Agregación directa en PostgreSQL para evitar cargar todo el historial de scores en memoria.
    const [ROW] = await PRISMA.$queryRaw<Array<{ gamesPlayed: bigint; points: bigint }>>`
      SELECT
        COUNT(DISTINCT mr."matchId")::bigint AS "gamesPlayed",
        COALESCE(SUM(mrs."points"), 0)::bigint AS "points"
      FROM "MatchResultScore" mrs
      INNER JOIN "MatchResult" mr ON mr."id" = mrs."resultId"
      WHERE mrs."userId" = ${_userId}
    `;

    const GAMES_PLAYED = Number(ROW?.gamesPlayed ?? 0n);
    const POINTS = Number(ROW?.points ?? 0n);

    return {
      userId: _userId,
      gamesPlayed: GAMES_PLAYED,
      points: POINTS,
      matchesPlayed: GAMES_PLAYED,
      matchesWon: 0,
      matchesLost: 0,
      winRate: 0,
    };
  }
}

