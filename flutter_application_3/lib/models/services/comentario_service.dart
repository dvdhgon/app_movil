import 'dart:convert';
import 'package:http/http.dart' as http;
import '../comentario_model.dart';

class ComentarioService {
  static const String baseUrl = 'http://127.0.0.1:8000';

  // 1. Obtener comentarios de una publicación y cruzarlos con el nombre real del usuario
  Future<List<ComentarioModel>> obtenerComentariosPorBlog(int blogId) async {
    final respuesta = await http
        .get(Uri.parse('$baseUrl/comentarios/blog/$blogId'))
        .timeout(const Duration(seconds: 10));

    if (respuesta.statusCode != 200) {
      throw Exception(_mensajeError(respuesta));
    }

    final List<dynamic> datos = jsonDecode(utf8.decode(respuesta.bodyBytes));

    // Si algún comentario viene sin nom_usr desde FastAPI, traemos la lista de usuarios
    Map<int, String> mapaNombres = {};
    final faltaNombre = datos.any(
      (item) => item['nom_usr'] == null || item['nom_usr'].toString().trim().isEmpty,
    );

    if (faltaNombre) {
      try {
        final resUsuarios = await http
            .get(Uri.parse('$baseUrl/usuarios'))
            .timeout(const Duration(seconds: 10));
        if (resUsuarios.statusCode == 200) {
          final List<dynamic> listaUsuarios =
              jsonDecode(utf8.decode(resUsuarios.bodyBytes));
          for (final u in listaUsuarios) {
            final id = int.tryParse((u['id_usr'] ?? u['id'])?.toString() ?? '');
            final nombre = u['nom_usr']?.toString();
            if (id != null && nombre != null && nombre.isNotEmpty) {
              mapaNombres[id] = nombre;
            }
          }
        }
      } catch (_) {}
    }

    return datos.map((raw) {
      final json = Map<String, dynamic>.from(raw as Map);
      final int usrId = int.tryParse(json['usr_id']?.toString() ?? '0') ?? 0;

      if ((json['nom_usr'] == null || json['nom_usr'].toString().trim().isEmpty) &&
          mapaNombres.containsKey(usrId)) {
        json['nom_usr'] = mapaNombres[usrId];
      }

      return ComentarioModel.fromJson(json);
    }).toList();
  }

  // 2. Publicar un nuevo comentario (user y admin)
  Future<void> agregarComentario(ComentarioModel comentario) async {
    final respuesta = await http
        .post(
          Uri.parse('$baseUrl/comentarios'),
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'comentario': comentario.comentario,
            'usr_id': comentario.usuarioId,
            'blog_id': comentario.blogId,
          }),
        )
        .timeout(const Duration(seconds: 10));

    if (respuesta.statusCode != 201 && respuesta.statusCode != 200) {
      throw Exception(_mensajeError(respuesta));
    }
  }

  // 3. Eliminar comentario (admin borra cualquiera, user solo los suyos)
  Future<void> eliminarComentario(int idComentario, int usrId) async {
    final respuesta = await http
        .delete(
          Uri.parse('$baseUrl/comentarios/$idComentario?usr_id=$usrId'),
          headers: {'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 10));

    if (respuesta.statusCode != 200 && respuesta.statusCode != 204) {
      throw Exception(_mensajeError(respuesta));
    }
  }

  String _mensajeError(http.Response respuesta) {
    try {
      final datos = jsonDecode(utf8.decode(respuesta.bodyBytes));
      if (datos is Map && datos['detail'] != null) {
        return datos['detail'].toString();
      }
    } catch (_) {}
    return 'Error HTTP ${respuesta.statusCode}: ${respuesta.body}';
  }
}