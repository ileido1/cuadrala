export type MatchStatus = 'SCHEDULED' | 'IN_PROGRESS' | 'FINISHED' | 'CANCELLED';

export type ListMatchesFiltersDTO = {
  sportId?: string;
  categoryId?: string;
  status?: MatchStatus;
  scheduledFrom?: Date;
  scheduledTo?: Date;
};

export type ListMyMatchesFiltersDTO = {
  statuses?: MatchStatus[];
  role?: 'CREATOR' | 'PARTICIPANT' | 'ANY';
  scheduledFrom?: Date;
  scheduledTo?: Date;
};

export type ListVenueMatchesFiltersDTO = {
  courtId?: string;
  from?: string; // YYYY-MM-DD (inicio del rango)
  to?: string;   // YYYY-MM-DD (fin del rango)
  date?: string; // YYYY-MM-DD (fecha puntual, se mantiene por compat)
  status?: 'SCHEDULED' | 'IN_PROGRESS' | 'FINISHED' | 'CANCELLED';
};

export type PageDTO = {
  page: number;
  limit: number;
};

export type MatchListItemDTO = {
  id: string;
  sportId: string;
  categoryId: string;
  categoryName?: string;
  type: 'AMERICANO' | 'REGULAR';
  status: 'SCHEDULED' | 'IN_PROGRESS' | 'FINISHED' | 'CANCELLED';
  scheduledAt: Date | null;
  pricePerPlayerCents: number;
  maxParticipants: number;
  participantCount: number;
  openSpots: number;
  clubName?: string | null | undefined;
  courtName?: string | null | undefined;
  surfaceType?: string | null | undefined;
  locationLabel?: string | null | undefined;
  pricingCurrency?: string | undefined;
  displayCurrency?: string | undefined;
};

export type MatchParticipantDTO = {
  userId: string | null;
  displayName?: string | null;
  joinedAt: Date;
  /** Indica si el participante tiene un pago confirmado en esta partida. */
  paymentConfirmed?: boolean;
};

export type MatchDetailResultDraftDTO = {
  id: string;
  version: number;
  status: 'DRAFT' | 'REJECTED' | 'FINALIZED';
  payload: unknown;
  proposedByUserId: string;
  proposedByName: string | null;
};

export type MatchDetailDTO = MatchListItemDTO & {
  /** Quien creó la partida; los clientes no deben suponer que es el primer participante. */
  organizerUserId: string;
  /** Fin del bloque de cancha (`scheduledAt` + duración de la reserva, o 90 min); null sin hora. */
  blockEndsAt: Date | null;
  courtId: string | null;
  venueId: string | null;
  /** `true` si la sede asociada está afiliada con pagos in-app; `false` si es club de directorio. */
  venueIsPartner?: boolean;
  clubName?: string | null | undefined;
  courtName?: string | null | undefined;
  locationLabel?: string | null | undefined;
  tournamentId: string | null;
  affectsElo?: boolean;
  gender?: string | null;
  participants: MatchParticipantDTO[];
  /** Último borrador de resultado del partido, si existe. */
  resultDraft?: MatchDetailResultDraftDTO | null;
  createdAt: Date;
  updatedAt: Date;
};

export interface MatchQueryRepository {
  listMatchesSV(
    _filters: ListMatchesFiltersDTO,
    _page: PageDTO,
  ): Promise<{ items: MatchListItemDTO[]; total: number }>;
  getMatchByIdSV(_matchId: string): Promise<MatchDetailDTO | null>;
  listMatchesByVenueSV(
    _venueId: string,
    _filters: ListVenueMatchesFiltersDTO,
    _page: PageDTO,
  ): Promise<{ items: (MatchListItemDTO & { courtId: string | null; courtName: string | null })[]; total: number }>;
  listMyMatchesSV(
    _userId: string,
    _filters: ListMyMatchesFiltersDTO,
    _page: PageDTO,
  ): Promise<{ items: MatchListItemDTO[]; total: number }>;
}

