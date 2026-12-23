import 'dart:typed_data';

import 'package:cuadrala_mobile/src/core/failures/app_failure_mapper.dart';
import 'package:cuadrala_mobile/src/core/network/api_client.dart';
import 'package:cuadrala_mobile/src/core/network/auth_token_interceptor.dart';
import 'package:cuadrala_mobile/src/features/auth/data/auth_repository.dart';
import 'package:cuadrala_mobile/src/features/auth/data/models/auth_tokens.dart';
import 'package:cuadrala_mobile/src/features/catalog/data/catalog_repository.dart';
import 'package:cuadrala_mobile/src/features/matches/data/matches_api.dart';
import 'package:cuadrala_mobile/src/features/matches/data/matches_repository.dart';
import 'package:cuadrala_mobile/src/features/monetization/data/monetization_api.dart';
import 'package:cuadrala_mobile/src/features/notifications/data/notifications_api.dart';
import 'package:cuadrala_mobile/src/features/tournament_invite_link/data/tournament_invite_link_api.dart';
import 'package:cuadrala_mobile/src/features/tournaments/data/tournaments_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockCatalogRepository extends Mock implements CatalogRepository {}

class _MockMatchesApi extends Mock implements MatchesApi {}

class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (requestStream != null) {
      // Consume el stream real de Dio para finalizar FormData igual que en red.
      await requestStream.drain<void>();
    }
    return _onFetch(options);
  }
}

