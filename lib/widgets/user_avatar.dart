import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../theme/brand.dart';

/// The customer's picture; without one, their first letter or a person icon.
/// The colours are the caller's, so each header keeps its own look.
class UserAvatar extends StatelessWidget {
  final int? resourceId;
  final String? letter;
  final double radius;
  final Color background;
  final Color foreground;

  const UserAvatar({
    super.key,
    required this.resourceId,
    required this.letter,
    required this.radius,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = letter == null
        ? Icon(Icons.person_outline, size: radius, color: foreground)
        : Text(letter!,
            style: Brand.display(context,
                size: radius * 0.7, color: foreground));
    final id = resourceId;
    return CircleAvatar(
      radius: radius,
      backgroundColor: background,
      child: id == null
          ? fallback
          : ClipOval(
              child: Image.network(
                context.read<ApiClient>().resourceUrl(id),
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(child: fallback),
              ),
            ),
    );
  }
}
