import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/data/services/tutorial_progress_service.dart';
import 'package:client/domain/models/tutorial_module.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';

/// Riverpod 3 [Notifier] managing completed training modules with local &
/// cloud synchronization using strongly typed [TutorialModule] values.
class TutorialProgressNotifier extends Notifier<Set<TutorialModule>> {
  late TutorialProgressService _service;
  int _stateVersion = 0;

  @override
  Set<TutorialModule> build() {
    _service = ref.watch(tutorialProgressServiceProvider);
    final version = ++_stateVersion;

    ref.listen<AsyncValue<bool>>(connectivityProvider, (previous, next) {
      if (next.value == true) {
        sync();
      }
    });

    ref.listen(currentUserProvider, (previous, next) {
      if (next?.id != previous?.id) {
        _onAuthChanged(next);
      }
    });

    Future.microtask(() => _init(version));
    return <TutorialModule>{};
  }

  Future<void> _init(int version) async {
    if (!ref.mounted || version != _stateVersion) return;
    final user = ref.read(currentUserProvider);
    final modules = await _service.syncCompletedModules(user);
    if (!ref.mounted || version != _stateVersion) return;
    state = modules;
  }

  Future<void> _onAuthChanged(User? newUser) async {
    if (!ref.mounted) return;
    final version = ++_stateVersion;
    if (newUser == null) {
      state = <TutorialModule>{};
    } else {
      final modules = await _service.syncCompletedModules(newUser);
      if (!ref.mounted || version != _stateVersion) return;
      state = modules;
    }
  }

  bool isUnlocked(TutorialModule module) {
    if (module == TutorialModule.basics) return true;
    final index = TutorialModule.values.indexOf(module);
    if (index <= 0) return true;
    return state.contains(TutorialModule.values[index - 1]);
  }

  bool isUnlockedById(String moduleId) =>
      isUnlocked(TutorialModule.fromId(moduleId));

  bool isCompleted(TutorialModule module) => state.contains(module);

  Future<void> completeModule(TutorialModule module) async {
    if (state.contains(module)) return;

    _stateVersion++;
    final updated = {...state, module};
    state = updated;

    final user = ref.read(currentUserProvider);
    await _service.saveLocalCompletedModules(updated, user?.id);

    if (user != null) {
      await _service.saveCloudCompletedModules(user, updated);
      final newBp = await _service.claimModuleBp(module);
      if (newBp != null && ref.mounted) {
        ref.invalidate(userProfileProvider);
      }
    }
  }

  Future<void> completeModuleById(String moduleId) =>
      completeModule(TutorialModule.fromId(moduleId));

  Future<void> sync() async {
    if (!ref.mounted) return;
    final version = _stateVersion;
    final user = ref.read(currentUserProvider);
    final merged = await _service.syncCompletedModules(user);
    if (!ref.mounted || version != _stateVersion) return;
    state = merged;
  }

  Future<void> resetProgress() async {
    _stateVersion++;
    state = <TutorialModule>{};
    final user = ref.read(currentUserProvider);
    await _service.clearCompletedModules(user?.id);
    if (user != null) {
      await _service.saveCloudCompletedModules(user, <TutorialModule>{});
    }
  }
}

final tutorialProgressProvider =
    NotifierProvider<TutorialProgressNotifier, Set<TutorialModule>>(
      TutorialProgressNotifier.new,
    );
