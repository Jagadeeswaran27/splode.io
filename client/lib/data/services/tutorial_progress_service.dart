import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/domain/models/tutorial_module.dart';

final tutorialProgressServiceProvider = Provider(
  (ref) => TutorialProgressService(
    clientProvider: () => ref.read(supabaseClientProvider),
  ),
);

/// Service handling user-scoped local (SharedPreferences) and cloud (Supabase)
/// persistence for training module completion and unlock progress.
class TutorialProgressService {
  final SupabaseClient Function()? clientProvider;

  const TutorialProgressService({this.clientProvider});

  SupabaseClient get _client =>
      clientProvider != null ? clientProvider!() : Supabase.instance.client;
  static const String _storageKey = 'splode_completed_tutorials';
  static const String _metadataKey = 'completed_tutorials';

  String _getStorageKey(String? userId) =>
      userId != null ? '${_storageKey}_$userId' : '${_storageKey}_guest';

  /// Retrieves the set of completed [TutorialModule]s from local storage for [userId].
  Future<Set<TutorialModule>> getLocalCompletedModules([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _getStorageKey(userId);
    var list = prefs.getStringList(key);

    // Fallback to legacy unscoped key only for unauthenticated guest
    if (list == null && userId == null) {
      list = prefs.getStringList(_storageKey);
    }

    return list
            ?.map((e) => TutorialModule.tryFromId(e))
            .whereType<TutorialModule>()
            .toSet() ??
        <TutorialModule>{};
  }

  /// Persists the set of completed [TutorialModule]s to local storage for [userId].
  Future<void> saveLocalCompletedModules(
    Set<TutorialModule> modules, [
    String? userId,
  ]) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _getStorageKey(userId);
    await prefs.setStringList(
      key,
      modules.map((m) => m.id).toList(),
    );
  }

  /// Clears local storage of completed modules for [userId].
  Future<void> clearCompletedModules([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _getStorageKey(userId);
    await prefs.remove(key);
    // Also cleanup legacy unscoped key if present
    await prefs.remove(_storageKey);
  }

  /// Fetches completed [TutorialModule]s from Supabase user metadata.
  Future<Set<TutorialModule>> getCloudCompletedModules(User user) async {
    try {
      final raw = user.userMetadata?[_metadataKey];
      if (raw is List) {
        return raw
            .map((e) => TutorialModule.tryFromId(e?.toString()))
            .whereType<TutorialModule>()
            .toSet();
      }
    } catch (e, st) {
      AppLogger.warn(
        'TutorialProgressService',
        'Failed to parse cloud completed modules',
        error: e,
        stackTrace: st,
      );
    }
    return <TutorialModule>{};
  }

  /// Saves completed [TutorialModule]s to Supabase user metadata.
  Future<void> saveCloudCompletedModules(
    User user,
    Set<TutorialModule> modules,
  ) async {
    try {
      await _client.auth.updateUser(
        UserAttributes(
          data: {
            _metadataKey: modules.map((m) => m.id).toList(),
          },
        ),
      );
    } catch (e, st) {
      AppLogger.warn(
        'TutorialProgressService',
        'Failed to sync completed modules to cloud',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Syncs local and cloud completed modules for [user], returning the merged set.
  Future<Set<TutorialModule>> syncCompletedModules(User? user) async {
    if (user == null) {
      return getLocalCompletedModules(null);
    }

    final localModules = await getLocalCompletedModules(user.id);
    final cloudModules = await getCloudCompletedModules(user);
    final merged = {...localModules, ...cloudModules};

    if (merged.length != localModules.length) {
      await saveLocalCompletedModules(merged, user.id);
    }
    if (merged.length != cloudModules.length) {
      await saveCloudCompletedModules(user, merged);
    }

    return merged;
  }

  /// Atomically claims the one-time Blast Points bounty for [module] via the
  /// server-side `claim_tutorial_bp` RPC. Returns the new BP balance, or `null`
  /// if already claimed or offline.
  Future<int?> claimModuleBp(TutorialModule module) async {
    try {
      final result = await _client.rpc(
        'claim_tutorial_bp',
        params: {'p_module_id': module.id},
      );
      return (result as num?)?.toInt();
    } catch (e, st) {
      AppLogger.warn(
        'TutorialProgressService',
        'Failed to claim module BP for ${module.id}',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }
}
