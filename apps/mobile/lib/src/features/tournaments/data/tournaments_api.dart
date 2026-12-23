import 'package:equatable/equatable.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_json.dart';

/// Filters for the tournament list endpoint.
final class TournamentListFilters extends Equatable {
  const TournamentListFilters({
    this.venueId,
    this.startsAtFrom,
    this.startsAtTo,
    this.status,
    this.sportId,
    this.categoryId,
    this.near,
    this.radiusKm,
  });

  final String? venueId;
  final DateTime? startsAtFrom;
  final DateTime? startsAtTo;
  final String? status;
  final String? sportId;
  final String? categoryId;

  /// `"lat,lng"` del chip "Cerca" (M3d). `null` cuando el filtro está
  /// inactivo — no se manda `near` a la API.
  final String? near;

  /// Radio en km para [near]. Siempre 10 cuando el chip está activo
  /// (`sdd/tournaments-handoff-fidelity/tasks` M3d); `null` junto con [near].
  final int? radiusKm;

  TournamentListFilters copyWith({
    String? venueId,
    bool clearVenueId = false,
    DateTime? startsAtFrom,
    DateTime? startsAtTo,
    bool clearDates = false,
    String? status,
    bool clearStatus = false,
    String? sportId,
    bool clearSportId = false,
    String? categoryId,
    bool clearCategoryId = false,
    String? near,
    int? radiusKm,
    bool clearNear = false,
  }) {
    return TournamentListFilters(
      venueId: clearVenueId ? null : (venueId ?? this.venueId),
      startsAtFrom: clearDates ? null : (startsAtFrom ?? this.startsAtFrom),
      startsAtTo: clearDates ? null : (startsAtTo ?? this.startsAtTo),
      status: clearStatus ? null : (status ?? this.status),
      sportId: clearSportId ? null : (sportId ?? this.sportId),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      near: clearNear ? null : (near ?? this.near),
      radiusKm: clearNear ? null : (radiusKm ?? this.radiusKm),
    );
  }

  @override
  List<Object?> get props => [
    venueId,
    startsAtFrom,
    startsAtTo,
    status,
    sportId,
    categoryId,
    near,
    radiusKm,
  ];
}

abstract interface class TournamentsApi {
  Future<Map<String, Object?>> getTournamentByIdEnvelope({
    required String tournamentId,
  });

  Future<Map<String, Object?>> listTournamentsEnvelope({
    required int page,
    required int limit,
    TournamentListFilters? filters,
  });

  Future<Map<String, Object?>> listTournamentFormatPresetsEnvelope({
    required String sportId,
  });

  Future<Map<String, Object?>> createTournamentEnvelope({
    required Map<String, Object?> body,
  });

  Future<Map<String, Object?>> getTournamentScheduleEnvelope({
    required String tournamentId,
  });

  Future<Map<String, Object?>> generateTournamentScheduleEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  });

  Future<Map<String, Object?>> advanceGroupsPlusKnockoutEnvelope({
    required String tournamentId,
  });

  Future<Map<String, Object?>> getTournamentScoreboardEnvelope({
    required String tournamentId,
  });

  Future<Map<String, Object?>> listRegistrationsEnvelope({
    required String tournamentId,
  });

  Future<Map<String, Object?>> createRegistrationEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  });

  Future<void> withdrawRegistration({
    required String tournamentId,
    required String userId,
  });

  Future<Map<String, Object?>> updateTournamentStatusEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  });

  Future<Map<String, Object?>> updateTournamentVisibilityEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  });

  Future<Map<String, Object?>> updateTournamentSettingsEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  });

  Future<Map<String, Object?>> listTournamentInvitationsEnvelope({
    required String tournamentId,
  });

  Future<Map<String, Object?>> searchTournamentInvitationCandidatesEnvelope({
    required String tournamentId,
    required String query,
  });

  Future<Map<String, Object?>> createTournamentInvitationEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  });

  Future<Map<String, Object?>> respondTournamentInvitationEnvelope({
    required String tournamentId,
    required String invitationId,
    required Map<String, Object?> body,
  });

  Future<void> cancelTournamentInvitation({
    required String tournamentId,
    required String invitationId,
  });

  /// Slice 1 (tournament-guest-registration): organizer adds a player
  /// without a `User` account.
  Future<Map<String, Object?>> inviteGuestTournamentParticipantEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  });

  /// Organizer confirms (or otherwise updates the status of) a registration
  /// — currently used to transition a guest PENDING -> CONFIRMED.
  Future<Map<String, Object?>> updateTournamentRegistrationStatusEnvelope({
    required String tournamentId,
    required String registrationId,
    required Map<String, Object?> body,
  });

  Future<void> deleteTournamentRegistration({
    required String tournamentId,
    required String registrationId,
  });

  /// El organizador confirma a todos los inscritos pendientes.
  Future<void> confirmPendingTournamentRegistrations({
    required String tournamentId,
  });

  /// Los partidos del jugador autenticado en el torneo.
  Future<Map<String, Object?>> getMyTournamentMatchesEnvelope({
    required String tournamentId,
  });

  /// El jugador contesta si le sirve el horario de su partido.
  Future<void> respondToTournamentSlot({
    required String tournamentId,
    required int roundNumber,
    required int matchNumber,
    required String response,
  });

  /// Duplas fijas: el organizador empareja dos inscripciones del torneo.
  Future<void> pairTournamentRegistrations({
    required String tournamentId,
    required String firstRegistrationId,
    required String secondRegistrationId,
  });

  /// Deshace la dupla de esa inscripción y la de su compañero.
  Future<void> unpairTournamentRegistration({
    required String tournamentId,
    required String registrationId,
  });

  /// Obtiene el cuadro (bracket) del torneo si es SINGLE_ELIMINATION y hay ≥2 confirmados.
  Future<Map<String, Object?>> getTournamentBracketEnvelope({
    required String tournamentId,
  });

  /// Los torneos del usuario actual: en los que está inscrito, invitado, o
  /// que organiza ("Mis torneos", M4a).
  Future<Map<String, Object?>> getMyTournamentsEnvelope();

  /// El organizador carga el resultado de un partido materializado (D1):
  /// nunca pasa por el endpoint de settle.
  Future<Map<String, Object?>> registerTournamentMatchResultEnvelope({
    required String tournamentId,
    required String matchId,
    required Map<String, Object?> body,
  });

  Future<void> rescheduleTournamentMatch({
    required String tournamentId,
    required int roundNumber,
    required int matchNumber,
    required Map<String, Object?> body,
  });
}

