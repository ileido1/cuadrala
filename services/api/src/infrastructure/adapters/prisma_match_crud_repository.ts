import { AppError } from '../../domain/errors/app_error.js';
import type {
  CreateMatchInputDTO,
  MatchCrudRepository,
  MatchDetailDTO,
  UpdateMatchPatchDTO,
} from '../../domain/ports/match_crud_repository.js';

import {
  loadVenuePricingCurrencySV,
  reservationMoneyCreateFieldsSV,
} from '../prisma_money_fields.js';
import { PRISMA } from '../prisma_client.js';

const MATCH_SELECT = {
  id: true,
  sportId: true,
  categoryId: true,
  type: true,
  status: true,
  scheduledAt: true,
  courtId: true,
  tournamentId: true,
  pricePerPlayerCents: true,
  maxParticipants: true,
  affectsElo: true,
  gender: true,
  createdAt: true,
  updatedAt: true,
  _count: { select: { participants: true } },
} as const;

export function computeDetailDTOSV(_row: {
  id: string;
  sportId: string;
  categoryId: string;
  type: 'AMERICANO' | 'REGULAR';
  status: 'SCHEDULED' | 'IN_PROGRESS' | 'FINISHED' | 'CANCELLED';
  scheduledAt: Date | null;
  courtId: string | null;
  tournamentId: string | null;
  pricePerPlayerCents: number;
  maxParticipants: number;
  affectsElo: boolean;
  gender?: 'MALE' | 'FEMALE' | 'MIXED' | null;
  createdAt: Date;
  updatedAt: Date;
  _count: { participants: number };
}): MatchDetailDTO {
  return {
    id: _row.id,
    sportId: _row.sportId,
    categoryId: _row.categoryId,
    type: _row.type,
    status: _row.status,
    scheduledAt: _row.scheduledAt,
    courtId: _row.courtId,
    tournamentId: _row.tournamentId,
    pricePerPlayerCents: _row.pricePerPlayerCents,
    maxParticipants: _row.maxParticipants,
    participantCount: _row._count.participants,
    affectsElo: _row.affectsElo,
    ...(_row.gender != null ? { gender: _row.gender } : {}),
    createdAt: _row.createdAt,
    updatedAt: _row.updatedAt,
  };
}

