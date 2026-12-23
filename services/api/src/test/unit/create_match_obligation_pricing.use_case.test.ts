import { describe, expect, it, vi } from 'vitest';

import { CreateMatchObligationUseCase } from '../../application/use_cases/create_match_obligation.use_case.js';

describe('CreateMatchObligationUseCase — server-side price enforcement', () => {
  it('should ignore tampered client amountBasePerPerson in self-service mode and derive from match price', async () => {
    const CREATE_SV = vi.fn().mockImplementation(async (_data) => ({
      id: 'tx-1',
      userId: _data.userId,
      amountBase: _data.amountBase,
      feeAmount: _data.feeAmount,
      amountTotal: _data.amountTotal,
      status: 'PENDING',
    }));

    const UC = new CreateMatchObligationUseCase(
      {
        findByIdSV: vi.fn(),
        findWithParticipantsSV: vi.fn().mockResolvedValue({
          id: 'match-1',
          venueId: 'venue-1',
          organizerUserId: 'org-1',
          pricePerPlayerCents: 2000,
          maxParticipants: 4,
          participants: [{ userId: 'org-1' }, { userId: 'player-2' }],
        }),
      },
      {
        findPendingOrConfirmedForMatchUserSV: vi.fn().mockResolvedValue(null),
        createSV: CREATE_SV,
      } as never,
      {
        findActiveForVenueAndScopeSV: vi.fn().mockResolvedValue(null),
        findActiveForScopeSV: vi.fn().mockResolvedValue(null),
      } as never,
      { executeSV: vi.fn() } as never,
    );

    const RESULT = await UC.executeSV({
      matchId: 'match-1',
      actorUserId: 'player-2',
      amountBasePerPerson: 0.01,
      participantUserIds: ['player-2'],
    });

    expect(CREATE_SV).toHaveBeenCalledWith(
      expect.objectContaining({
        amountBase: '5',
      }),
    );
    expect(RESULT.created).toHaveLength(1);
    expect(RESULT.created[0]?.amountBase).toBe('5');
  });

  it('should treat concurrent P2002 unique violation as ALREADY_HAS_ACTIVE_OBLIGATION', async () => {
    const P2002_ERROR = Object.assign(new Error('Unique constraint failed'), { code: 'P2002' });
    const UC = new CreateMatchObligationUseCase(
      {
        findByIdSV: vi.fn(),
        findWithParticipantsSV: vi.fn().mockResolvedValue({
          id: 'match-1',
          venueId: 'venue-1',
          organizerUserId: 'org-1',
          pricePerPlayerCents: 2000,
          maxParticipants: 4,
          participants: [{ userId: 'org-1' }, { userId: 'player-2' }],
        }),
      },
      {
        findPendingOrConfirmedForMatchUserSV: vi.fn().mockResolvedValue(null),
        createSV: vi.fn().mockRejectedValue(P2002_ERROR),
      } as never,
      {
        findActiveForVenueAndScopeSV: vi.fn().mockResolvedValue(null),
        findActiveForScopeSV: vi.fn().mockResolvedValue(null),
      } as never,
      { executeSV: vi.fn() } as never,
    );

    const RESULT = await UC.executeSV({
      matchId: 'match-1',
      actorUserId: 'player-2',
      amountBasePerPerson: 5,
      participantUserIds: ['player-2'],
    });

    expect(RESULT.created).toHaveLength(0);
    expect(RESULT.skipped).toEqual([
      { userId: 'player-2', reason: 'ALREADY_HAS_ACTIVE_OBLIGATION' },
    ]);
  });
});
