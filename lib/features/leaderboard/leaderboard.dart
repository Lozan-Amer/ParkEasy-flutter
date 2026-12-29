import '../details/report_details_service.dart' show ReporterInfo;

/// One driver on the board (FR-19).
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.displayName,
    required this.score,
    required this.isMe,
  });

  final int rank;
  final String displayName;
  final int score;
  final bool isMe;
}

/// What S-9 shows: the leading drivers, and my own place and score.
class Leaderboard {
  const Leaderboard({
    required this.entries,
    required this.myName,
    required this.myScore,
    required this.myRank,
  });

  /// Builds the board from the profile rows, which the server already
  /// sorted from the highest score to the lowest.
  ///
  /// Drivers with the same score share a place: 1, 2, 2, 4.
  factory Leaderboard.fromRows({
    required List<Map<String, dynamic>> top,
    required Map<String, dynamic>? me,
    required int driversAboveMe,
    required String myId,
  }) {
    final entries = <LeaderboardEntry>[];
    for (final (index, row) in top.indexed) {
      final score = scoreOf(row);
      final tied = entries.isNotEmpty && entries.last.score == score;
      entries.add(
        LeaderboardEntry(
          rank: tied ? entries.last.rank : index + 1,
          displayName: ReporterInfo.safeName(row['display_name'] as String?),
          score: score,
          isMe: row['id'] == myId,
        ),
      );
    }
    final myScore = scoreOf(me);
    return Leaderboard(
      entries: entries,
      myName: ReporterInfo.safeName(me?['display_name'] as String?),
      myScore: myScore,
      myRank: myScore > 0 ? driversAboveMe + 1 : null,
    );
  }

  static int scoreOf(Map<String, dynamic>? row) =>
      (row?['score'] as num?)?.toInt() ?? 0;

  final List<LeaderboardEntry> entries;
  final String myName;
  final int myScore;

  /// Null while I have no points.
  final int? myRank;
}

/// Checks a display name (FR-25). Returns a message, or null when it is
/// fine. Other drivers see the name, so an email address is refused (NFR-7).
String? validateDisplayName(String? value) {
  final name = value?.trim() ?? '';
  if (name.length < 2) return 'השם צריך לכלול לפחות 2 תווים.';
  if (name.length > maxDisplayNameLength) {
    return 'השם יכול לכלול עד $maxDisplayNameLength תווים.';
  }
  if (name.contains('@')) return 'השם מוצג לכולם, לכן אי אפשר לכתוב בו מייל.';
  return null;
}

const int maxDisplayNameLength = 30;
