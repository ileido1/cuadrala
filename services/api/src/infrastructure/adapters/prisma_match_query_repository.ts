import { matchBlockEndsAtSV } from '../../domain/match_lifecycle/match_block.js';
import type {
  ListMatchesFiltersDTO,
  ListMyMatchesFiltersDTO,
  ListVenueMatchesFiltersDTO,
  MatchDetailDTO,
  MatchListItemDTO,
  MatchQueryRepository,
  PageDTO,
} from '../../domain/ports/match_query_repository.js';

import type { Prisma, PrismaClient } from '../../generated/prisma/client.js';

type MatchListRow = {
  id: string;
  sportId: string;
  categoryId: string;
  category: { name: string } | null;
  type: 'AMERICANO' | 'REGULAR';
  status: 'SCHEDULED' | 'IN_PROGRESS' | 'FINISHED' | 'CANCELLED';
  scheduledAt: Date | null;
  pricePerPlayerCents: number;
  maxParticipants: number;
  _count: { participants: number };
  court?: null | {
    name: string;
    surfaceType?: string | null;
    venue?: {
      name: string;
      pricingCurrency: string;
      displayCurrency: string;
      addressLine1: string | null;
      addressCity: string | null;
      formattedAddress: string | null;
      address: string | null;
    };
  };
};

export function toListItemDTO(_row: MatchListRow): MatchListItemDTO {
  const PARTICIPANT_COUNT = _row._count.participants;
  const OPEN_SPOTS = Math.max(0, _row.maxParticipants - PARTICIPANT_COUNT);
  const CLUB_NAME = _row.court?.venue?.name;
  const COURT_NAME = _row.court?.name;
  const SURFACE_TYPE = _row.court?.surfaceType ?? undefined;
  const LOCATION_LABEL =
    _row.court?.venue?.addressLine1 ??
    _row.court?.venue?.formattedAddress ??
    _row.court?.venue?.address ??
    _row.court?.venue?.addressCity ??
    undefined;

  return {
    id: _row.id,
    sportId: _row.sportId,
    categoryId: _row.categoryId,
    ...(_row.category !== null ? { categoryName: _row.category.name } : {}),
    type: _row.type,
    status: _row.status,
    scheduledAt: _row.scheduledAt,
    pricePerPlayerCents: _row.pricePerPlayerCents,
    maxParticipants: _row.maxParticipants,
    participantCount: PARTICIPANT_COUNT,
    openSpots: OPEN_SPOTS,
    ...(CLUB_NAME !== undefined ? { clubName: CLUB_NAME } : {}),
    ...(COURT_NAME !== undefined ? { courtName: COURT_NAME } : {}),
    ...(SURFACE_TYPE !== undefined ? { surfaceType: SURFACE_TYPE } : {}),
    ...(LOCATION_LABEL !== undefined ? { locationLabel: LOCATION_LABEL } : {}),
    ...(_row.court?.venue?.pricingCurrency !== undefined
      ? { pricingCurrency: _row.court.venue.pricingCurrency }
      : {}),
    ...(_row.court?.venue?.displayCurrency !== undefined
      ? { displayCurrency: _row.court.venue.displayCurrency }
      : {}),
  };
}

export class PrismaMatchQueryRepository implements MatchQueryRepository {
  constructor(private readonly _prisma: PrismaClient) {}
  async listMatchesSV(
    _filters: ListMatchesFiltersDTO,
    _page: PageDTO,
  ): Promise<{ items: MatchListItemDTO[]; total: number }> {
    const WHERE = {
      ...(_filters.sportId !== undefined ? { sportId: _filters.sportId } : {}),
      ...(_filters.categoryId !== undefined ? { categoryId: _filters.categoryId } : {}),
      ...(_filters.status !== undefined ? { status: _filters.status } : {}),
      ...(_filters.scheduledFrom !== undefined || _filters.scheduledTo !== undefined
        ? {
            scheduledAt: {
              ...(_filters.scheduledFrom !== undefined ? { gte: _filters.scheduledFrom } : {}),
              ...(_filters.scheduledTo !== undefined ? { lte: _filters.scheduledTo } : {}),
            },
          }
        : {}),
    };

    const SKIP = (_page.page - 1) * _page.limit;
    const TAKE = _page.limit;

    const [TOTAL, ROWS] = await this._prisma.$transaction([
      this._prisma.match.count({ where: WHERE }),
      this._prisma.match.findMany({
        where: WHERE,
        orderBy: [{ scheduledAt: 'asc' }, { createdAt: 'desc' }],
        skip: SKIP,
        take: TAKE,
        select: {
          id: true,
          sportId: true,
          categoryId: true,
          category: { select: { name: true } },
          type: true,
          status: true,
          scheduledAt: true,
          pricePerPlayerCents: true,
          maxParticipants: true,
          _count: { select: { participants: true } },
        },
      }),
    ]);

    return { items: ROWS.map(toListItemDTO), total: TOTAL };
  }

