import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';

abstract interface class MonetizationApi {
  Future<Map<String, Object?>> createMatchObligationsEnvelope({
    required String matchId,
    required Map<String, Object?> body,
  });

  Future<Map<String, Object?>> getMatchTransactionsSummaryEnvelope({
    required String matchId,
  });

  Future<Map<String, Object?>> recordPlayerPaymentSelectionEnvelope({
    required String transactionId,
    required Map<String, Object?> body,
  });

  Future<Map<String, Object?>> uploadTransactionReceiptEnvelope({
    required String transactionId,
    required List<int> fileBytes,
    required String fileName,
  });

  Future<Map<String, Object?>> listUserTransactionsEnvelope({
    required String userId,
    int? limit,
  });

  Future<Map<String, Object?>> getVenuePaymentInfoEnvelope({
    required String venueId,
  });

  Future<Map<String, Object?>> getMatchPaymentInfoEnvelope({
    required String matchId,
  });

  Future<Map<String, Object?>> listVenuePaymentMethodsEnvelope({
    required String venueId,
  });
}

final class DioMonetizationApi implements MonetizationApi {
  DioMonetizationApi({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<Map<String, Object?>> createMatchObligationsEnvelope({
    required String matchId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.postJson(
      '/api/v1/matches/$matchId/transactions/create-obligations',
      body: body,
    );
  }

  @override
  Future<Map<String, Object?>> getMatchTransactionsSummaryEnvelope({
    required String matchId,
  }) {
    return _apiClient.getJson('/api/v1/matches/$matchId/transactions/summary');
  }

  @override
  Future<Map<String, Object?>> recordPlayerPaymentSelectionEnvelope({
    required String transactionId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.patchJson(
      '/api/v1/transactions/$transactionId/player-payment-selection',
      body: body,
    );
  }

  @override
  Future<Map<String, Object?>> uploadTransactionReceiptEnvelope({
    required String transactionId,
    required List<int> fileBytes,
    required String fileName,
  }) async {
    final safeName = fileName.trim().isEmpty ? 'receipt.jpg' : fileName.trim();
    final contentType = _resolveReceiptMediaType(fileBytes, safeName);
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        fileBytes,
        filename: safeName,
        contentType: contentType,
      ),
    });

    return _apiClient.postMultipart(
      '/api/v1/transactions/$transactionId/receipt',
      formData: formData,
    );
  }

  /// Determina el MIME permitido por el backend (jpeg, png o webp) usando firma binaria y extensión.
  static DioMediaType _resolveReceiptMediaType(
    List<int> bytes,
    String fileName,
  ) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return DioMediaType('image', 'png');
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return DioMediaType('image', 'webp');
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return DioMediaType('image', 'jpeg');
    }

    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return DioMediaType('image', 'png');
    if (lower.endsWith('.webp')) return DioMediaType('image', 'webp');
    return DioMediaType('image', 'jpeg');
  }

  @override
  Future<Map<String, Object?>> listUserTransactionsEnvelope({
    required String userId,
    int? limit,
  }) {
    return _apiClient.getJson(
      '/api/v1/users/$userId/transactions',
      queryParameters: {
        'limit': ?limit,
      },
    );
  }

  @override
  Future<Map<String, Object?>> getVenuePaymentInfoEnvelope({
    required String venueId,
  }) {
    return _apiClient.getJson('/api/v1/venues/$venueId/payment-info');
  }

  @override
  Future<Map<String, Object?>> getMatchPaymentInfoEnvelope({
    required String matchId,
  }) {
    return _apiClient.getJson('/api/v1/matches/$matchId/payment-info');
  }

  @override
  Future<Map<String, Object?>> listVenuePaymentMethodsEnvelope({
    required String venueId,
  }) {
    return _apiClient.getJson('/api/v1/venues/$venueId/payment-methods');
  }
}

