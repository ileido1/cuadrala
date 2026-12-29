import type { ChatThreadDTO, ChatThreadRepository } from '../../domain/ports/chat_thread_repository.js';
import { Prisma } from '../../generated/prisma/client.js';
import { PRISMA } from '../prisma_client.js';

const CHAT_THREAD_SELECT = {
  id: true,
  matchId: true,
  tournamentId: true,
  createdAt: true,
} as const;

function isUniqueConstraintErrorSV(_error: unknown): boolean {
  return _error instanceof Prisma.PrismaClientKnownRequestError && _error.code === 'P2002';
}

export class PrismaChatThreadRepository implements ChatThreadRepository {
  async findByMatchIdSV(_matchId: string): Promise<ChatThreadDTO | null> {
    return await PRISMA.chatThread.findUnique({
      where: { matchId: _matchId },
      select: CHAT_THREAD_SELECT,
    });
  }

  async findByTournamentIdSV(_tournamentId: string): Promise<ChatThreadDTO | null> {
    return await PRISMA.chatThread.findUnique({
      where: { tournamentId: _tournamentId },
      select: CHAT_THREAD_SELECT,
    });
  }

  async getOrCreateForMatchSV(_matchId: string): Promise<ChatThreadDTO> {
    try {
      return await PRISMA.chatThread.upsert({
        where: { matchId: _matchId },
        update: {},
        create: { matchId: _matchId },
        select: CHAT_THREAD_SELECT,
      });
    } catch (_error) {
      // Bajo envíos simultáneos del primer mensaje, upsert puede colisionar en (matchId).
      if (isUniqueConstraintErrorSV(_error)) {
        return await PRISMA.chatThread.findUniqueOrThrow({
          where: { matchId: _matchId },
          select: CHAT_THREAD_SELECT,
        });
      }
      throw _error;
    }
  }

  async getOrCreateForTournamentSV(_tournamentId: string): Promise<ChatThreadDTO> {
    try {
      return await PRISMA.chatThread.upsert({
        where: { tournamentId: _tournamentId },
        update: {},
        create: { tournamentId: _tournamentId },
        select: CHAT_THREAD_SELECT,
      });
    } catch (_error) {
      // Bajo envíos simultáneos del primer mensaje, upsert puede colisionar en (tournamentId).
      if (isUniqueConstraintErrorSV(_error)) {
        return await PRISMA.chatThread.findUniqueOrThrow({
          where: { tournamentId: _tournamentId },
          select: CHAT_THREAD_SELECT,
        });
      }
      throw _error;
    }
  }
}
