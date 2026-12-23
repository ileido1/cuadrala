import '../../../core/failures/app_failure.dart';
import '../../catalog/data/catalog_repository.dart';
import 'matches_api.dart';
import 'models/match_detail_dto.dart';
import 'models/open_match_dto.dart';

class MatchesRepository {
  MatchesRepository({
    required MatchesApi matchesApi,
    required CatalogRepository catalogRepository,
  })  : _matchesApi = matchesApi,
        _catalogRepository = catalogRepository;

  final MatchesApi _matchesApi;
  final CatalogRepository _catalogRepository;

  Future<OpenMatchesPage> listOpenMatches({
    required String sportId,
    int page = 1,
    int limit = 20,
    String? categoryId,
    String? gender,
    String? venueId,
  }) async {
    final data = await _matchesApi.listOpenMatchesEnvelope(
      sportId: sportId,
      page: page,
      limit: limit,
      categoryId: categoryId,
      gender: gender,
      venueId: venueId,
    );

    final itemsRaw = data['items'];
    if (itemsRaw is! List) {
      throw const AppFailure(
        code: 'INVALID_RESPONSE',
        message: 'Respuesta inválida del servidor.',
      );
    }

    final pageInfoRaw = data['pageInfo'];
    if (pageInfoRaw is! Map<String, Object?>) {
      throw const AppFailure(
        code: 'INVALID_RESPONSE',
        message: 'Respuesta inválida del servidor.',
      );
    }

    final items = itemsRaw
        .whereType<Map<String, Object?>>()
        .map(OpenMatchDto.fromJson)
        .toList();

    return OpenMatchesPage(
      items: items,
      page: (pageInfoRaw['page'] as num).toInt(),
      limit: (pageInfoRaw['limit'] as num).toInt(),
      total: (pageInfoRaw['total'] as num).toInt(),
    );
  }

  /// Returns the authenticated user's own matches (as organizer or participant).
  /// Named with the SV suffix to align with the backend route convention.
  Future<OpenMatchesPage> listMyMatchesSV({
    int page = 1,
    int limit = 20,
  }) async {
    final data = await _matchesApi.listMyMatchesEnvelope(
      page: page,
      limit: limit,
    );

    final itemsRaw = data['items'];
    if (itemsRaw is! List) {
      throw const AppFailure(
        code: 'INVALID_RESPONSE',
        message: 'Respuesta inválida del servidor.',
      );
    }

    final pageInfoRaw = data['pageInfo'];
    if (pageInfoRaw is! Map<String, Object?>) {
      throw const AppFailure(
        code: 'INVALID_RESPONSE',
        message: 'Respuesta inválida del servidor.',
      );
    }

    final items = itemsRaw
        .whereType<Map<String, Object?>>()
        .map(OpenMatchDto.fromJson)
        .toList();

    return OpenMatchesPage(
      items: items,
      page: (pageInfoRaw['page'] as num).toInt(),
      limit: (pageInfoRaw['limit'] as num).toInt(),
      total: (pageInfoRaw['total'] as num).toInt(),
    );
  }

  Future<MatchDetailDto> getMatchById(String matchId) async {
    final data = await _matchesApi.getMatchEnvelope(matchId: matchId);
    final matchRaw = data['match'] ?? data['matchDetail'] ?? data['item'];
    if (matchRaw is Map<String, Object?>) {
      return MatchDetailDto.fromJson(matchRaw);
    }

    // Backend actual: `data` es el DTO del partido (sin wrapper).
    if (data['id'] is String) {
      return MatchDetailDto.fromJson(data);
    }

    throw const AppFailure(
      code: 'INVALID_RESPONSE',
      message: 'Respuesta inválida del servidor.',
    );
  }

