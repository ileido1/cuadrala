export type PaymentMatchWithParticipantsDTO = {
  id: string;
  venueId: string | null;
  organizerUserId: string;
  /** Precio total configurado del partido en centavos (opcional para tests legacy). */
  pricePerPlayerCents?: number;
  maxParticipants?: number;
  participants: Array<{ userId: string }>;
};

export type PaymentMatchSummaryContextDTO = {
  id: string;
  pricingCurrency: string;
};

export interface PaymentMatchReadRepository {
  findByIdSV(_matchId: string): Promise<PaymentMatchSummaryContextDTO | null>;
  findWithParticipantsSV(
    _matchId: string,
  ): Promise<PaymentMatchWithParticipantsDTO | null>;
}