  async getMatchByIdSV(_matchId: string): Promise<MatchDetailDTO | null> {
    const ROW = await this._prisma.match.findUnique({
      where: { id: _matchId },
      select: {
        id: true,
        sportId: true,
        categoryId: true,
        category: { select: { name: true } },
        type: true,
        status: true,
        scheduledAt: true,
        pricePerPlayerCents: true,
        maxParticipants: true,
        courtId: true,
        court: {
          select: {
            name: true,
            venue: {
              select: {
                id: true,
                name: true,
                isPartner: true,
                pricingCurrency: true,
                displayCurrency: true,
                addressLine1: true,
                addressCity: true,
                formattedAddress: true,
                address: true,
              },
            },
          },
        },
        tournamentId: true,
        organizerUserId: true,
        affectsElo: true,
        gender: true,
        reservation: { select: { durationMinutes: true } },
        createdAt: true,
        updatedAt: true,
        _count: { select: { participants: true } },
        participants: {
          select: {
            userId: true,
            createdAt: true,
            user: { select: { name: true } },
          },
          orderBy: [{ createdAt: 'asc' }],
        },
        transactions: {
          where: { status: 'CONFIRMED' },
          select: { userId: true },
        },
        resultDrafts: {
          orderBy: [{ version: 'desc' }],
          take: 1,
          select: {
            id: true,
            version: true,
            status: true,
            payload: true,
            proposedByUserId: true,
            proposedByUser: { select: { name: true } },
          },
        },
      },
    });

    if (ROW === null) return null;

    const BASE = toListItemDTO(ROW);
    const CLUB_NAME = ROW.court?.venue?.name;
    const COURT_NAME = ROW.court?.name;
    const LOCATION_LABEL =
      ROW.court?.venue?.addressLine1 ??
      ROW.court?.venue?.formattedAddress ??
      ROW.court?.venue?.address ??
      ROW.court?.venue?.addressCity ??
      undefined;

    const CONFIRMED_PAYMENT_USER_IDS = new Set(ROW.transactions.map((_t) => _t.userId));

    return {
      ...BASE,
      organizerUserId: ROW.organizerUserId,
      //? Mismo cálculo que usa el worker para cerrar la partida (S3).
      blockEndsAt: ROW.scheduledAt === null
        ? null
        : matchBlockEndsAtSV(ROW.scheduledAt, ROW.reservation?.durationMinutes ?? null),
      courtId: ROW.courtId,
      venueId: ROW.court?.venue.id ?? null,
      ...(ROW.court?.venue !== undefined
        ? { venueIsPartner: ROW.court.venue.isPartner }
        : {}),
      ...(CLUB_NAME !== undefined ? { clubName: CLUB_NAME } : {}),
      ...(COURT_NAME !== undefined ? { courtName: COURT_NAME } : {}),
      ...(LOCATION_LABEL !== undefined ? { locationLabel: LOCATION_LABEL } : {}),
      tournamentId: ROW.tournamentId,
      affectsElo: ROW.affectsElo,
      gender: ROW.gender ?? null,
      participants: ROW.participants.map((_p) => ({
        userId: _p.userId,
        displayName: _p.user?.name ?? null,
        joinedAt: _p.createdAt,
        paymentConfirmed: _p.userId !== null && CONFIRMED_PAYMENT_USER_IDS.has(_p.userId),
      })),
      resultDraft:
        ROW.resultDrafts[0] !== undefined
          ? {
              id: ROW.resultDrafts[0].id,
              version: ROW.resultDrafts[0].version,
              status: ROW.resultDrafts[0].status,
              payload: ROW.resultDrafts[0].payload,
              proposedByUserId: ROW.resultDrafts[0].proposedByUserId,
              proposedByName: ROW.resultDrafts[0].proposedByUser?.name ?? null,
            }
          : null,
      createdAt: ROW.createdAt,
      updatedAt: ROW.updatedAt,
    };
  }

