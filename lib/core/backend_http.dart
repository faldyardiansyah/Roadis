import 'package:http/http.dart' as http;

import 'api_config.dart';

Future<http.Response> requestBackend(
  String method,
  Uri uri, {
  Map<String, String>? headers,
  String? body,
}) async {
  final baseUri = Uri.parse(ApiConfig.baseUrl);
  if (uri.scheme != baseUri.scheme ||
      uri.host != baseUri.host ||
      uri.port != baseUri.port ||
      uri.authority.contains('@')) {
    throw StateError('Tujuan request tidak sesuai dengan API_BASE_URL.');
  }

  // Keep credentials and session headers on the configured Backend origin.
  final request = http.Request(method, uri)..followRedirects = false;
  if (headers != null) request.headers.addAll(headers);
  if (body != null) request.body = body;

  final client = http.Client();
  try {
    return await http.Response.fromStream(await client.send(request));
  } finally {
    client.close();
  }
}
