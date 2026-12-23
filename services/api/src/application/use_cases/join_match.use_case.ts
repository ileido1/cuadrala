import { AppError } from '../../domain/errors/app_error.js';
import type { MatchParticipationRepository } from '../../domain/ports/match_participation_repository.js';
import type { MatchReadRepository } from '../../domain/ports/match_read_repository.js';
import type { UserCategoryRepository } from '../../domain/ports/user_category_repository.js';
import { venueWallClockNowSV } from '../../domain/services/venue/venue_opening_hours.service.js';
import type { CreateMatchPlayerJoinedNotificationEventUseCase } from './create_match_player_joined_notification_event.use_case.js';

export class JoinMatchUseCase {
  constructor(
    private readonly _matchReadRepository: MatchReadRepository,
    private readonly _matchParticipationRepository: MatchParticipationRepository,
    private readonly _userCategoryRepository: UserCategoryRepository,
    private readonly _createMatchPlayerJoinedNotificationEvent: CreateMatchPlayerJoinedNotificationEventUseCase | null = null,
  ) {}

  async executeSV(_matchId: string, _userId: string): Promise<{ matchId: string; userId: string }> {
    const MATCH = await this._matchReadRepository.findByIdSV(_matchId);
    if (MATCH === null) {
      throw new AppError('PARTIDO_NO_ENCONTRADO', 'El partido indicado no existe.', 404);
    }

    if (MATCH.status !== 'SCHEDULED') {
      throw new AppError('PARTIDO_NO_ABIERTO', 'El partido no está abierto para unirse.', 409);
    }

    if (
      MATCH.scheduledAt != null &&
      MATCH.scheduledAt.getTime() < venueWallClockNowSV(new Date(), 'America/Caracas').getTime()
    ) {
      throw new AppError('PARTIDO_EXPIRADO', 'El horario de este partido ya pasó.', 409);
    }

    const HAS_CATEGORY = MATCH.affectsElo
      ? await this._userCategoryRepository.userHasCategoryForSportSV(
          _userId,
          MATCH.sportId,
          MATCH.categoryId,
        )
      : await this._userCategoryRepository.userHasAnyCategoryForSportSV(_userId, MATCH.sportId);
    if (!HAS_CATEGORY) {
      throw new AppError(
        'CATEGORIA_NO_COMPATIBLE',
        'Tu categoría no es compatible con la categoría del partido.',
        403,
      );
    }

    const RESULT = await this._matchParticipationRepository.addParticipantAtomicallySV(
      _matchId,
      _userId,
      MATCH.maxParticipants,
    );
    if (RESULT === 'ALREADY_JOINED') {
      throw new AppError('YA_UNIDO', 'Ya estás unido a este partido.', 409);
    }
    if (RESULT === 'MATCH_FULL') {
      throw new AppError('PARTIDO_LLENO', 'El partido ya está completo.', 409);
    }

    await this._notifyExistingParticipantsSV({
      matchId: _matchId,
      categoryId: MATCH.categoryId,
      joinedUserId: _userId,
    });

    return { matchId: _matchId, userId: _userId };
  }

  private async _notifyExistingParticipantsSV(_input: {
    matchId: string;
    categoryId: string;
    joinedUserId: string;
  }): Promise<void> {
    if (this._createMatchPlayerJoinedNotificationEvent === null) {
      return;
    }
    try {
      const PARTICIPANT_IDS =
        await this._matchParticipationRepository.listParticipantUserIdsSV(_input.matchId);
      const RECIPIENTS = PARTICIPANT_IDS.filter((_id) => _id !== _input.joinedUserId);
      if (RECIPIENTS.length === 0) {
        return;
      }
      await this._createMatchPlayerJoinedNotificationEvent.executeSV({
        matchId: _input.matchId,
        categoryId: _input.categoryId,
        userIds: RECIPIENTS,
        payload: {
          kind: 'MATCH_PLAYER_JOINED',
          joinedUserId: _input.joinedUserId,
        },
      });
    } catch {
      // No bloquear el join si falla la notificación.
    }
  }
}
