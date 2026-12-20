import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class StudioApi {
  StudioApi(this.local, this.cloud);

  final String local;
  final String cloud;
  static const timeout = Duration(minutes: 5);

  Uri _uri(String base, String path) {
    final url = Uri.tryParse(base.trim());
    if (url == null ||
        !['http', 'https'].contains(url.scheme) ||
        url.host.isEmpty) {
      throw Exception('Set a valid server URL in Settings.');
    }
    return url.resolve(path);
  }

  Map<String, dynamic> _json(http.Response response) {
    if (response.statusCode != 200) {
      String message = 'Server returned HTTP ${response.statusCode}.';
      try {
        final body = jsonDecode(response.body);
        if (body is Map && body['error'] is String) {
          message = body['error'] as String;
        }
      } on FormatException {
        // Non-JSON HTTP errors use the status message.
      }
      throw Exception(message);
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await http
        .post(
          _uri(local, path),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(timeout);
    return _json(response);
  }

  Future<String> chat(String message, List<Map<String, String>> history) async {
    final data = await _post('/api/chat', {
      'message': message,
      'history': history,
    });
    return data['reply'] as String;
  }

  Future<Uint8List> paint(String prompt) async {
    final data = await _post('/api/generate-image', {'prompt': prompt});
    return base64Decode(data['image'] as String);
  }

  Future<http.Response> _upload(String path, Uint8List image) async {
    final request = http.MultipartRequest('POST', _uri(cloud, path));
    request.files.add(
      http.MultipartFile.fromBytes('image', image, filename: 'art.png'),
    );
    final stream = await request.send().timeout(const Duration(seconds: 45));
    return http.Response.fromStream(
      stream,
    ).timeout(const Duration(seconds: 45));
  }

  Future<String> resolution(Uint8List image) async {
    final response = await _upload('/get/resolution', image);
    final data = _json(response);
    return '${data['width']} × ${data['height']} px';
  }

  Future<Uint8List> grayscale(Uint8List image) async {
    final response = await _upload('/convert/grayscale', image);
    if (response.statusCode != 200) {
      _json(response);
      throw Exception('Image conversion failed.');
    }
    if (!(response.headers['content-type'] ?? '').startsWith('image/')) {
      throw Exception('Cloud server did not return an image.');
    }
    return response.bodyBytes;
  }
}
