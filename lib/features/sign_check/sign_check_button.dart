import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// The "אפשר לחנות פה?" button on the map (FR-27). It works without a
/// location, because the answer depends only on the photo of the sign.
class SignCheckButton extends StatelessWidget {
  const SignCheckButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      key: const Key('sign-check-button'),
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.oceanDeep,
        minimumSize: const Size(48, 48),
        elevation: 4,
        padding: const EdgeInsets.symmetric(horizontal: 18),
      ),
      onPressed: onPressed,
      icon: const Icon(
        Icons.document_scanner_outlined,
        color: AppColors.oceanTeal,
      ),
      label: const Text(
        'אפשר לחנות פה?',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
