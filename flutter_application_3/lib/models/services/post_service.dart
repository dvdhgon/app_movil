import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../post_model.dart';

class PostService {
  static const String baseUrl = 'http://127.0.0.1:8000';

  Future<List<PostModel>> obtenerPosts() async {
    final respuesta = await http.get(
      Uri.parse('$baseUrl/blog'),
    );

    if (respuesta.statusCode != 200) {
      throw Exception('Error al consultar publicaciones');
    }

    final List<dynamic> datos = jsonDecode(respuesta.body);

    return datos
        .map(
          (json) => PostModel.fromJson(
            json as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  Future<bool> agregarPost({
    required String titulo,
    required String descripcion,
    Uint8List? imagenBytes,
    String? nombreImagen,
    String? tags,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/blog');
      final request = http.MultipartRequest('POST', uri);

      request.fields['titulo'] = titulo;
      request.fields['descripcion'] = descripcion;

      if (tags != null && tags.isNotEmpty) {
        request.fields['tags'] = tags;
      }

      if (imagenBytes != null && imagenBytes.isNotEmpty) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'imagen',
            imagenBytes,
            filename: (nombreImagen != null && nombreImagen.isNotEmpty)
                ? nombreImagen
                : 'imagen.jpg',
          ),
        );
      }

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 201 || response.statusCode == 200) {
        return true;
      } else {
        throw Exception(
          'Error al agregar publicación (${response.statusCode}): ${response.body}',
        );
      }
    } catch (e) {
      throw Exception('Error en la petición: $e');
    }
  }
}