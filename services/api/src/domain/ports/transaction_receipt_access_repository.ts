export interface TransactionReceiptAccessRepository {
  transactionExistsSV(_transactionId: string): Promise<boolean>;
  userCanAccessTransactionSV(_transactionId: string, _userId: string): Promise<boolean>;
  /** Estado actual de la transacción (`PENDING`, `CONFIRMED`, `CANCELLED`). */
  getTransactionStatusSV?(_transactionId: string): Promise<string | null>;
  /** Tipo del medio elegido por el jugador (`paymentData.playerSelection.type` o método sede). */
  getPlayerPaymentMethodTypeSV(_transactionId: string): Promise<string | null>;
}

