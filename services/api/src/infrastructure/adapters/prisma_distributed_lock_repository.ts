import type { DistributedLockRepository } from '../../domain/ports/distributed_lock_repository.js';
import { PRISMA } from '../prisma_client.js';

type TryLockRowDTO = { locked: boolean };

export class PrismaDistributedLockRepository implements DistributedLockRepository {
  async tryAcquireSV(_lockName: string): Promise<boolean> {
    const RES = await PRISMA.$queryRaw<TryLockRowDTO[]>`
      SELECT pg_try_advisory_lock(hashtext(${_lockName})) AS locked
    `;
    return RES[0]?.locked ?? false;
  }

  async releaseSV(_lockName: string): Promise<void> {
    await PRISMA.$executeRaw`
      SELECT pg_advisory_unlock(hashtext(${_lockName}))
    `;
  }

  async withLockSV(
    _lockName: string,
    _fn: () => Promise<void>,
    _timeoutMs = 60_000,
  ): Promise<boolean> {
    return PRISMA.$transaction(
      async (_tx) => {
        const RES = await _tx.$queryRaw<TryLockRowDTO[]>`
          SELECT pg_try_advisory_xact_lock(hashtext(${_lockName})) AS locked
        `;
        if (!(RES[0]?.locked ?? false)) return false;
        await _fn();
        return true;
      },
      { maxWait: 5_000, timeout: _timeoutMs },
    );
  }
}

