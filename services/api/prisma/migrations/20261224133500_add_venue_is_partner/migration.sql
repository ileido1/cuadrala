-- Agrega bandera isPartner a Venue para distinguir clubes afiliados (con pagos/reservas in-app)
-- de clubes de directorio informativo (Fase 1).
ALTER TABLE "Venue" ADD COLUMN IF NOT EXISTS "isPartner" BOOLEAN NOT NULL DEFAULT false;
