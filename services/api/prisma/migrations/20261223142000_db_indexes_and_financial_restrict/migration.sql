-- Restaura índices críticos dropeados, agrega índices compuestos faltantes,
-- elimina índices redundantes y protege tablas financieras/contables con ON DELETE RESTRICT.

-- 1. Eliminar índices redundantes o subsumidos por compuestos
DROP INDEX IF EXISTS "VenuePaymentMethod_venueId_idx";
DROP INDEX IF EXISTS "PlayerProfile_userId_idx";
DROP INDEX IF EXISTS "UserAvailability_userId_idx";
DROP INDEX IF EXISTS "QuickMatchSearch_sportId_status_targetDate_idx";
DROP INDEX IF EXISTS "UserLocation_userId_idx";
DROP INDEX IF EXISTS "Tournament_visibility_idx";
DROP INDEX IF EXISTS "TournamentSlotResponse_tournamentId_roundNumber_matchNumber_idx";
DROP INDEX IF EXISTS "Match_status_idx";
DROP INDEX IF EXISTS "Match_sportId_idx";
DROP INDEX IF EXISTS "Match_scheduledAt_idx";
DROP INDEX IF EXISTS "Reservation_venueId_idx";
DROP INDEX IF EXISTS "Reservation_status_idx";
DROP INDEX IF EXISTS "Reservation_matchId_idx";
DROP INDEX IF EXISTS "MatchResultDraft_matchId_version_idx";
DROP INDEX IF EXISTS "Transaction_matchId_idx";
DROP INDEX IF EXISTS "Transaction_reservationId_idx";
DROP INDEX IF EXISTS "NotificationSubscription_enabled_idx";
DROP INDEX IF EXISTS "NotificationDelivery_eventId_idx";
DROP INDEX IF EXISTS "NotificationDelivery_userId_idx";
DROP INDEX IF EXISTS "NotificationDelivery_status_idx";

-- 2. Crear índices compuestos y de FK faltantes en rutas calientes
CREATE INDEX IF NOT EXISTS "Court_venueId_status_idx" ON "Court"("venueId", "status");
CREATE INDEX IF NOT EXISTS "UserAvailability_dayOfWeek_slot_idx" ON "UserAvailability"("dayOfWeek", "slot");
CREATE INDEX IF NOT EXISTS "QuickMatchSearch_sportId_categoryId_status_targetDate_queuedAt_idx" ON "QuickMatchSearch"("sportId", "categoryId", "status", "targetDate", "queuedAt");
CREATE INDEX IF NOT EXISTS "Tournament_categoryId_idx" ON "Tournament"("categoryId");
CREATE INDEX IF NOT EXISTS "Tournament_visibility_status_startsAt_idx" ON "Tournament"("visibility", "status", "startsAt");
CREATE INDEX IF NOT EXISTS "TournamentRegistration_userId_status_idx" ON "TournamentRegistration"("userId", "status");
CREATE INDEX IF NOT EXISTS "Match_status_scheduledAt_idx" ON "Match"("status", "scheduledAt");
CREATE INDEX IF NOT EXISTS "Match_sportId_categoryId_status_scheduledAt_idx" ON "Match"("sportId", "categoryId", "status", "scheduledAt");
CREATE INDEX IF NOT EXISTS "Match_courtId_status_scheduledAt_idx" ON "Match"("courtId", "status", "scheduledAt");
CREATE INDEX IF NOT EXISTS "Match_tournamentId_idx" ON "Match"("tournamentId");
CREATE INDEX IF NOT EXISTS "Reservation_venueId_status_scheduledAt_idx" ON "Reservation"("venueId", "status", "scheduledAt");
CREATE INDEX IF NOT EXISTS "Reservation_matchStatus_scheduledAt_idx" ON "Reservation"("matchStatus", "scheduledAt");
CREATE INDEX IF NOT EXISTS "MatchParticipant_tournamentRegistrationId_idx" ON "MatchParticipant"("tournamentRegistrationId");
CREATE INDEX IF NOT EXISTS "RankingEntry_userId_idx" ON "RankingEntry"("userId");
CREATE INDEX IF NOT EXISTS "Transaction_status_confirmedAt_idx" ON "Transaction"("status", "confirmedAt");
CREATE INDEX IF NOT EXISTS "NotificationSubscription_enabled_categoryId_idx" ON "NotificationSubscription"("enabled", "categoryId");

-- 3. Proteger tablas financieras y contables con ON DELETE RESTRICT
ALTER TABLE "Transaction" DROP CONSTRAINT IF EXISTS "Transaction_matchId_fkey";
ALTER TABLE "Transaction" ADD CONSTRAINT "Transaction_matchId_fkey" FOREIGN KEY ("matchId") REFERENCES "Match"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "Transaction" DROP CONSTRAINT IF EXISTS "Transaction_reservationId_fkey";
ALTER TABLE "Transaction" ADD CONSTRAINT "Transaction_reservationId_fkey" FOREIGN KEY ("reservationId") REFERENCES "Reservation"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "Transaction" DROP CONSTRAINT IF EXISTS "Transaction_userId_fkey";
ALTER TABLE "Transaction" ADD CONSTRAINT "Transaction_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "CurrencyConversionRecord" DROP CONSTRAINT IF EXISTS "CurrencyConversionRecord_transactionId_fkey";
ALTER TABLE "CurrencyConversionRecord" ADD CONSTRAINT "CurrencyConversionRecord_transactionId_fkey" FOREIGN KEY ("transactionId") REFERENCES "Transaction"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "ReservationPaymentLedger" DROP CONSTRAINT IF EXISTS "ReservationPaymentLedger_reservationId_fkey";
ALTER TABLE "ReservationPaymentLedger" ADD CONSTRAINT "ReservationPaymentLedger_reservationId_fkey" FOREIGN KEY ("reservationId") REFERENCES "Reservation"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "TransactionReceipt" DROP CONSTRAINT IF EXISTS "TransactionReceipt_transactionId_fkey";
ALTER TABLE "TransactionReceipt" ADD CONSTRAINT "TransactionReceipt_transactionId_fkey" FOREIGN KEY ("transactionId") REFERENCES "Transaction"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