final class DioTournamentsApi implements TournamentsApi {
  DioTournamentsApi({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<Map<String, Object?>> getTournamentByIdEnvelope({
    required String tournamentId,
  }) {
    return _apiClient.getEnvelopeDataMap('/api/v1/tournaments/$tournamentId');
  }

  @override
  Future<Map<String, Object?>> listTournamentsEnvelope({
    required int page,
    required int limit,
    TournamentListFilters? filters,
  }) {
    final params = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
    };
    if (filters != null) {
      if (filters.venueId != null) params['venueId'] = filters.venueId!;
      if (filters.startsAtFrom != null) {
        params['startsAtFrom'] = filters.startsAtFrom!.toUtc().toIso8601String();
      }
      if (filters.startsAtTo != null) {
        params['startsAtTo'] = filters.startsAtTo!.toUtc().toIso8601String();
      }
      if (filters.status != null) params['status'] = filters.status!;
      if (filters.sportId != null) params['sportId'] = filters.sportId!;
      if (filters.categoryId != null) {
        params['categoryId'] = filters.categoryId!;
      }
      if (filters.near != null) params['near'] = filters.near!;
      if (filters.radiusKm != null) {
        params['radiusKm'] = filters.radiusKm!.toString();
      }
    }
    return _apiClient.getEnvelopeDataMap(
      '/api/v1/tournaments',
      queryParameters: params,
    );
  }

  @override
  Future<Map<String, Object?>> listTournamentFormatPresetsEnvelope({
    required String sportId,
  }) {
    return _apiClient.getEnvelopeDataMap(
      '/api/v1/sports/$sportId/tournament-format-presets',
    );
  }

  @override
  Future<Map<String, Object?>> createTournamentEnvelope({
    required Map<String, Object?> body,
  }) async {
    final json = await _apiClient.postJson('/api/v1/tournaments', body: body);
    return decodeEnvelopeDataMap(json);
  }

  @override
  Future<Map<String, Object?>> getTournamentScheduleEnvelope({
    required String tournamentId,
  }) {
    return _apiClient.getEnvelopeDataMap(
      '/api/v1/tournaments/$tournamentId/schedule',
    );
  }

  @override
  Future<Map<String, Object?>> generateTournamentScheduleEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  }) async {
    final json = await _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/schedule:generate',
      body: body,
    );
    return decodeEnvelopeDataMap(json);
  }

  @override
  Future<Map<String, Object?>> advanceGroupsPlusKnockoutEnvelope({
    required String tournamentId,
  }) async {
    final json = await _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/schedule:advance-groups-plus-knockout',
      body: const {},
    );
    return decodeEnvelopeDataMap(json);
  }

  @override
  Future<Map<String, Object?>> getTournamentScoreboardEnvelope({
    required String tournamentId,
  }) {
    return _apiClient.getEnvelopeDataMap(
      '/api/v1/tournaments/$tournamentId/scoreboard',
    );
  }

  @override
  Future<Map<String, Object?>> listRegistrationsEnvelope({
    required String tournamentId,
  }) {
    return _apiClient.getEnvelopeDataMap(
      '/api/v1/tournaments/$tournamentId/registrations',
    );
  }

  @override
  Future<Map<String, Object?>> createRegistrationEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  }) async {
    final json = await _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/registrations',
      body: body,
    );
    return decodeEnvelopeDataMap(json);
  }

  @override
  Future<void> withdrawRegistration({
    required String tournamentId,
    required String userId,
  }) async {
    await _apiClient.postNoContent(
      '/api/v1/tournaments/$tournamentId/registrations/$userId/withdraw',
    );
  }

  @override
  Future<Map<String, Object?>> updateTournamentStatusEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.patchJson(
      '/api/v1/tournaments/$tournamentId/status',
      body: body,
    );
  }

  @override
  Future<Map<String, Object?>> updateTournamentVisibilityEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.patchJson(
      '/api/v1/tournaments/$tournamentId/visibility',
      body: body,
    );
  }

  @override
  Future<Map<String, Object?>> updateTournamentSettingsEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.patchJson(
      '/api/v1/tournaments/$tournamentId/settings',
      body: body,
    );
  }

  @override
  Future<Map<String, Object?>> listTournamentInvitationsEnvelope({
    required String tournamentId,
  }) {
    return _apiClient.getJson('/api/v1/tournaments/$tournamentId/invitations');
  }

  @override
  Future<Map<String, Object?>> searchTournamentInvitationCandidatesEnvelope({
    required String tournamentId,
    required String query,
  }) {
    return _apiClient.getJson(
      '/api/v1/tournaments/$tournamentId/invitations/candidates?q=${Uri.encodeQueryComponent(query)}',
    );
  }

  @override
  Future<Map<String, Object?>> createTournamentInvitationEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/invitations',
      body: body,
    );
  }

  @override
  Future<Map<String, Object?>> respondTournamentInvitationEnvelope({
    required String tournamentId,
    required String invitationId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/invitations/$invitationId/respond',
      body: body,
    );
  }

  @override
  Future<void> cancelTournamentInvitation({
    required String tournamentId,
    required String invitationId,
  }) async {
    await _apiClient.deleteNoContent(
      '/api/v1/tournaments/$tournamentId/invitations/$invitationId',
    );
  }

  @override
  Future<Map<String, Object?>> inviteGuestTournamentParticipantEnvelope({
    required String tournamentId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/invite-guest',
      body: body,
    );
  }

  @override
  Future<Map<String, Object?>> updateTournamentRegistrationStatusEnvelope({
    required String tournamentId,
    required String registrationId,
    required Map<String, Object?> body,
  }) {
    return _apiClient.patchJson(
      '/api/v1/tournaments/$tournamentId/registrations/$registrationId',
      body: body,
    );
  }

  @override
  Future<void> deleteTournamentRegistration({
    required String tournamentId,
    required String registrationId,
  }) async {
    await _apiClient.deleteNoContent(
      '/api/v1/tournaments/$tournamentId/registrations/$registrationId',
    );
  }

  @override
  Future<void> pairTournamentRegistrations({
    required String tournamentId,
    required String firstRegistrationId,
    required String secondRegistrationId,
  }) async {
    await _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/registrations/pairs',
      body: {
        'firstRegistrationId': firstRegistrationId,
        'secondRegistrationId': secondRegistrationId,
      },
    );
  }

  @override
  Future<void> unpairTournamentRegistration({
    required String tournamentId,
    required String registrationId,
  }) async {
    //? La respuesta trae `{ unpaired: bool }` pero al cliente no le aporta:
    //? recarga el roster igual y ahí ve el estado real.
    await _apiClient.deleteNoContent(
      '/api/v1/tournaments/$tournamentId/registrations/$registrationId/pair',
    );
  }

  @override
  Future<Map<String, Object?>> getMyTournamentMatchesEnvelope({
    required String tournamentId,
  }) {
    return _apiClient.getEnvelopeDataMap(
      '/api/v1/tournaments/$tournamentId/schedule/my-matches',
    );
  }

  @override
  Future<void> respondToTournamentSlot({
    required String tournamentId,
    required int roundNumber,
    required int matchNumber,
    required String response,
  }) async {
    await _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/schedule/rounds/$roundNumber/matches/$matchNumber/respond',
      body: {'response': response},
    );
  }

  @override
  Future<void> confirmPendingTournamentRegistrations({
    required String tournamentId,
  }) async {
    await _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/registrations/confirm-pending',
      body: const {},
    );
  }

  @override
  Future<Map<String, Object?>> getTournamentBracketEnvelope({
    required String tournamentId,
  }) {
    return _apiClient.getEnvelopeDataMap(
      '/api/v1/tournaments/$tournamentId/bracket',
    );
  }

  @override
  Future<Map<String, Object?>> getMyTournamentsEnvelope() {
    return _apiClient.getEnvelopeDataMap('/api/v1/users/me/tournaments');
  }

  @override
  Future<Map<String, Object?>> registerTournamentMatchResultEnvelope({
    required String tournamentId,
    required String matchId,
    required Map<String, Object?> body,
  }) async {
    final json = await _apiClient.postJson(
      '/api/v1/tournaments/$tournamentId/matches/$matchId/results',
      body: body,
    );
    return decodeEnvelopeDataMap(json);
  }

  @override
  Future<void> rescheduleTournamentMatch({
    required String tournamentId,
    required int roundNumber,
    required int matchNumber,
    required Map<String, Object?> body,
  }) {
    return _apiClient.postNoContent(
      '/api/v1/tournaments/$tournamentId/schedule/rounds/$roundNumber/matches/$matchNumber/reschedule',
      body: body,
    );
  }
}
