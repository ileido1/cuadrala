-- Garantiza como máximo un MatchResult por partido para evitar doble aplicación de Elo bajo concurrencia.
CREATE UNIQUE INDEX IF NOT EXISTS "MatchResult_matchId_key"
  ON "MatchResult" ("matchId");
