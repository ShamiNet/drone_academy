import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'copyable_email.dart';
import 'safe_image_avatar.dart';

class CompactUserTile extends StatelessWidget {
  const CompactUserTile({
    super.key,
    required this.id,
    required this.name,
    required this.email,
    required this.photoUrl,
    required this.roleLabel,
    required this.roleColor,
    required this.badges,
    required this.onTap,
    required this.onAvatarTap,
    required this.onLongPress,
    this.onPermissions,
    this.isBlocked = false,
  });
  final String id, name, email, photoUrl, roleLabel;
  final Color roleColor;
  final List<Widget> badges;
  final VoidCallback onTap, onAvatarTap, onLongPress;
  final VoidCallback? onPermissions;
  final bool isBlocked;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: onTap,
    onLongPress: onLongPress,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 74,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: onAvatarTap,
                  child: Hero(
                    tag: 'user_avatar_$id',
                    child: Stack(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: roleColor, width: 1.5),
                          ),
                          child: SafeImageAvatar(
                            radius: 23,
                            backgroundColor: Colors.grey.shade800,
                            image: photoUrl.isEmpty
                                ? null
                                : CachedNetworkImageProvider(photoUrl),
                            placeholder: const Icon(
                              Icons.person,
                              color: Colors.white,
                              size: 25,
                            ),
                          ),
                        ),
                        if (isBlocked)
                          const Positioned(
                            right: 0,
                            bottom: 0,
                            child: Icon(
                              Icons.block,
                              size: 16,
                              color: Colors.redAccent,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Tooltip(
                  message: roleLabel,
                  child: Text(
                    roleLabel,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: roleColor,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: name,
                  triggerMode: TooltipTriggerMode.manual,
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      height: 1.25,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                CopyableEmail(
                  email,
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
                if (badges.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Wrap(spacing: 4, runSpacing: 3, children: badges),
                ],
              ],
            ),
          ),
          if (onPermissions != null)
            IconButton(
              tooltip: 'صلاحيات المستخدم',
              onPressed: onPermissions,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              icon: const Icon(
                Icons.admin_panel_settings_outlined,
                color: Color(0xFFFF9800),
                size: 19,
              ),
            ),
        ],
      ),
    ),
  );
}
