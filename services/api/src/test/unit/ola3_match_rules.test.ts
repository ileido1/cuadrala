import { describe, expect, it, vi } from 'vitest';

import { AppError } from '../../domain/errors/app_error.js';
import { JoinMatchUseCase } from '../../application/use_cases/join_match.use_case.js';
import { LeaveMatchUseCase } from '../../application/use_cases/leave_match.use_case.js';
import { errorMiddleware } from '../../presentation/middleware/error.middleware.js';

describe('Ola 3 — match rules & MulterError handling', () => {
  it('should reject LeaveMatchUseCase when organizer tries to leave their own match', async () => {
    const UC = new LeaveMatchUseCase(
      {
        findByIdSV: vi.fn().mockResolvedValue({
          id: 'match-1',
          categoryId: 'cat-1',
          sportId: 'sport-1',
          status: 'SCHEDULED',
          maxParticipants: 4,
          affectsElo: true,
          tournamentId: null,
          organizerUserId: 'org-1',
        }),
      },
      {
        countParticipantsSV: vi.fn(),
        removeParticipantSV: vi.fn(),
      } as never,
      { getByMatchIdSV: vi.fn() } as never,
      { createMatchSlotOpenedSV: vi.fn() } as never,
    );

    await expect(UC.executeSV('match-1', 'org-1')).rejects.toMatchObject({
      code: 'ORGANIZADOR_NO_PUEDE_SALIR',
      statusCode: 403,
    } satisfies Partial<AppError>);
  });

  it('should reject JoinMatchUseCase when match scheduledAt is in the past', async () => {
    const UC = new JoinMatchUseCase(
      {
        findByIdSV: vi.fn().mockResolvedValue({
          id: 'match-1',
          categoryId: 'cat-1',
          sportId: 'sport-1',
          status: 'SCHEDULED',
          maxParticipants: 4,
          affectsElo: true,
          tournamentId: null,
          scheduledAt: new Date('2020-01-01T10:00:00.000Z'),
        }),
      },
      { addParticipantAtomicallySV: vi.fn() } as never,
      {
        userHasCategoryForSportSV: vi.fn().mockResolvedValue(true),
        userHasAnyCategoryForSportSV: vi.fn().mockResolvedValue(true),
      } as never,
    );

    await expect(UC.executeSV('match-1', 'user-2')).rejects.toMatchObject({
      code: 'PARTIDO_EXPIRADO',
      statusCode: 409,
    } satisfies Partial<AppError>);
  });

  it('should map MulterError LIMIT_FILE_SIZE to HTTP 400 instead of 500', () => {
    const STATUS = vi.fn().mockReturnThis();
    const JSON_FN = vi.fn();
    const RES = { headersSent: false, status: STATUS, json: JSON_FN } as never;
    const REQ = { method: 'POST', originalUrl: '/api/v1/transactions/tx-1/receipt', path: '/api/v1/transactions/tx-1/receipt' } as never;
    const MULTER_ERR = Object.assign(new Error('File too large'), {
      name: 'MulterError',
      code: 'LIMIT_FILE_SIZE',
    });

    errorMiddleware(MULTER_ERR, REQ, RES, vi.fn());

    expect(STATUS).toHaveBeenCalledWith(400);
    expect(JSON_FN).toHaveBeenCalledWith(
      expect.objectContaining({
        success: false,
        code: 'VALIDACION_FALLIDA',
      }),
    );
  });
});
