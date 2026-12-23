import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import '../app/settings.dart';
import '../onyx/onyx_branch.dart';
import '../onyx/onyx_uploader.dart';
import '../sync/github_remote.dart';

File onyxCache(Directory dataDir) => File('${dataDir.path}/onyx_upload.json');

/// Null when this device does not send notebooks.
OnyxUploader? onyxUploader(Directory dataDir, Settings s, String? token, {bool Function()? cancelled}) {
  final folder = s.onyxDir;
  if (folder == null || !s.configured || token == null || token.isEmpty) return null;
  return OnyxUploader(
    folder: Directory(folder),
    cache: onyxCache(dataDir),
    cancelled: cancelled,
    branch: GithubOnyxBranch(GithubRemote(
      owner: s.owner,
      repo: s.repo,
      branch: s.branch,
      token: token,
      timeout: const Duration(minutes: 5),
    )),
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
