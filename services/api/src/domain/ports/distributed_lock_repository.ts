export interface DistributedLockRepository {
  /**
   * Intenta tomar un lock global por nombre.
   * Devuelve true si lo tomó, false si otro proceso lo tiene.
   */
  tryAcquireSV(_lockName: string): Promise<boolean>;

  /**
   * Libera el lock global por nombre (best-effort).
   * Si el proceso se cae, Postgres libera el lock al cerrar la conexión.
   */
  releaseSV(_lockName: string): Promise<void>;

  /**
   * Ejecuta `_fn` bajo un lock transaccional que se libera automáticamente
   * en la misma conexión al terminar (evita fugas con pools de conexiones).
   * Devuelve `true` si tomó el lock y ejecutó `_fn`, o `false` si estaba ocupado.
   */
  withLockSV?(
    _lockName: string,
    _fn: () => Promise<void>,
    _timeoutMs?: number,
  ): Promise<boolean>;
}

