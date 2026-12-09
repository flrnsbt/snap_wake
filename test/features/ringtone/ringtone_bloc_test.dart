import 'dart:typed_data';

import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeRingtoneRepository implements RingtoneRepository {
  List<Ringtone> ringtones = const [
    Ringtone(id: 'builtin_classic', name: 'Classic'),
    Ringtone(id: 'builtin_chime', name: 'Chime'),
  ];
  String? defaultID;
  Object? error;

  @override
  Future<List<Ringtone>> getRingtones() async {
    if (error != null) throw error!;
    return ringtones;
  }

  @override
  Future<String?> getDefaultRingtoneID() async => defaultID;

  @override
  Future<Uint8List> audioBytes(Ringtone ringtone) async => Uint8List(0);

  @override
  Future<Ringtone> addCustomRingtone({
    required String name,
    required Uint8List bytes,
    int? trimStartMs,
    int? trimEndMs,
  }) async {
    final ringtone = Ringtone(id: 'custom_$name', name: name, isCustom: true);
    ringtones = [...ringtones, ringtone];
    return ringtone;
  }

  @override
  Future<void> deleteRingtone(String id) async {
    ringtones = [
      for (final ringtone in ringtones)
        if (ringtone.id != id) ringtone,
    ];
    if (defaultID == id) defaultID = null;
  }

  @override
  Future<void> setDefaultRingtone(String? id) async {
    defaultID = id;
  }
}

void main() {
  late FakeRingtoneRepository repository;
  late RingtoneBloc bloc;

  tearDown(() async {
    await bloc.close();
  });

  RingtoneLoaded loaded(RingtoneBloc bloc) {
    final state = bloc.state;
    expect(state, isA<RingtoneLoaded>());
    return state as RingtoneLoaded;
  }

  test(
    'loads built-in ringtones and falls back to the first as default',
    () async {
      repository = FakeRingtoneRepository();
      bloc = RingtoneBloc(ringtoneRepository: repository)
        ..add(const RingtoneStarted());

      final state = await bloc.stream.firstWhere(
        (state) => state is RingtoneLoaded,
      ) as RingtoneLoaded;

      expect(state.ringtones, hasLength(2));
      expect(state.defaultRingtoneId, 'builtin_classic');
      expect(state.defaultRingtone?.name, 'Classic');
    },
  );

  test('uses the stored default when set', () async {
    repository = FakeRingtoneRepository()..defaultID = 'builtin_chime';
    bloc = RingtoneBloc(ringtoneRepository: repository)
      ..add(const RingtoneStarted());

    final state = await bloc.stream.firstWhere(
      (state) => state is RingtoneLoaded,
    ) as RingtoneLoaded;

    expect(state.defaultRingtoneId, 'builtin_chime');
  });

  test('emits failure when loading fails', () async {
    repository = FakeRingtoneRepository()..error = Exception('boom');
    bloc = RingtoneBloc(ringtoneRepository: repository)
      ..add(const RingtoneStarted());

    await bloc.stream.firstWhere((state) => state is RingtoneFailure);
  });

  test('adds a custom ringtone', () async {
    repository = FakeRingtoneRepository();
    bloc = RingtoneBloc(ringtoneRepository: repository)
      ..add(const RingtoneStarted());
    await bloc.stream.firstWhere((state) => state is RingtoneLoaded);

    bloc.add(
      RingtoneCustomAdded(
        name: 'My tone',
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
    );

    final state = await bloc.stream.firstWhere(
      (state) =>
          state is RingtoneLoaded &&
          state.ringtones.any((r) => r.name == 'My tone'),
    ) as RingtoneLoaded;

    expect(state.ringtones.last.isCustom, isTrue);
  });

  test('deletes a custom ringtone and clears a stale default', () async {
    repository = FakeRingtoneRepository();
    bloc = RingtoneBloc(ringtoneRepository: repository)
      ..add(const RingtoneStarted());
    await bloc.stream.firstWhere((state) => state is RingtoneLoaded);

    bloc.add(RingtoneCustomAdded(name: 'Temp', bytes: Uint8List.fromList([9])));
    await bloc.stream.firstWhere(
      (state) =>
          state is RingtoneLoaded &&
          state.ringtones.any((r) => r.name == 'Temp'),
    );

    final customId = repository.ringtones.last.id;
    repository.defaultID = customId;
    bloc.add(RingtoneDeleted(customId));

    final state = await bloc.stream.firstWhere(
      (state) =>
          state is RingtoneLoaded &&
          state.ringtones.every((r) => r.id != customId),
    ) as RingtoneLoaded;

    expect(state.ringtones, hasLength(2));
    expect(state.defaultRingtoneId, 'builtin_classic');
  });

  test('changes the default ringtone', () async {
    repository = FakeRingtoneRepository();
    bloc = RingtoneBloc(ringtoneRepository: repository)
      ..add(const RingtoneStarted());
    await bloc.stream.firstWhere((state) => state is RingtoneLoaded);

    bloc.add(const RingtoneDefaultChanged('builtin_chime'));

    final state = await bloc.stream.firstWhere(
      (state) =>
          state is RingtoneLoaded &&
          state.defaultRingtoneId == 'builtin_chime' &&
          !state.isMutating,
    ) as RingtoneLoaded;

    expect(loaded(bloc).defaultRingtoneId, 'builtin_chime');
    expect(state.defaultRingtone?.name, 'Chime');
  });
}
