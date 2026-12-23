import { AppError } from '../../domain/errors/app_error.js';
import type { PaymentMatchReadRepository } from '../../domain/ports/payment_match_read_repository.js';
import type { PaymentTransactionRepository } from '../../domain/ports/payment_transaction_repository.js';
import { moneyAmountDtoFromMinorSV, type MoneyAmountDTO } from '../dto/money.dto.js';
import { parseCurrencyCode } from '../../domain/money/currency_code.js';
import type { AssertTournamentOrganizerAccessUseCase } from './assert_tournament_organizer_access.use_case.js';

function majorUnitsToMinorSV(_value: number): bigint {
  return BigInt(Math.round(_value * 100));
}

export class GetMatchTransactionsSummaryUseCase {
  constructor(
    private readonly _matchReadRepository: PaymentMatchReadRepository,
    private readonly _transactionRepository: PaymentTransactionRepository,
    private readonly _assertOrganizerAccess: AssertTournamentOrganizerAccessUseCase | null = null,
  ) {}

  async executeSV(_matchId: string, _actorUserId?: string): Promise<{
    matchId: string;
    transactionCount: number;
    totalAmountBase: string;
    totalFeeAmount: string;
    totalAmount: string;
    pricingCurrency: string;
    totalAmountMoney: MoneyAmountDTO;
    totalAmountBaseMoney: MoneyAmountDTO;
    totalFeeAmountMoney: MoneyAmountDTO;
    pendingCount: number;
    confirmedCount: number;
    cancelledCount: number;
  }> {
    const MATCH = await this._matchReadRepository.findByIdSV(_matchId);
    if (MATCH === null) {
      throw new AppError('PARTIDO_NO_ENCONTRADO', 'El partido indicado no existe.', 404);
    }

    // Verifica que el actor sea participante, organizador o staff de la sede.
    if (_actorUserId !== undefined) {
      const MATCH_ACCESS = await this._matchReadRepository.findWithParticipantsSV(_matchId);
      if (MATCH_ACCESS === null) {
        throw new AppError('PARTIDO_NO_ENCONTRADO', 'El partido indicado no existe.', 404);
      }
      const IS_PARTICIPANT = MATCH_ACCESS.participants.some((_p) => _p.userId === _actorUserId);
      if (!IS_PARTICIPANT) {
        if (this._assertOrganizerAccess !== null) {
          await this._assertOrganizerAccess.executeSV({
            actorUserId: _actorUserId,
            organizerUserId: MATCH_ACCESS.organizerUserId,
            venueId: MATCH_ACCESS.venueId,
            forbiddenMessage: 'No tienes permisos para ver el resumen de pagos de este partido.',
          });
        } else if (MATCH_ACCESS.organizerUserId !== _actorUserId) {
          throw new AppError(
            'NO_AUTORIZADO',
            'No tienes permisos para ver el resumen de pagos de este partido.',
            403,
          );
        }
      }
    }

    const PRICING = parseCurrencyCode(MATCH.pricingCurrency);

    const ROWS = await this._transactionRepository.listByMatchSV(_matchId);
    let totalBase = 0;
    let totalFee = 0;
    let totalAll = 0;
    let pending = 0;
    let confirmed = 0;
    let cancelled = 0;

    for (const _r of ROWS) {
      totalBase += Number(_r.amountBase.toString());
      totalFee += Number(_r.feeAmount.toString());
      totalAll += Number(_r.amountTotal.toString());
      if (_r.status === 'PENDING') pending += 1;
      else if (_r.status === 'CONFIRMED') confirmed += 1;
      else if (_r.status === 'CANCELLED') cancelled += 1;
    }

    return {
      matchId: _matchId,
      transactionCount: ROWS.length,
      totalAmountBase: String(totalBase),
      totalFeeAmount: String(totalFee),
      totalAmount: String(totalAll),
      pricingCurrency: PRICING,
      totalAmountMoney: moneyAmountDtoFromMinorSV(PRICING, majorUnitsToMinorSV(totalAll)),
      totalAmountBaseMoney: moneyAmountDtoFromMinorSV(PRICING, majorUnitsToMinorSV(totalBase)),
      totalFeeAmountMoney: moneyAmountDtoFromMinorSV(PRICING, majorUnitsToMinorSV(totalFee)),
      pendingCount: pending,
      confirmedCount: confirmed,
      cancelledCount: cancelled,
    };
  }
}
