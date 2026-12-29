import 'package:flutter/material.dart';

/// The "הרכב שלי" button in the main screen's app bar (FR-21).
class MyCarButton extends StatelessWidget {
  const MyCarButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('my-car-button'),
      tooltip: 'הרכב שלי',
      icon: const Icon(Icons.directions_car_filled_outlined),
      onPressed: onPressed,
    );
  }
}
