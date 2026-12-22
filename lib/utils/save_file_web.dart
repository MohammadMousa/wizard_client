import 'package:web/web.dart' as web;

/// Web: the browser saves [content] as a file called [name].
Future<void> saveTextFile(String name, String content,
    {String mimeType = 'application/json'}) async {
  final url =
      'data:$mimeType;charset=utf-8,${Uri.encodeComponent(content)}';
  final link = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = name;
  web.document.body?.append(link);
  link.click();
  link.remove();
}

