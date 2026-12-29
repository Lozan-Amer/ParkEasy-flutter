import 'dart:async';

import 'package:parkeasy_app/features/leaderboard/leaderboard_service.dart';

// Fake for feature 9 (score and leaderboard). Answers like the server, from
// a list of profiles in memory.

class FakeLeaderboardService extends LeaderboardService {
  FakeLeaderboardService(this.profiles, {this.userId = 'me'});

  final List<Map<String, dynamic>> profiles;
  String? userId;
  bool offline = false;

  /// True: the database refuses the change (0 rows).
  bool refuseName = false;
  int nameUpdates = 0;

  static Map<String, dynamic> profile(String id, String? name, int score) => {
    'id': id,
    'display_name': name,
    'score': score,
  };

  void _network() {
    if (offline) throw TimeoutException('no network');
  }

  @override
  String? get currentUserId => userId;

  @override
  Future<List<Map<String, dynamic>>> fetchTop() async {
    _network();
    final sorted = profiles.where((p) => (p['score'] as int) > 0).toList()
      ..sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));
    return sorted.take(LeaderboardService.size).toList();
  }

  @override
  Future<Map<String, dynamic>?> fetchProfile(String userId) async {
    _network();
    return profiles.where((p) => p['id'] == userId).firstOrNull;
  }

  @override
  Future<int> countAbove(int score) async {
    _network();
    return profiles.where((p) => (p['score'] as int) > score).length;
  }

  @override
  Future<int> updateName(String userId, String name) async {
    nameUpdates++;
    _network();
    if (refuseName) return 0;
    profiles.firstWhere((p) => p['id'] == userId)['display_name'] = name;
    return 1;
  }
}
