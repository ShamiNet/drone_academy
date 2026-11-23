import 'package:flutter/material.dart';

/// Paints an image over a placeholder, retaining it if decoding fails.
class SafeImageAvatar extends StatelessWidget {
  const SafeImageAvatar({
    super.key,
    this.radius = 20,
    this.backgroundColor,
    required this.image,
    required this.placeholder,
  });

  final double radius;
  final Color? backgroundColor;
  final ImageProvider? image;
  final Widget placeholder;

  @override
  Widget build(BuildContext context) {
    final provider = image;
    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      child: provider == null
          ? placeholder
          : ClipOval(
              child: Image(
                image: provider,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
            ),
    );
  }
}
