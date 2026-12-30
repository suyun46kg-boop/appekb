import 'package:flutter/material.dart';

import '/services/listing_video.dart';

/// Значок ▶ поверх кадра из видео.
class EkbPlayBadge extends StatelessWidget {
  const EkbPlayBadge({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0x80000000),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: size * 0.65,
          ),
        ),
      ),
    );
  }
}

/// Картинка карточки; если обложка — кадр из видео, поверх неё значок ▶.
class EkbVideoCover extends StatelessWidget {
  const EkbVideoCover({
    super.key,
    required this.imageUrl,
    required this.child,
    this.badgeSize = 40,
  });

  final String? imageUrl;
  final Widget child;
  final double badgeSize;

  @override
  Widget build(BuildContext context) {
    if (!isListingVideoPoster(imageUrl)) return child;
    return Stack(
      fit: StackFit.expand,
      children: [child, EkbPlayBadge(size: badgeSize)],
    );
  }
}
