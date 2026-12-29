import 'package:supabase_flutter/supabase_flutter.dart';

import 'leaderboard.dart';

/// Thrown when the server could not be reached or refused.
class LeaderboardException implements Exception {
  const LeaderboardException(this.cause);

  final Object cause;

  @override
  String toString() => 'LeaderboardException: $cause';
}

/// Reads the community score (FR-18, FR-19) and changes my display name
/// (FR-25).
///
/// The app never writes a score. Points are given and taken only by the
/// database (`supabase/sql/community_score.sql`, NFR-15).
class LeaderboardService {
  LeaderboardService({this.client});

  static const String table = 'profiles';
  static const String columns = 'id, display_name, score';
  static const int size = 20;
  static const Duration requestTimeout = Duration(seconds: 12);

  /// Can be passed in tests; when null the app's Supabase client is used.
  final SupabaseClient? client;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  // ---- Calls to Supabase, one each. Tests replace only these. ----

  String? get currentUserId => _supabase.auth.currentUser?.id;

  /// The [size] drivers with the most points. Drivers without points are
  /// not on the board. The id keeps the order of equal scores fixed.
  Future<List<Map<String, dynamic>>> fetchTop() => _supabase
      .from(table)
      .select(columns)
      .gt('score', 0)
      .order('score', ascending: false)
      .order('id', ascending: true)
      .limit(size)
      .timeout(requestTimeout);

  Future<Map<String, dynamic>?> fetchProfile(String userId) => _supabase
      .from(table)
      .select(columns)
      .eq('id', userId)
      .maybeSingle()
      .timeout(requestTimeout);

  Future<int> countAbove(int score) => _supabase
      .from(table)
      .count(CountOption.exact)
      .gt('score', score)
      .timeout(requestTimeout);

  /// Returns how many rows changed (0 or 1).
  Future<int> updateName(String userId, String name) async {
    final rows = await _supabase
        .from(table)
        .update({'display_name': name})
        .eq('id', userId)
        .select('id')
        .timeout(requestTimeout);
    return rows.length;
  }

  // ---- What the screen uses ----

  Future<Leaderboard> load() async {
    try {
      final userId = _requireUser();
      final (top, me) = await (fetchTop(), fetchProfile(userId)).wait;
      final myScore = Leaderboard.scoreOf(me);
      return Leaderboard.fromRows(
        top: top,
        me: me,
        driversAboveMe: myScore > 0 ? await countAbove(myScore) : 0,
        myId: userId,
      );
    } catch (error) {
      throw LeaderboardException(error);
    }
  }

  Future<void> saveName(String name) async {
    try {
      final changed = await updateName(_requireUser(), name.trim());
      if (changed != 1) throw StateError('no profile was changed');
    } catch (error) {
      throw LeaderboardException(error);
    }
  }

  String _requireUser() {
    final userId = currentUserId;
    if (userId == null) throw StateError('not logged in');
    return userId;
  }
}
