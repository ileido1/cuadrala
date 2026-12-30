import { AppError } from '../../domain/errors/app_error.js';
import type {
  QuickMatchRepository,
  QuickMatchSearchDTO,
  QuickMatchSlot,
} from '../../domain/ports/quick_match_repository.js';
import type { UserCategoryRepository } from '../../domain/ports/user_category_repository.js';
import { venueWallClockNowSV } from '../../domain/services/venue/venue_opening_hours.service.js';

export type QuickMatchDay = 'TODAY' | 'TOMORROW' | 'CUSTOM';

const DEFAULT_QUICK_MATCH_TIMEZONE = 'America/Caracas';

function targetDateSV(_day: QuickMatchDay, _date?: string): Date {
  if (_day === 'CUSTOM') return new Date(`${_date}T00:00:00.000Z`);
  // Calcula TODAY/TOMORROW según la hora de pared local (Caracas) para no saltar al día siguiente tras las 20:00.
  const WALL_NOW = venueWallClockNowSV(new Date(), DEFAULT_QUICK_MATCH_TIMEZONE);
  const DATE = new Date(
    Date.UTC(WALL_NOW.getUTCFullYear(), WALL_NOW.getUTCMonth(), WALL_NOW.getUTCDate()),
  );
  if (_day === 'TOMORROW') DATE.setUTCDate(DATE.getUTCDate() + 1);
  return DATE;
}

export class StartQuickMatchUseCase {
  constructor(
    private readonly _repository: QuickMatchRepository,
    private readonly _userCategoryRepository: UserCategoryRepository | null = null,
  ) {}

  async executeSV(_userId: string, _input: {
    sportId: string;
    categoryId: string;
    day: QuickMatchDay;
    date?: string | undefined;
    slots: QuickMatchSlot[];
    widenLevel: boolean;
    zoneKm: number;
    includeOpenMatches: boolean;
    partnerEmail?: string | undefined;
    fromInvite?: boolean | undefined;
  }): Promise<QuickMatchSearchDTO> {
    if (this._userCategoryRepository !== null && _input.fromInvite !== true) {
      const HAS_CATEGORY = await this._userCategoryRepository.userHasCategoryForSportSV(
        _userId,
        _input.sportId,
        _input.categoryId,
      );
      if (!HAS_CATEGORY) {
        throw new AppError(
          'CATEGORIA_NO_COMPATIBLE',
          'La categoría debe coincidir con tu perfil para este deporte.',
          403,
        );
      }
    }

    return this._repository.startForUserSV(_userId, {
      sportId: _input.sportId,
      categoryId: _input.categoryId,
      targetDate: targetDateSV(_input.day, _input.date),
      slots: _input.slots,
      widenLevel: _input.widenLevel,
      zoneKm: _input.zoneKm,
      includeOpenMatches: _input.partnerEmail !== undefined ? false : _input.includeOpenMatches,
      ...(_input.partnerEmail !== undefined ? { partnerEmail: _input.partnerEmail } : {}),
    });
  }
}