  async listMyMatchesSV(
    _userId: string,
    _filters: ListMyMatchesFiltersDTO,
    _page: PageDTO,
  ): Promise<{ items: MatchListItemDTO[]; total: number }> {
    const OR_CLAUSES: Prisma.MatchWhereInput[] = [];

    const ROLE = _filters.role ?? 'ANY';
    if (ROLE === 'CREATOR' || ROLE === 'ANY') {
      OR_CLAUSES.push({ organizerUserId: _userId });
    }
    if (ROLE === 'PARTICIPANT' || ROLE === 'ANY') {
      OR_CLAUSES.push({ participants: { some: { userId: _userId } } });
    }

    const WHERE: Prisma.MatchWhereInput = {
      OR: OR_CLAUSES,
      ...(_filters.statuses !== undefined && _filters.statuses.length > 0
        ? { status: { in: _filters.statuses } }
        : {}),
      ...(_filters.scheduledFrom !== undefined || _filters.scheduledTo !== undefined
        ? {
            scheduledAt: {
              ...(_filters.scheduledFrom !== undefined ? { gte: _filters.scheduledFrom } : {}),
              ...(_filters.scheduledTo !== undefined ? { lte: _filters.scheduledTo } : {}),
            },
          }
        : {}),
    };

    const SKIP = (_page.page - 1) * _page.limit;
    const TAKE = _page.limit;

    const [TOTAL, ROWS] = await this._prisma.$transaction([
      this._prisma.match.count({ where: WHERE }),
      this._prisma.match.findMany({
        where: WHERE,
        orderBy: [{ scheduledAt: 'asc' }, { createdAt: 'desc' }],
        skip: SKIP,
        take: TAKE,
        select: {
          id: true,
          sportId: true,
          categoryId: true,
          category: { select: { name: true } },
          type: true,
          status: true,
          scheduledAt: true,
          pricePerPlayerCents: true,
          maxParticipants: true,
          _count: { select: { participants: true } },
          court: {
            select: {
              name: true,
              surfaceType: true,
              venue: {
                select: {
                  name: true,
                  pricingCurrency: true,
                  displayCurrency: true,
                  addressLine1: true,
                  addressCity: true,
                  formattedAddress: true,
                  address: true,
                },
              },
            },
          },
        },
      }),
    ]);

    return { items: ROWS.map(toListItemDTO), total: TOTAL };
  }

  async listMatchesByVenueSV(
    _venueId: string,
    _filters: ListVenueMatchesFiltersDTO,
    _page: PageDTO,
  ): Promise<{ items: (MatchListItemDTO & { courtId: string | null; courtName: string | null })[]; total: number }> {
    const { courtId, from, to, date, status } = _filters;

    const WHERE: Prisma.MatchWhereInput = {
      court: { venueId: _venueId },
      ...(courtId !== undefined ? { courtId } : {}),
      ...(status !== undefined ? { status } : {}),
      ...(date !== undefined
        ? {
            scheduledAt: {
              gte: new Date(`${date}T00:00:00.000Z`),
              lt: new Date(`${date}T23:59:59.999Z`),
            },
          }
        : {}),
      ...(from !== undefined || to !== undefined
        ? {
            scheduledAt: {
              ...(from !== undefined ? { gte: new Date(`${from}T00:00:00.000Z`) } : {}),
              ...(to !== undefined ? { lte: new Date(`${to}T23:59:59.999Z`) } : {}),
            },
          }
        : {}),
    };

    const SKIP = (_page.page - 1) * _page.limit;
    const TAKE = _page.limit;

    const [TOTAL, ROWS] = await this._prisma.$transaction([
      this._prisma.match.count({ where: WHERE }),
      this._prisma.match.findMany({
        where: WHERE,
        orderBy: [{ scheduledAt: 'asc' }, { createdAt: 'desc' }],
        skip: SKIP,
        take: TAKE,
        select: {
          id: true,
          sportId: true,
          categoryId: true,
          category: { select: { name: true } },
          type: true,
          status: true,
          scheduledAt: true,
          pricePerPlayerCents: true,
          maxParticipants: true,
          courtId: true,
          court: { select: { name: true } },
          _count: { select: { participants: true } },
        },
      }),
    ]);

    return {
      items: ROWS.map((_row) => ({
        ...toListItemDTO(_row),
        courtId: _row.courtId,
        courtName: _row.court?.name ?? null,
      })),
      total: TOTAL,
    };
  }
}

