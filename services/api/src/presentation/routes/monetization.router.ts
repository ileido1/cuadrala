import { Router } from 'express';
import multer from 'multer';

import {
  getMatchTransactionsSummaryCON,
  getReservationPaymentSummaryCON,
  getUserTransactionsCON,
  patchConfirmTransactionManualCON,
  patchRecordPlayerPaymentSelectionCON,
  patchRejectTransactionManualCON,
  patchUserSubscriptionCON,
  postCreateMatchObligationsCON,
  postCreateReservationObligationsCON,
} from '../controllers/monetization.controller.js';
import {
  getTransactionReceiptCON,
  postUploadTransactionReceiptCON,
} from '../controllers/transaction_receipts.controller.js';
import { AppError } from '../../domain/errors/app_error.js';
import { asyncHandler } from '../middleware/async_handler.js';
import { requireAuth, requireSecret } from '../middleware/auth.middleware.js';
import { ENV_CONST } from '../../config/env.js';

const RECEIPT_UPLOAD = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024 },
  fileFilter: (_req, _file, _cb) => {
    const ALLOWED = new Set(['image/jpeg', 'image/png', 'image/webp']);
    if (!ALLOWED.has(_file.mimetype)) {
      _cb(new AppError('VALIDACION_FALLIDA', 'Tipo de archivo no permitido. Solo jpeg/png/webp.', 400));
      return;
    }
    _cb(null, true);
  },
});

export const MONETIZATION_ROUTER = Router();

MONETIZATION_ROUTER.post(
  '/matches/:matchId/transactions/create-obligations',
  requireAuth,
  asyncHandler(postCreateMatchObligationsCON),
);
MONETIZATION_ROUTER.get(
  '/matches/:matchId/transactions/summary',
  requireAuth,
  asyncHandler(getMatchTransactionsSummaryCON),
);
MONETIZATION_ROUTER.patch(
  '/transactions/:transactionId/player-payment-selection',
  requireAuth,
  asyncHandler(patchRecordPlayerPaymentSelectionCON),
);
MONETIZATION_ROUTER.patch(
  '/transactions/:transactionId/confirm-manual',
  requireAuth,
  asyncHandler(patchConfirmTransactionManualCON),
);
MONETIZATION_ROUTER.post(
  '/transactions/:transactionId/receipt',
  requireAuth,
  RECEIPT_UPLOAD.single('file'),
  asyncHandler(postUploadTransactionReceiptCON),
);
MONETIZATION_ROUTER.get(
  '/transactions/:transactionId/receipt/:receiptId',
  requireAuth,
  asyncHandler(getTransactionReceiptCON),
);
MONETIZATION_ROUTER.get(
  '/users/:userId/transactions',
  requireAuth,
  asyncHandler(getUserTransactionsCON),
);
//? Cambia el plan de CUALQUIER usuario por su id. No hay pantalla de
//? autoservicio que lo llame, asi que queda como superficie de ops.
MONETIZATION_ROUTER.patch(
  '/users/:userId/subscription',
  requireSecret('x-admin-secret', ENV_CONST.ADMIN_DISPATCH_SECRET),
  asyncHandler(patchUserSubscriptionCON),
);

// Reservation payment obligations
MONETIZATION_ROUTER.post(
  '/reservations/:reservationId/transactions/create-obligations',
  requireAuth,
  asyncHandler(postCreateReservationObligationsCON),
);
MONETIZATION_ROUTER.get(
  '/reservations/:reservationId/transactions/summary',
  asyncHandler(getReservationPaymentSummaryCON),
);
MONETIZATION_ROUTER.patch(
  '/transactions/:transactionId/reject-manual',
  requireAuth,
  asyncHandler(patchRejectTransactionManualCON),
);
