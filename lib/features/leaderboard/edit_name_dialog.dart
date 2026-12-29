import 'package:flutter/material.dart';

import 'leaderboard.dart';
import 'leaderboard_service.dart';

/// Asks for a new display name and saves it (FR-25). Closes with true only
/// after the server saved the name.
class EditNameDialog extends StatefulWidget {
  const EditNameDialog({
    super.key,
    required this.service,
    required this.currentName,
  });

  final LeaderboardService service;
  final String currentName;

  @override
  State<EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<EditNameDialog> {
  late final _controller = TextEditingController(text: widget.currentName);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final problem = validateDisplayName(_controller.text);
    setState(() {
      _error = problem;
      _saving = problem == null;
    });
    if (problem != null) return;
    try {
      await widget.service.saveName(_controller.text);
      if (mounted) Navigator.pop(context, true);
    } on LeaderboardException {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'השם לא נשמר. בדקו את החיבור לאינטרנט ונסו שוב.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('השם שלי בלוח'),
      content: TextField(
        key: const Key('display-name-field'),
        controller: _controller,
        enabled: !_saving,
        autofocus: true,
        maxLength: maxDisplayNameLength,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          helperText: 'השם מוצג לכל הנהגים.',
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('ביטול'),
        ),
        TextButton(
          key: const Key('save-name'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'שומר…' : 'שמור'),
        ),
      ],
    );
  }
}
