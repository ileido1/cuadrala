final class MatchParticipantDto {
  const MatchParticipantDto({
    required this.userId,
    this.displayName,
    required this.joinedAt,
    this.paymentConfirmed = false,
  });

  final String userId;
  final String? displayName;
  final DateTime joinedAt;
  final bool paymentConfirmed;

  static MatchParticipantDto fromJson(Map<String, Object?> json) {
    final joinedAtRaw = json['joinedAt'] ?? json['createdAt'];
    return MatchParticipantDto(
      userId: json['userId'] as String? ?? '',
      displayName: json['displayName'] as String?,
      joinedAt: DateTime.parse(joinedAtRaw as String),
      paymentConfirmed: json['paymentConfirmed'] == true,
    );
  }
}

final class MatchDetailDto {
  const MatchDetailDto({
    required this.id,
    required this.sportId,
    required this.categoryId,
    this.categoryName,
    required this.type,
    required this.status,
    required this.scheduledAt,
    required this.pricePerPlayerCents,
    required this.maxParticipants,
    required this.participantCount,
    required this.openSpots,
    required this.courtId,
    this.venueId,
    required this.clubName,
    required this.courtName,
    required this.locationLabel,
    required this.tournamentId,
    required this.participants,
    required this.createdAt,
    required this.updatedAt,
    this.pricingCurrency,
    this.displayCurrency,
    this.affectsElo = true,
    this.organizerUserId,
    this.blockEndsAt,
    this.resultDraftStatus,
    this.venueIsPartner = true,
  });

  final String id;
  final String sportId;
  final String categoryId;
  final String? categoryName;
  final String type;
  final String status;
  final DateTime? scheduledAt;
  final int pricePerPlayerCents;
  final int maxParticipants;
  final int participantCount;
  final int openSpots;
  final String? courtId;
  final String? venueId;
  final String? clubName;
  final String? courtName;
  final String? locationLabel;
  final String? tournamentId;
  final List<MatchParticipantDto> participants;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? pricingCurrency;
  final String? displayCurrency;
  final bool affectsElo;

  /// Organizador según la API. Nulo con APIs anteriores al campo.
  final String? organizerUserId;

  /// Fin del bloque de cancha según la API (la hora a la que la partida se
  /// cierra sola). Nulo sin hora o con APIs anteriores al campo.
  final DateTime? blockEndsAt;

  /// Estado del último borrador de resultado (`DRAFT`, `REJECTED`, `FINALIZED`), si existe.
  final String? resultDraftStatus;

  /// `true` si la sede está afiliada (pagos/reservas in-app); `false` si es club de directorio.
  final bool venueIsPartner;

  //? Las APIs viejas no mandan `organizerUserId`; ahí se mantiene la regla
  //? anterior (el primer participante es quien creó la partida).
  String? get resolvedOrganizerUserId =>
      organizerUserId ??
      (participants.isEmpty ? null : participants.first.userId);

  bool isOrganizer(String? userId) =>
      userId != null && userId == resolvedOrganizerUserId;

  static MatchDetailDto fromJson(Map<String, Object?> json) {
    final participantsRaw = json['participants'];
    final participants = participantsRaw is List
        ? participantsRaw
              .whereType<Map<String, Object?>>()
              .map(MatchParticipantDto.fromJson)
              .toList()
        : <MatchParticipantDto>[];

    final maxParticipants = (json['maxParticipants'] as num).toInt();
    final participantCountRaw = json['participantCount'];
    final participantCount = participantCountRaw is num
        ? participantCountRaw.toInt()
        : participants.length;

    final openSpotsRaw = json['openSpots'];
    final openSpots = openSpotsRaw is num
        ? openSpotsRaw.toInt()
        : (maxParticipants - participantCount).clamp(0, maxParticipants);

    return MatchDetailDto(
      id: json['id'] as String,
      sportId: json['sportId'] as String,
      categoryId: json['categoryId'] as String,
      categoryName: json['categoryName'] as String?,
      type: json['type'] as String,
      status: json['status'] as String,
      scheduledAt: json['scheduledAt'] == null
          ? null
          : DateTime.tryParse(json['scheduledAt'] as String),
      pricePerPlayerCents: (json['pricePerPlayerCents'] as num).toInt(),
      maxParticipants: maxParticipants,
      participantCount: participantCount,
      openSpots: openSpots,
      courtId: json['courtId'] as String?,
      venueId: json['venueId'] as String?,
      clubName: json['clubName'] as String?,
      courtName: json['courtName'] as String?,
      locationLabel: json['locationLabel'] as String?,
      tournamentId: json['tournamentId'] as String?,
      participants: participants,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      pricingCurrency: json['pricingCurrency'] as String?,
      displayCurrency: json['displayCurrency'] as String?,
      affectsElo: json['affectsElo'] as bool? ?? true,
      organizerUserId: json['organizerUserId'] as String?,
      blockEndsAt: json['blockEndsAt'] is String
          ? DateTime.parse(json['blockEndsAt'] as String)
          : null,
      resultDraftStatus: json['resultDraft'] is Map<String, Object?>
          ? (json['resultDraft'] as Map<String, Object?>)['status'] as String?
          : null,
      venueIsPartner: json['venueIsPartner'] as bool? ?? true,
    );
  }
}
