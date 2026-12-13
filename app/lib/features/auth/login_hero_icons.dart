import 'package:flutter/material.dart';

/// Retained call contract; no product thumbnails, animation or network assets.
class LoginHeroIcons extends StatelessWidget {
  const LoginHeroIcons({super.key, this.count = 12});
  final int count;
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
