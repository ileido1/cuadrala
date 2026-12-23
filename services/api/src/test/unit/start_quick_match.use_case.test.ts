import { describe, expect, it, vi } from 'vitest';

import { AppError } from '../../domain/errors/app_error.js';
import { StartQuickMatchUseCase } from '../../application/use_cases/start_quick_match.use_case.js';

describe('StartQuickMatchUseCase — category validation', () => {
  it('should reject with 403 CATEGORIA_NO_COMPATIBLE when user does not hold the category', async () => {
    const START_FOR_USER_SV = vi.fn();
    const UC = new StartQuickMatchUseCase(
      { startForUserSV: START_FOR_USER_SV } as never,
      { userHasCategoryForSportSV: vi.fn().mockResolvedValue(false) } as never,
    );

    await expect(
      UC.executeSV('user-1', {
        sportId: 'sport-1',
        categoryId: 'cat-wrong',
        day: 'TODAY',
        slots: ['EVENING'],
        widenLevel: false,
        zoneKm: 10,
        includeOpenMatches: true,
      }),
    ).rejects.toMatchObject({
      code: 'CATEGORIA_NO_COMPATIBLE',
      statusCode: 403,
    } satisfies Partial<AppError>);

    expect(START_FOR_USER_SV).not.toHaveBeenCalled();
  });
});
