import 'dart:convert';

import 'package:share_plus/share_plus.dart';

/// Phone: opens the share sheet with [content] as a file called [name], so
/// the customer can save it to Files or Drive, or send it.
Future<void> saveTextFile(String name, String content,
    {String mimeType = 'application/json'}) async {
  await SharePlus.instance.share(ShareParams(files: [
    XFile.fromData(utf8.encode(content), mimeType: mimeType, name: name)
  ], fileNameOverrides: [
    name
  ]));
}