void main() {
  group('API contract fixes', () {
    test(
      'should send image MIME contentType when uploading receipt bytes',
      () async {
        FormData? capturedFormData;
        final dio = Dio();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              capturedFormData = options.data as FormData;
              handler.resolve(
                Response<Object?>(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, Object?>{'success': true, 'data': <String, Object?>{}},
                ),
              );
            },
          ),
        );
        final api = DioMonetizationApi(
          apiClient: ApiClient(dio: dio, failureMapper: AppFailureMapper()),
        );

        // Firma binaria de PNG.
        await api.uploadTransactionReceiptEnvelope(
          transactionId: 'tx-1',
          fileBytes: const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
          fileName: 'comprobante',
        );

        final uploadedFile = capturedFormData!.files.first.value;
        expect(uploadedFile.contentType?.mimeType, 'image/png');
      },
    );

    test(
      'should accept array data in notification subscriptions and device push tokens',
      () async {
        final dio = Dio();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response<Object?>(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, Object?>{
                    'success': true,
                    'data': [
                      <String, Object?>{'id': 'item-1'},
                    ],
                  },
                ),
              );
            },
          ),
        );
        final api = DioNotificationsApi(
          apiClient: ApiClient(dio: dio, failureMapper: AppFailureMapper()),
        );

        final subs = await api.listMySubscriptionsEnvelope();
        final tokens = await api.listMyDevicePushTokensEnvelope();

        expect((subs['items'] as List).length, 1);
        expect((tokens['items'] as List).length, 1);
      },
    );

    test(
      'should serialize tournament filters and invite link expiresAt in UTC',
      () async {
        Map<String, dynamic>? tournamentQuery;
        Map<String, dynamic>? inviteLinkBody;
        final dio = Dio();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path == '/api/v1/tournaments') {
                tournamentQuery = options.queryParameters;
                handler.resolve(
                  Response<Object?>(
                    requestOptions: options,
                    statusCode: 200,
                    data: <String, Object?>{
                      'success': true,
                      'data': <String, Object?>{'items': <Object?>[]},
                    },
                  ),
                );
                return;
              }
              inviteLinkBody = options.data as Map<String, dynamic>;
              handler.resolve(
                Response<Object?>(
                  requestOptions: options,
                  statusCode: 201,
                  data: <String, Object?>{
                    'success': true,
                    'data': <String, Object?>{},
                  },
                ),
              );
            },
          ),
        );
        final client = ApiClient(
          dio: dio,
          failureMapper: AppFailureMapper(),
        );
        final tournamentsApi = DioTournamentsApi(apiClient: client);
        final inviteLinkApi = DioTournamentInviteLinkApi(apiClient: client);

        await tournamentsApi.listTournamentsEnvelope(
          page: 1,
          limit: 20,
          filters: TournamentListFilters(
            startsAtFrom: DateTime(2026, 12, 23, 10, 0),
            startsAtTo: DateTime(2026, 12, 24, 23, 59),
          ),
        );
        await inviteLinkApi.createEnvelope(
          tournamentId: 'tour-1',
          expiresAt: DateTime(2026, 12, 25, 12, 0),
        );

        expect((tournamentQuery!['startsAtFrom'] as String).endsWith('Z'), isTrue);
        expect((tournamentQuery!['startsAtTo'] as String).endsWith('Z'), isTrue);
        expect((inviteLinkBody!['expiresAt'] as String).endsWith('Z'), isTrue);
      },
    );

    test(
      'should parse real resultDraft from unwrapped match response and serialize scheduledAt in UTC',
      () async {
        final matchesApi = _MockMatchesApi();
        when(() => matchesApi.getMatchEnvelope(matchId: 'match-1')).thenAnswer(
          (_) async => <String, Object?>{
            'id': 'match-1',
            'status': 'FINISHED',
            'resultDraft': <String, Object?>{
              'id': 'draft-99',
              'version': 1,
              'status': 'DRAFT',
              'proposedByUserId': 'user-1',
              'proposedByName': 'Carlos',
              'payload': <String, Object?>{
                'sets': [
                  <String, Object?>{'teamA': 6, 'teamB': 4},
                  <String, Object?>{'teamA': 7, 'teamB': 5},
                ],
              },
            },
          },
        );
        Map<String, Object?>? capturedCreateBody;
        when(() => matchesApi.createMatchEnvelope(body: any(named: 'body')))
            .thenAnswer((invocation) async {
          capturedCreateBody =
              invocation.namedArguments[#body] as Map<String, Object?>;
          return <String, Object?>{
            'data': <String, Object?>{
              'id': 'match-2',
              'sportId': 'sport-1',
              'categoryId': 'cat-1',
              'type': 'REGULAR',
              'status': 'SCHEDULED',
              'scheduledAt': '2026-12-23T15:00:00.000Z',
              'pricePerPlayerCents': 0,
              'maxParticipants': 4,
              'participants': <Object?>[],
              'createdAt': '2026-12-23T12:00:00.000Z',
              'updatedAt': '2026-12-23T12:00:00.000Z',
            },
          };
        });

        final repo = MatchesRepository(
          matchesApi: matchesApi,
          catalogRepository: _MockCatalogRepository(),
        );
        final draft = await repo.getMatchResultDraft('match-1');
        expect(draft, isNotNull);
        expect(draft!['id'], 'draft-99');
        expect(draft['proposedByName'], 'Carlos');
        expect(draft['teamASetWins'], 2);
        expect(draft['teamBSetWins'], 0);
        expect(draft['teamAPoints'], 13);
        expect(draft['teamBPoints'], 9);

        await repo.createMatch(
          sportId: 'sport-1',
          categoryId: 'cat-1',
          scheduledAt: DateTime(2026, 12, 23, 15, 0),
        );
        expect((capturedCreateBody!['scheduledAt'] as String).endsWith('Z'), isTrue);
      },
    );

    test(
      'should clone FormData when AuthTokenInterceptor retries after 401 refresh',
      () async {
        final authRepo = _MockAuthRepository();
        when(() => authRepo.tokensInMemory).thenReturn(
          const AuthTokens(accessToken: 'new-token', refreshToken: 'ref'),
        );
        var attempts = 0;
        final dio = Dio(BaseOptions(baseUrl: 'http://localhost:4000'));
        dio.httpClientAdapter = _FakeHttpAdapter((options) async {
          attempts += 1;
          if (attempts == 1) {
            return ResponseBody.fromString(
              '{"success":false,"error":{"code":"UNAUTHORIZED","message":"Expired"}}',
              401,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          return ResponseBody.fromString(
            '{"success":true,"data":{}}',
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              options.extra['dio'] = dio;
              handler.next(options);
            },
          ),
        );
        dio.interceptors.add(
          AuthTokenInterceptor(
            authRepository: authRepo,
            refreshSession: () async {},
          ),
        );

        final formData = FormData.fromMap({
          'file': MultipartFile.fromBytes(
            const [0x89, 0x50, 0x4E, 0x47],
            filename: 'receipt.png',
            contentType: DioMediaType('image', 'png'),
          ),
        });

        final response = await dio.post<Object?>(
          '/api/v1/transactions/tx-1/receipt',
          data: formData,
        );

        expect(attempts, 2);
        expect(response.statusCode, 200);
      },
    );
  });
}