  Future<MatchDetailDto> createMatch({
    required String sportId,
    required String categoryId,
    String? type,
    DateTime? scheduledAt,
    String? courtId,
    String? venueId,
    String? tournamentId,
    int? pricePerPlayerCents,
    int? maxParticipants,
    int? durationMinutes,
    String? notes,
    bool? affectsElo,
    String? gender,
  }) async {
    final json = await _matchesApi.createMatchEnvelope(
      body: {
        'sportId': sportId,
        'categoryId': categoryId,
        'type': ?type,
        if (scheduledAt != null) 'scheduledAt': scheduledAt.toUtc().toIso8601String(),
        'courtId': ?courtId,
        'venueId': ?venueId,
        'tournamentId': ?tournamentId,
        'pricePerPlayerCents': ?pricePerPlayerCents,
        'maxParticipants': ?maxParticipants,
        'durationMinutes': ?durationMinutes,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        'affectsElo': ?affectsElo,
        'gender': ?gender,
      },
    );
    final data = json['data'];
    if (data is Map<String, Object?>) {
      return MatchDetailDto.fromJson(data);
    }
    throw const AppFailure(
      code: 'INVALID_RESPONSE',
      message: 'Respuesta inválida del servidor.',
    );
  }

  Future<void> joinMatch(String matchId) async {
    await _matchesApi.joinMatchEnvelope(matchId: matchId);
  }

  Future<void> leaveMatch(String matchId) {
    return _matchesApi.leaveMatch(matchId: matchId);
  }

  Future<void> cancelMatch(String matchId) async {
    await _matchesApi.cancelMatchEnvelope(matchId: matchId);
  }

  Future<void> startMatch(String matchId) {
    return _matchesApi.startMatch(matchId: matchId);
  }

  Future<void> finishMatch(String matchId) {
    return _matchesApi.finishMatch(matchId: matchId);
  }

  Future<void> upsertResultDraft({
    required String matchId,
    required List<Map<String, Object?>> scores,
    List<Map<String, Object?>>? teams,
    List<Map<String, Object?>>? sets,
    Map<String, String>? sideByUserId,
  }) async {
    await _matchesApi.upsertResultDraftEnvelope(
      matchId: matchId,
      body: {
        'scores': scores,
        'teams': ?teams,
        'sets': ?sets,
        'sideByUserId': ?sideByUserId,
      },
    );
  }

  Future<Map<String, Object?>> confirmResultDraft({
    required String matchId,
    required String status, // 'CONFIRMED' | 'REJECTED'
  }) async {
    final json = await _matchesApi.confirmResultDraftEnvelope(
      matchId: matchId,
      body: {'status': status},
    );
    final data = json['data'];
    if (data is Map<String, Object?>) return data;
    throw const AppFailure(
      code: 'INVALID_RESPONSE',
      message: 'Respuesta inválida del servidor.',
    );
  }

  Future<void> reproposeResultDraft({
    required String matchId,
    required List<Map<String, Object?>> scores,
    List<Map<String, Object?>>? teams,
    List<Map<String, Object?>>? sets,
    Map<String, String>? sideByUserId,
  }) async {
    await _matchesApi.reproposeResultDraftEnvelope(
      matchId: matchId,
      body: {
        'scores': scores,
        'teams': ?teams,
        'sets': ?sets,
        'sideByUserId': ?sideByUserId,
      },
    );
  }

  //? Alias de getMatchById que devuelve null en vez de lanzar
  Future<MatchDetailDto?> getMatchDetail(String matchId) async {
    try {
      return await getMatchById(matchId);
    } catch (_) {
      return null;
    }
  }

  // Obtiene el borrador de resultado pendiente desde el detalle del partido.
  Future<Map<String, Object?>?> getMatchResultDraft(String matchId) async {
    try {
      final data = await _matchesApi.getMatchEnvelope(matchId: matchId);
      final rawCandidate = data['match'] ?? data['matchDetail'] ?? data['item'];
      final matchRaw = rawCandidate is Map<String, Object?>
          ? rawCandidate
          : (data['id'] is String ? data : null);
      if (matchRaw == null) return null;

      final draftRaw = matchRaw['resultDraft'];
      if (draftRaw is! Map<String, Object?>) return null;
      if (draftRaw['status'] != 'DRAFT') return null;

      final draftId = draftRaw['id'];
      final proposedByUserId = draftRaw['proposedByUserId'];
      if (draftId is! String || proposedByUserId is! String) return null;

      final payload = draftRaw['payload'];
      final summary = _summarizeDraftPayload(
        payload is Map<String, Object?> ? payload : const <String, Object?>{},
      );

      return {
        'id': draftId,
        'matchId': matchId,
        'proposedByUserId': proposedByUserId,
        'proposedByName': draftRaw['proposedByName'] as String?,
        'teamASetWins': summary.teamASetWins,
        'teamBSetWins': summary.teamBSetWins,
        'teamAPoints': summary.teamAPoints,
        'teamBPoints': summary.teamBPoints,
      };
    } catch (_) {
      return null;
    }
  }