export class PrismaMatchCrudRepository implements MatchCrudRepository {
  async createMatchSV(_input: CreateMatchInputDTO, _creatorUserId: string): Promise<MatchDetailDTO> {
    const LINKS_RESERVATION =
      _input.courtId !== undefined &&
      _input.scheduledAt !== undefined &&
      _input.venueId !== undefined;

    if (LINKS_RESERVATION) {
      const DURATION_MINUTES = _input.durationMinutes ?? 90;
      const PRICING_CURRENCY = await loadVenuePricingCurrencySV(PRISMA, _input.venueId!);
      const COURT = await PRISMA.court.findUnique({
        where: { id: _input.courtId! },
        select: { pricePerHourCents: true },
      });
      // Si la cancha tiene tarifa configurada, el servidor fija el precio oficial del partido.
      const RESOLVED_PRICE_CENTS =
        COURT?.pricePerHourCents != null && COURT.pricePerHourCents > 0
          ? Math.round((COURT.pricePerHourCents * DURATION_MINUTES) / 60)
          : (_input.pricePerPlayerCents ?? 0);
      let row;
      try {
        row = await PRISMA.$transaction(async (_tx) => {
          // Bloqueo transaccional por cancha para evitar reservas solapadas concurrentes.
          await _tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${`court:${_input.courtId!}`}))`;

          const NEW_START = _input.scheduledAt!.getTime();
          const NEW_END = NEW_START + DURATION_MINUTES * 60_000;
          const WINDOW_START = new Date(NEW_START - 24 * 60 * 60_000);
          const WINDOW_END = new Date(NEW_END);

          const LIVE_RESERVATIONS = await _tx.reservation.findMany({
            where: {
              courtId: _input.courtId!,
              status: { in: ['HELD', 'CONFIRMED'] },
              scheduledAt: { gte: WINDOW_START, lt: WINDOW_END },
            },
            select: { scheduledAt: true, durationMinutes: true },
          });

          const HAS_OVERLAP = LIVE_RESERVATIONS.some((_r) => {
            const EXISTING_START = _r.scheduledAt.getTime();
            const EXISTING_END = EXISTING_START + _r.durationMinutes * 60_000;
            return EXISTING_START < NEW_END && EXISTING_END > NEW_START;
          });
          if (HAS_OVERLAP) {
            throw new AppError(
              'CONFLICTO',
              'Ya existe una reserva confirmada para ese horario en esta cancha.',
              409,
            );
          }

          const MATCH = await _tx.match.create({
            data: {
              sportId: _input.sportId,
              categoryId: _input.categoryId,
              organizerUserId: _creatorUserId,
              type: _input.type,
              status: 'SCHEDULED',
              scheduledAt: _input.scheduledAt!,
              courtId: _input.courtId!,
              tournamentId: _input.tournamentId ?? null,
              pricePerPlayerCents: RESOLVED_PRICE_CENTS,
              maxParticipants: _input.maxParticipants,
              affectsElo: _input.affectsElo ?? true,
              ...(_input.gender !== undefined ? { gender: _input.gender } : {}),
              participants: {
                create: [{ userId: _creatorUserId }],
              },
            },
            select: MATCH_SELECT,
          });

          await _tx.reservation.create({
            data: {
              venueId: _input.venueId!,
              courtId: _input.courtId!,
              sportId: _input.sportId,
              categoryId: _input.categoryId,
              type: 'MATCH',
              scheduledAt: _input.scheduledAt!,
              durationMinutes: DURATION_MINUTES,
              status: 'CONFIRMED',
              visibility: 'PUBLISHED',
              matchStatus: 'SCHEDULED',
              matchId: MATCH.id,
              organizerUserId: _creatorUserId,
              createdByUserId: _creatorUserId,
              maxParticipants: _input.maxParticipants,
              pricePerPlayerCents: RESOLVED_PRICE_CENTS,
              notes: _input.notes ?? null,
              ...reservationMoneyCreateFieldsSV(PRICING_CURRENCY, null),
            },
          });

          return MATCH;
        });
      } catch (_error) {
        const CODE = (_error as { code?: unknown } | null)?.code;
        if (CODE === 'P2002') {
          throw new AppError(
            'CONFLICTO',
            'Ya existe una reserva confirmada para ese horario en esta cancha.',
            409,
          );
        }
        throw _error;
      }

      return computeDetailDTOSV(row);
    }

    const ROW = await PRISMA.match.create({
      data: {
        sportId: _input.sportId,
        categoryId: _input.categoryId,
        organizerUserId: _creatorUserId,
        type: _input.type,
        status: 'SCHEDULED',
        scheduledAt: _input.scheduledAt ?? null,
        courtId: _input.courtId ?? null,
        tournamentId: _input.tournamentId ?? null,
        pricePerPlayerCents: _input.pricePerPlayerCents ?? 0,
        maxParticipants: _input.maxParticipants,
        affectsElo: _input.affectsElo ?? true,
        ...(_input.gender !== undefined ? { gender: _input.gender } : {}),
        participants: {
          create: [{ userId: _creatorUserId }],
        },
      },
      select: MATCH_SELECT,
    });

    return computeDetailDTOSV(ROW);
  }

  async updateMatchSV(_matchId: string, _patch: UpdateMatchPatchDTO): Promise<MatchDetailDTO> {
    const ROW = await PRISMA.match.update({
      where: { id: _matchId },
      data: {
        ...(_patch.scheduledAt !== undefined ? { scheduledAt: _patch.scheduledAt } : {}),
        ...(_patch.courtId !== undefined ? { courtId: _patch.courtId } : {}),
        ...(_patch.pricePerPlayerCents !== undefined ? { pricePerPlayerCents: _patch.pricePerPlayerCents } : {}),
        ...(_patch.maxParticipants !== undefined ? { maxParticipants: _patch.maxParticipants } : {}),
      },
      select: MATCH_SELECT,
    });

    return computeDetailDTOSV(ROW);
  }

  async cancelMatchSV(_matchId: string): Promise<MatchDetailDTO> {
    const ROW = await PRISMA.$transaction(async (_tx) => {
      const DRAFTS = await _tx.matchResultDraft.findMany({
        where: { matchId: _matchId },
        select: { id: true },
      });
      const DRAFT_IDS = DRAFTS.map((_d) => _d.id);
      if (DRAFT_IDS.length > 0) {
        await _tx.matchResultConfirmation.deleteMany({ where: { draftId: { in: DRAFT_IDS } } });
        await _tx.matchResultDraft.deleteMany({ where: { id: { in: DRAFT_IDS } } });
      }

      // Libera la reserva de cancha vinculada para que el horario vuelva a estar disponible.
      await _tx.reservation.updateMany({
        where: {
          matchId: _matchId,
          status: { in: ['HELD', 'CONFIRMED'] },
        },
        data: {
          status: 'CANCELLED',
          matchStatus: 'CANCELLED',
        },
      });

      return _tx.match.update({
        where: { id: _matchId },
        data: { status: 'CANCELLED' },
        select: MATCH_SELECT,
      });
    });

    return computeDetailDTOSV(ROW);
  }
}

