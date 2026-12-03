import 'dart:io';

Future<void> main(List<String> arguments) async {
  final root = Directory('build/web').absolute;
  if (!await root.exists()) {
    throw StateError('build/web is missing; run flutter build web first');
  }
  final port = arguments.isEmpty ? 18080 : int.parse(arguments.single);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('Serving ${root.path} on http://127.0.0.1:${server.port}');
  await for (final request in server) {
    await _serve(root, request);
  }
}

Future<void> _serve(Directory root, HttpRequest request) async {
  if (request.method != 'GET' && request.method != 'HEAD') {
    request.response.statusCode = HttpStatus.methodNotAllowed;
    await request.response.close();
    return;
  }
  final relativePath = Uri.decodeComponent(request.uri.path);
  final filePath =
      relativePath == '/'
          ? '${root.path}${Platform.pathSeparator}index.html'
          : '${root.path}$relativePath';
  final file = File(filePath).absolute;
  if (!file.path.startsWith('${root.path}${Platform.pathSeparator}')) {
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
    return;
  }
  if (!await file.exists()) {
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
    return;
  }
  request.response.headers
    ..set(HttpHeaders.contentTypeHeader, _contentType(file.path))
    ..set('Cross-Origin-Opener-Policy', 'same-origin')
    ..set('Cross-Origin-Embedder-Policy', 'require-corp')
    ..set('X-Content-Type-Options', 'nosniff')
    ..set(HttpHeaders.cacheControlHeader, 'no-store');
  if (request.method == 'HEAD') {
    await request.response.close();
    return;
  }
  await request.response.addStream(file.openRead());
  await request.response.close();
}

String _contentType(String path) {
  return switch (path.split('.').last) {
    'wasm' => 'application/wasm',
    'js' || 'mjs' => 'text/javascript; charset=utf-8',
    'json' => 'application/json; charset=utf-8',
    'html' => 'text/html; charset=utf-8',
    'css' => 'text/css; charset=utf-8',
    'svg' => 'image/svg+xml',
    'png' => 'image/png',
    'ico' => 'image/x-icon',
    'woff' || 'woff2' => 'font/woff2',
    _ => 'application/octet-stream',
  };
}