  /// Calcula sets ganados y puntos acumulados por equipo a partir del payload real del borrador.
  ({int? teamASetWins, int? teamBSetWins, int? teamAPoints, int? teamBPoints})
      _summarizeDraftPayload(Map<String, Object?> payload) {
    final setsRaw = payload['sets'];
    if (setsRaw is List && setsRaw.isNotEmpty) {
      var teamASets = 0;
      var teamBSets = 0;
      var teamAPoints = 0;
      var teamBPoints = 0;
      var parsedAny = false;
      for (final entry in setsRaw.whereType<Map<String, Object?>>()) {
        final a = (entry['teamA'] as num?)?.toInt();
        final b = (entry['teamB'] as num?)?.toInt();
        if (a == null || b == null) continue;
        parsedAny = true;
        teamAPoints += a;
        teamBPoints += b;
        if (a > b) {
          teamASets += 1;
        } else if (b > a) {
          teamBSets += 1;
        }
      }
      if (parsedAny) {
        return (
          teamASetWins: teamASets,
          teamBSetWins: teamBSets,
          teamAPoints: teamAPoints,
          teamBPoints: teamBPoints,
        );
      }
    }

    final scoresRaw = payload['scores'];
    if (scoresRaw is List && scoresRaw.isNotEmpty) {
      final scoreByUserId = <String, int>{};
      final orderedScores = <int>[];
      for (final entry in scoresRaw.whereType<Map<String, Object?>>()) {
        final points = (entry['points'] as num?)?.toInt();
        if (points == null) continue;
        orderedScores.add(points);
        final userId = entry['userId'];
        if (userId is String) {
          scoreByUserId[userId] = points;
        }
      }

      final teamsRaw = payload['teams'];
      if (teamsRaw is List) {
        int? teamAPoints;
        int? teamBPoints;
        for (final team in teamsRaw.whereType<Map<String, Object?>>()) {
          final label = team['label'];
          final userIds = team['userIds'];
          if (userIds is! List) continue;
          final total = userIds
              .whereType<String>()
              .fold<int>(0, (sum, id) => sum + (scoreByUserId[id] ?? 0));
          if (label == 'A') teamAPoints = total;
          if (label == 'B') teamBPoints = total;
        }
        if (teamAPoints != null || teamBPoints != null) {
          return (
            teamASetWins: null,
            teamBSetWins: null,
            teamAPoints: teamAPoints,
            teamBPoints: teamBPoints,
          );
        }
      }

      if (orderedScores.length >= 2) {
        return (
          teamASetWins: null,
          teamBSetWins: null,
          teamAPoints: orderedScores[0],
          teamBPoints: orderedScores[1],
        );
      }
    }

    return (
      teamASetWins: null,
      teamBSetWins: null,
      teamAPoints: null,
      teamBPoints: null,
    );
  }

  //? Confirmar resultado propuesto
  Future<void> confirmMatchResult({
    required String matchId,
    required String draftId,
  }) async {
    await confirmResultDraft(
      matchId: matchId,
      status: 'CONFIRMED',
    );
  }

  //? Rechazar resultado propuesto
  Future<void> rejectMatchResult({
    required String matchId,
    required String draftId,
  }) async {
    await confirmResultDraft(
      matchId: matchId,
      status: 'REJECTED',
    );
  }

  /// Resuelve un `sportId` estable para discovery: prioriza PADEL si existe.
  Future<String> resolveDefaultSportId() async {
    final sports = await _catalogRepository.listSports();
    if (sports.isEmpty) {
      throw const AppFailure(
        code: 'SPORTS_EMPTY',
        message: 'No hay deportes configurados en el servidor.',
      );
    }

    for (final s in sports) {
      if (s.code.toUpperCase() == 'PADEL') return s.id;
    }
    return sports.first.id;
  }
}
