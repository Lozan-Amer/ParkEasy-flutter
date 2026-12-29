import 'package:flutter/material.dart';

/// The "לוח מובילים" button in the main screen's app bar (FR-19).
class LeaderboardButton extends StatelessWidget {
  const LeaderboardButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('leaderboard-button'),
      tooltip: 'לוח מובילים',
      icon: const Icon(Icons.emoji_events_outlined),
      onPressed: onPressed,
    );
  }
}
