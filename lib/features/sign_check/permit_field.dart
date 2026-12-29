import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// The optional question about a zone permit in S-10 (FR-28).
enum PermitChoice {
  notSpecified('לא רוצה לציין'),
  hasPermit('יש לי תו'),
  noPermit('אין לי תו');

  const PermitChoice(this.label);

  final String label;
}

class PermitField extends StatelessWidget {
  const PermitField({
    super.key,
    required this.choice,
    required this.zoneController,
    required this.enabled,
    required this.onChanged,
  });

  final PermitChoice choice;
  final TextEditingController zoneController;
  final bool enabled;
  final ValueChanged<PermitChoice> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'יש לך תו חניה אזורי של הרשות הזו?',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.oceanDeep,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in PermitChoice.values)
              ChoiceChip(
                key: Key('permit-${option.name}'),
                label: Text(option.label),
                selected: choice == option,
                selectedColor: AppColors.oceanTeal,
                checkmarkColor: Colors.white,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: choice == option ? Colors.white : AppColors.oceanDeep,
                ),
                onSelected: enabled ? (_) => onChanged(option) : null,
              ),
          ],
        ),
        if (choice == PermitChoice.hasPermit)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextField(
              key: const Key('permit-zone'),
              controller: zoneController,
              enabled: enabled,
              maxLength: 30,
              decoration: const InputDecoration(
                labelText: 'לאיזה אזור? כפי שכתוב בתו',
                hintText: 'למשל: 3',
                counterText: '',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
