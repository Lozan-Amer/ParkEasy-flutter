import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../report_spot/report_spot_settings.dart';
import 'edit_name_dialog.dart';
import 'leaderboard.dart';
import 'leaderboard_service.dart';

/// S-9 · community score and leaderboard (FR-18, FR-19, FR-25).
class LeaderboardScreen extends StatefulWidget {
  LeaderboardScreen({super.key, LeaderboardService? service})
    : service = service ?? LeaderboardService();

  final LeaderboardService service;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  Leaderboard? _board;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Keeps the shown board while a new one loads. If that fails, a board
  /// that is already on the screen stays, with a message.
  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final board = await widget.service.load();
      if (mounted) setState(() => _board = board);
    } on LeaderboardException {
      if (!mounted) return;
      if (_board == null) {
        setState(() => _failed = true);
      } else {
        _say('הלוח לא התעדכן. בדקו את החיבור לאינטרנט.');
      }
    }
  }

  Future<void> _editName(String currentName) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          EditNameDialog(service: widget.service, currentName: currentName),
    );
    if (saved != true || !mounted) return;
    _say('השם עודכן.');
    await _load();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('לוח מובילים')),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    final board = _board;
    if (board == null) {
      if (!_failed) return const Center(child: CircularProgressIndicator());
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.cloud_off, size: 48, color: AppColors.oceanMid),
              const SizedBox(height: 12),
              const Text(
                'לא הצלחנו לטעון את הלוח. '
                'בדקו את החיבור לאינטרנט ונסו שוב.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('נסה שוב'),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _MyScoreCard(board: board, onEditName: () => _editName(board.myName)),
          const SizedBox(height: 20),
          const Text(
            '20 הנהגים המובילים',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (board.entries.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'עוד אין נהגים עם ניקוד. הדיווח הראשון פותח את הלוח.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final entry in board.entries) _EntryRow(entry: entry),
        ],
      ),
    );
  }
}

/// My score, my place and how points are earned (FR-18).
class _MyScoreCard extends StatelessWidget {
  const _MyScoreCard({required this.board, required this.onEditName});

  final Leaderboard board;
  final VoidCallback onEditName;

  @override
  Widget build(BuildContext context) {
    const points = ReportSpotSettings.pointsPerReport;
    final rank = board.myRank;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.oceanDeep, AppColors.oceanMid],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    board.myName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
                IconButton(
                  key: const Key('edit-name'),
                  tooltip: 'שינוי השם',
                  color: Colors.white,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: onEditName,
                ),
              ],
            ),
            Text(
              '${board.myScore} נקודות',
              key: const Key('my-score'),
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
            ),
            Text(
              rank == null
                  ? 'עוד אין לך מקום בלוח.'
                  : 'מקום $rank בקהילה',
              key: const Key('my-rank'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            const Text(
              'כל דיווח על חניה פנויה מוסיף $points נקודות. '
              'ביטול הדיווח מוריד אותן.',
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final LeaderboardEntry entry;

  @override
  Widget build(BuildContext context) {
    final leading = entry.rank <= 3;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label:
          'מקום ${entry.rank}, ${entry.displayName}'
          '${entry.isMe ? ' (זה אני)' : ''}, ${entry.score} נקודות',
      child: Container(
        key: entry.isMe ? const Key('my-row') : null,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: entry.isMe
              ? AppColors.oceanMint.withValues(alpha: 0.22)
              : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: entry.isMe ? AppColors.oceanTeal : Colors.black12,
            width: entry.isMe ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Text(
              '${entry.rank}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 10),
            Icon(
              leading ? Icons.emoji_events : Icons.person_outline,
              color: leading ? AppColors.parkingPaidLot : AppColors.oceanMid,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                // The words mark my row too, not only the color.
                entry.isMe ? '${entry.displayName} (אני)' : entry.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: entry.isMe ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${entry.score}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}
