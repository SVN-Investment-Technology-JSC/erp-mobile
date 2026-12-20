import 'package:flutter/material.dart';
import '../../../data/models/social_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

class SocialUserAvatar extends StatelessWidget {
  final SocialUserRef user;
  final double radius;

  const SocialUserAvatar({
    super.key,
    required this.user,
    this.radius = 20,
  });

  static String resolveAvatarUrl(SocialUserRef user) {
    final base = AuthProvider.authBaseUrl;
    if (user.avatarUrl != null && user.avatarUrl!.isNotEmpty) {
      if (user.avatarUrl!.startsWith('http://') || user.avatarUrl!.startsWith('https://')) {
        return user.avatarUrl!;
      }
      final clean = user.avatarUrl!.startsWith('/') ? user.avatarUrl! : '/${user.avatarUrl!}';
      return '$base$clean';
    }
    if (user.id.isNotEmpty) {
      return '$base/api/platform/v1/users/${Uri.encodeComponent(user.id)}/avatar';
    }
    return '';
  }

  static Map<String, String> authHeaders() {
    final cookies = AuthProvider.instance?.cookies;
    if (cookies != null && cookies.isNotEmpty) {
      return {'cookie': cookies};
    }
    return const {};
  }

  String _resolveAvatarUrl() => resolveAvatarUrl(user);

  Map<String, String> _getHeaders() => authHeaders();

  Color _getBgColor(String name) {
    if (name.isEmpty) return WebPalette.warning500;
    final hash = name.codeUnits.fold(0, (prev, elem) => prev + elem);
    const colors = [
      WebPalette.warning500,
      WebPalette.info400X3b82f6,
      WebPalette.success500X10b981,
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
      WebPalette.info600X06b6d4,
    ];
    return colors[hash % colors.length];
  }

  String _getInitials(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'U';
    final parts = clean.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return clean.substring(0, clean.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final avatarUrl = _resolveAvatarUrl();
    final initials = _getInitials(user.name);
    final bgColor = _getBgColor(user.name);

    if (avatarUrl.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bgColor,
        child: Text(
          initials,
          style: TextStyle(
            color: Colors.white,
            fontSize: radius * 0.75,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }

    return ClipOval(
      child: Image.network(
        avatarUrl,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        headers: _getHeaders(),
        errorBuilder: (context, error, stackTrace) {
          return Container(
            width: radius * 2,
            height: radius * 2,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: radius * 0.75,
                fontWeight: FontWeight.bold,
              ),
            ),
          );
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            width: radius * 2,
            height: radius * 2,
            color: WebPalette.neutral100,
            alignment: Alignment.center,
            child: SizedBox(
              width: radius,
              height: radius,
              child: const CircularProgressIndicator(strokeWidth: 1.5),
            ),
          );
        },
      ),
    );
  }
}

