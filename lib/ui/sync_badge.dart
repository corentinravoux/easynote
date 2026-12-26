import 'dart:async';

import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../look/look.dart';
import 'parts.dart';

/// Tapping the state syncs, or opens Settings when only they can help.
bool needsSettings(SyncStatus s) => s.phase == SyncPhase.authError || s.phase == SyncPhase.localOnly;

/// Whether it must be seen on a phone, where the state is in the menu.
bool worthSaying(SyncStatus s) => switch (s.phase) {
      SyncPhase.pending || SyncPhase.offline || SyncPhase.authError || SyncPhase.error => true,
      SyncPhase.synced => s.message != null,
      _ => false,
    };

String _ago(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes == 1) return 'a minute ago';
  if (d.inHours < 1) return '${d.inMinutes} minutes ago';
  if (d.inHours == 1) return 'an hour ago';
  if (d.inDays < 1) return '${d.inHours} hours ago';
  return d.inDays == 1 ? 'a day ago' : '${d.inDays} days ago';
}

String _clock(DateTime t) => 'at ${t.hour}:${'${t.minute}'.padLeft(2, '0')}';

/// The state of the sync in a few words. With [still], the hour instead of a time that goes on.
String syncWords(SyncStatus s, {bool still = false}) => switch (s.phase) {
      SyncPhase.localOnly => 'Local only',
      SyncPhase.idle => 'Not synced yet',
      SyncPhase.syncing => 'Syncing',
      SyncPhase.synced => s.message ?? 'Synced ${still ? _clock(s.at) : _ago(s.at)}',
      SyncPhase.pending => '${s.pending} unsynced',
      SyncPhase.offline => s.pending > 0 ? 'Offline, ${s.pending} unsynced' : 'Offline',
      SyncPhase.authError => 'Token refused',
      SyncPhase.error => switch (s.message) {
          final m? when m.isNotEmpty => m[0].toUpperCase() + m.substring(1), // onelook: ok, first letter only
          _ => 'Sync failed',
        },
    };

class SyncBadge extends StatefulWidget {
  final SyncStatus status;
  final VoidCallback onSync;
  final VoidCallback onSettings;

  /// Also what to do about it, on as many lines as it needs.
  final bool full;

  const SyncBadge(
      {super.key, required this.status, required this.onSync, required this.onSettings, this.full = false});

  @override
  State<SyncBadge> createState() => _SyncBadgeState();
}

class _SyncBadgeState extends State<SyncBadge> {
  /// "a minute ago" becomes "2 minutes ago".
  late final _clock = Timer.periodic(const Duration(minutes: 1), (_) {
    if (mounted && widget.status.phase == SyncPhase.synced && !context.look.isFlat) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.status, look = context.look;
    final bad = s.phase == SyncPhase.authError || s.phase == SyncPhase.error;
    final words = syncWords(s, still: look.isFlat);
    final help = switch (s.phase) {
      SyncPhase.authError => 'GitHub refused the token. Update it in Settings.',
      SyncPhase.localOnly => 'Add a GitHub repo in Settings to sync.',
      _ => s.message ?? 'Sync now',
    };
    final text = widget.full && s.phase == SyncPhase.authError ? help : words;
    final small = context.words.bodySmall!;
    return Tooltip(
      message: help,
      child: Semantics(
        button: true,
        child: Press(
          grow: LookSpace.s,
          onTap: s.phase == SyncPhase.syncing ? null : (needsSettings(s) ? widget.onSettings : widget.onSync),
          child: Container(
            constraints: BoxConstraints(minHeight: context.lookTouch ? 48 : LookSize.controlSmall),
            padding: const EdgeInsets.symmetric(vertical: LookSpace.xs),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              heightFactor: 1,
              child: bad
                  ? Said(text, bad: true, style: small)
                  : Text(text,
                      maxLines: widget.full ? null : 3,
                      overflow: widget.full ? null : TextOverflow.ellipsis,
                      style: s.message == null ? small : small.copyWith(color: look.ink)),
            ),
          ),
        ),
      ),
    );
  }
}
