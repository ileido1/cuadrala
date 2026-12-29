// Debe ser el PRIMER import de main.ts: Sentry necesita inicializarse antes
// de que se cargue cualquier otro módulo (Express, Prisma, etc.) para poder
// instrumentarlos correctamente.
import 'dotenv/config';

import * as Sentry from '@sentry/node';
import { ZodError } from 'zod';

import { AppError } from './domain/errors/app_error.js';

const IS_PRODUCTION = process.env.NODE_ENV === 'production';

Sentry.init({
  dsn: process.env.SENTRY_DSN,
  environment: process.env.NODE_ENV ?? 'development',
  // 100% en dev, 20% en producción para controlar volumen de eventos.
  tracesSampleRate: IS_PRODUCTION ? 0.2 : 1.0,
  // Evita contaminar Sentry con errores 4xx esperados (validación Zod o errores de negocio cliente).
  beforeSend(_event, _hint) {
    const ERR = _hint?.originalException;
    if (ERR instanceof ZodError) return null;
    if (ERR instanceof AppError && ERR.statusCode < 500) return null;
    return _event;
  },
});
