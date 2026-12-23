import 'package:cuadrala_mobile/src/core/failures/app_failure.dart';
import 'package:cuadrala_mobile/src/features/catalog/data/catalog_repository.dart';
import 'package:cuadrala_mobile/src/features/catalog/data/models/category_dto.dart';
import 'package:cuadrala_mobile/src/features/catalog/data/models/sport_dto.dart';
import 'package:cuadrala_mobile/src/features/matches/data/matches_repository.dart';
import 'package:cuadrala_mobile/src/features/matches/data/models/match_detail_dto.dart';
import 'package:cuadrala_mobile/src/features/matches/data/models/open_match_dto.dart';
import 'package:cuadrala_mobile/src/features/matches/domain/scoring/set_score.dart';
import 'package:cuadrala_mobile/src/features/matches/presentation/cubit/result_entry_cubit.dart';
import 'package:cuadrala_mobile/src/features/matches/presentation/cubit/result_entry_state.dart';
import 'package:cuadrala_mobile/src/features/profile/data/models/user_me_dto.dart';
import 'package:cuadrala_mobile/src/features/profile/data/models/user_rating_dto.dart';
import 'package:cuadrala_mobile/src/features/profile/data/profile_repository.dart';
import 'package:cuadrala_mobile/src/features/quick_match/data/quick_match_repository.dart';
import 'package:cuadrala_mobile/src/features/quick_match/presentation/cubit/quick_match_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockQuickMatchRepository extends Mock implements QuickMatchRepository {}

class _MockCatalogRepository extends Mock implements CatalogRepository {}

class _MockProfileRepository extends Mock implements ProfileRepository {}

class _MockMatchesRepository extends Mock implements MatchesRepository {}

void main() {
  group('Ola 2 mobile fixes', () {
    test('should parse null userId and displayName safely on guest participants', () {
      final preview = ParticipantPreviewDto.fromJson(const {
        'userId': null,
        'displayName': null,
      });
      final participant = MatchParticipantDto.fromJson(const {
        'userId': null,
        'displayName': null,
        'joinedAt': '2026-12-23T12:00:00.000Z',
      });

      expect(preview.userId, '');
      expect(preview.displayName, '');
      expect(participant.userId, '');
      expect(participant.displayName, isNull);
    });

    test('should prioritize player actual category in QuickMatchCubit.defaultConfiguration', () async {
      final catalog = _MockCatalogRepository();
      final profile = _MockProfileRepository();

      when(() => catalog.listSports()).thenAnswer(
        (_) async => const [
          SportDto(id: 'sport-padel', name: 'Pádel', code: 'PADEL'),
        ],
      );
      when(() => catalog.listCategories(sportId: 'sport-padel')).thenAnswer(
        (_) async => const [
          CategoryDto(
            id: 'cat-1',
            sportId: 'sport-padel',
            name: '1ra',
            scheme: 'ORDINAL',
            slug: '1ra',
            sortOrder: 1,
          ),
          CategoryDto(
            id: 'cat-5',
            sportId: 'sport-padel',
            name: '5ta',
            scheme: 'ORDINAL',
            slug: '5ta',
            sortOrder: 5,
          ),
        ],
      );
      when(() => profile.getMe()).thenAnswer(
        (_) async => const UserMeDto(
          id: 'user-1',
          email: 'a@b.com',
          name: 'Ana',
          subscriptionType: 'FREE',
        ),
      );
      when(() => profile.getUserRatings(userId: 'user-1')).thenAnswer(
        (_) async => [
          UserRatingDto(
            categoryId: 'cat-5',
            rating: 1200,
            updatedAt: DateTime.utc(2026, 12, 20),
            sportId: 'sport-padel',
          ),
        ],
      );

      final cubit = QuickMatchCubit(
        repository: _MockQuickMatchRepository(),
        catalogRepository: catalog,
        profileRepository: profile,
      );
      addTearDown(cubit.close);

      final config = await cubit.defaultConfiguration();
      expect(config, isNotNull);
      expect(config!.sports.first.categories.first.id, 'cat-5');
    });

    test('should fallback to reproposeResultDraft when upsert returns BORRADOR_RECHAZADO', () async {
      final matchesRepo = _MockMatchesRepository();
      final catalogRepo = _MockCatalogRepository();

      when(() => matchesRepo.getMatchById('match-1')).thenAnswer(
        (_) async => MatchDetailDto(
          id: 'match-1',
          sportId: 'sport-padel',
          categoryId: 'cat-5',
          type: 'REGULAR',
          status: 'FINISHED',
          scheduledAt: DateTime.utc(2026, 12, 23, 18),
          pricePerPlayerCents: 0,
          maxParticipants: 4,
          participantCount: 4,
          openSpots: 0,
          courtId: 'court-1',
          clubName: 'Club',
          courtName: 'Cancha 1',
          locationLabel: 'Caracas',
          tournamentId: null,
          participants: [
            MatchParticipantDto(userId: 'u1', joinedAt: DateTime.utc(2026)),
            MatchParticipantDto(userId: 'u2', joinedAt: DateTime.utc(2026)),
            MatchParticipantDto(userId: 'u3', joinedAt: DateTime.utc(2026)),
            MatchParticipantDto(userId: 'u4', joinedAt: DateTime.utc(2026)),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      );
      when(() => catalogRepo.listSports()).thenAnswer(
        (_) async => const [
          SportDto(id: 'sport-padel', name: 'Pádel', code: 'PADEL'),
        ],
      );
      when(
        () => matchesRepo.upsertResultDraft(
          matchId: any(named: 'matchId'),
          scores: any(named: 'scores'),
          teams: any(named: 'teams'),
          sets: any(named: 'sets'),
          sideByUserId: any(named: 'sideByUserId'),
        ),
      ).thenThrow(
        const AppFailure(
          code: 'BORRADOR_RECHAZADO',
          message: 'El borrador fue rechazado.',
        ),
      );
      when(
        () => matchesRepo.reproposeResultDraft(
          matchId: any(named: 'matchId'),
          scores: any(named: 'scores'),
          teams: any(named: 'teams'),
          sets: any(named: 'sets'),
          sideByUserId: any(named: 'sideByUserId'),
        ),
      ).thenAnswer((_) async {});

      final cubit = ResultEntryCubit(
        matchesRepository: matchesRepo,
        catalogRepository: catalogRepo,
        matchId: 'match-1',
      );
      addTearDown(cubit.close);

      await cubit.load();
      cubit.assignToPosition(CourtPosition.teamAReves, 'u1');
      cubit.assignToPosition(CourtPosition.teamADrive, 'u2');
      cubit.assignToPosition(CourtPosition.teamBReves, 'u3');
      cubit.assignToPosition(CourtPosition.teamBDrive, 'u4');
      cubit.addSet(const SetScore(teamA: 6, teamB: 4));
      cubit.addSet(const SetScore(teamA: 6, teamB: 3));

      await cubit.submit();

      expect(cubit.state.submitted, isTrue);
      verify(
        () => matchesRepo.reproposeResultDraft(
          matchId: 'match-1',
          scores: any(named: 'scores'),
          teams: any(named: 'teams'),
          sets: any(named: 'sets'),
          sideByUserId: any(named: 'sideByUserId'),
        ),
      ).called(1);
    });
  });
}
