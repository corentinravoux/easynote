import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:onyx_notes/onyx_notes.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import '../app/settings.dart';
import '../onyx/onyx_branch.dart';
import '../onyx/onyx_notes.dart';
import '../onyx/onyx_uploader.dart';
import '../sync/github_remote.dart';

File onyxCache(Directory dataDir) => File('${dataDir.path}/onyx_upload.json');

/// Null when no repository is set for the notebooks. Uploads are long, hence
/// the timeout.
OnyxBranch? onyxBranch(Settings s, String? token) {
  if (!s.configured || s.notebooksRepo.isEmpty || token == null || token.isEmpty) return null;
  return GithubOnyxBranch(GithubRemote(
    owner: s.owner,
    repo: s.notebooksRepo,
    branch: 'main',
    token: token,
    timeout: const Duration(minutes: 5),
  ));
}

/// The notebooks of the Onyx Notes app, null on a device without it.
Future<List<OnyxNotebook>?> onyxNotebooks() async {
  try {
    final rows = await onyxNoteRows();
    return rows == null ? null : notebooksFrom(rows);
  } on PlatformException {
    return null;
  }
}

/// Null when this device does not send notebooks.
OnyxUploader? onyxUploader(Directory dataDir, Settings s, String? token, {bool Function()? cancelled}) {
  final branch = onyxBranch(s, token);
  if (!s.sendNotebooks || branch == null) return null;
  return OnyxUploader(
    notebooks: onyxNotebooks,
    strokes: Directory(onyxNotesDir),
    cache: onyxCache(dataDir),
    cancelled: cancelled,
    branch: branch,
  );
}

const _job = 'send-notebooks';

/// Runs without the app being open. Only sends notebooks: the notes are
/// synced by the app alone, so two syncs never run at once.
@pragma('vm:entry-point')
void onyxDispatcher() {
  Workmanager().executeTask((_, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    final dataDir = await getApplicationSupportDirectory();
    final settings = await Settings.load(File('${dataDir.path}/settings.json'));
    await onyxUploader(dataDir, settings, await SecureTokenStore().read())?.run();
    return true;
  });
}

/// Every hour with a connection, or not at all.
Future<void> scheduleOnyxJob(bool on) async {
  if (!Platform.isAndroid) return;
  await FileAccess._channel.invokeMethod('wake', on);
  final w = Workmanager();
  await w.initialize(onyxDispatcher);
  if (on) {
    await w.registerPeriodicTask(_job, _job,
        frequency: const Duration(hours: 1),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
  } else {
    await w.cancelByUniqueName(_job);
  }
}

/// Android's permission to read the folder of another app.
class FileAccess {
  static const _channel = MethodChannel('easynote/files');
  const FileAccess();
  Future<bool> granted() async => await _channel.invokeMethod<bool>('granted') ?? false;

  /// Opens the system page where the user gives it.
  Future<void> request() => _channel.invokeMethod('request');
}
