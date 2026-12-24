import 'package:flutter/services.dart';

const _channel = MethodChannel('easynote/onyx');

/// The rows of the Notes app, folders included, with the names it gives them.
/// Null on a device without this app.
Future<List<Map<String, Object?>>?> onyxNoteRows() async =>
    (await _channel.invokeListMethod<Map<Object?, Object?>>('notes'))?.map((r) => r.cast<String, Object?>()).toList();
