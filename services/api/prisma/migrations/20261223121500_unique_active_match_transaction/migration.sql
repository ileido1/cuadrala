-- Evita obligaciones PENDING o CONFIRMED duplicadas para el mismo jugador y partido bajo concurrencia.
CREATE UNIQUE INDEX IF NOT EXISTS "Transaction_match_user_active_uniq"
  ON "Transaction" ("matchId", "userId")
  WHERE "matchId" IS NOT NULL AND "status" IN ('PENDING', 'CONFIRMED');
