import 'package:flutter/material.dart';

import '../app/controller.dart';
import 'theme.dart';

/// Sync state in a few words; tapping it syncs, or opens Settings when the
/// token was refused.
class SyncBadge extends StatelessWidget {
  final SyncStatus status;
  final VoidCallback onSync;
  final VoidCallback onSettings;
  final bool compact;

  /// Colour of the text and icon, for the ground it sits on.
  final Color? on;

  const SyncBadge({
    super.key,
    required this.status,
    required this.onSync,
    required this.onSettings,
    this.compact = false,
    this.on,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = this.on ?? p.onRail;
    final quiet = this.on ?? p.railMuted;
    final n = status.pending;
    final (IconData icon, String label, Color color, bool strong) = switch (status.phase) {
      SyncPhase.localOnly => (Icons.cloud_off_outlined, 'Local only', quiet, false),
      SyncPhase.idle => (Icons.cloud_outlined, 'Not synced yet', quiet, false),
      SyncPhase.syncing => (Icons.sync, 'Syncing', quiet, false),
      SyncPhase.synced => (Icons.cloud_done_outlined, status.message ?? 'Synced', status.message == null ? quiet : on, status.message != null),
      SyncPhase.pending => (Icons.cloud_upload_outlined, '$n unsynced', on, false),
      SyncPhase.offline => (Icons.cloud_off_outlined, n > 0 ? 'Offline, $n unsynced' : 'Offline', on, false),
      SyncPhase.authError => (Icons.key_off_outlined, 'Token refused', on, true),
      SyncPhase.error => (Icons.error_outline, status.message ?? 'Sync failed', on, true),
    };
    final tooltip = switch (status.phase) {
      SyncPhase.authError => 'GitHub refused the token. Update it in Settings.',
      SyncPhase.localOnly => 'Add a GitHub repo in Settings to sync.',
      _ => status.message ?? 'Sync now',
    };
    final onTap = status.phase == SyncPhase.authError || status.phase == SyncPhase.localOnly
        ? onSettings
        : onSync;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(corner),
        onTap: status.phase == SyncPhase.syncing ? null : onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: context.touch ? 48 : 0, minWidth: context.touch ? 48 : 0),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 20, color: color),
            if (!compact) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(fontSize: 14, color: color, fontWeight: strong ? FontWeight.w700 : FontWeight.w400)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
