import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class SeccionComentarios extends StatefulWidget {
  final int blogId;
  final String baseUrl;

  const SeccionComentarios({
    super.key,
    required this.blogId,
    this.baseUrl = 'http://127.0.0.1:8000',
  });

  @override
  State<SeccionComentarios> createState() => _SeccionComentariosState();
}

class _SeccionComentariosState extends State<SeccionComentarios> {
  static const Color colorVino = Color(0xFF722F37);

  final TextEditingController _comentarioCtrl = TextEditingController();
  List<dynamic> _comentarios = [];
  bool _cargando = true;
  bool _enviando = false;

  int? _usuarioActualId;
  String _tipUsuActual = 'user';

  @override
  void initState() {
    super.initState();
    _inicializar();
  }

  @override
  void dispose() {
    _comentarioCtrl.dispose();
    super.dispose();
  }

  Future<void> _inicializar() async {
    await _cargarSesionUsuario();
    await _cargarComentarios();
  }

  // Lee el usuario logueado desde SharedPreferences ('usuario_sesion')
  Future<void> _cargarSesionUsuario() async {
    final prefs = await SharedPreferences.getInstance();
    final sesion = prefs.getString('usuario_sesion');
    if (sesion != null) {
      final data = Map<String, dynamic>.from(jsonDecode(sesion));
      if (mounted) {
        setState(() {
          _usuarioActualId = int.tryParse(data['id_usr']?.toString() ?? '');
          _tipUsuActual = data['tip_usu']?.toString() ?? 'user';
        });
      }
    }
  }

  bool get _esAdmin {
    final val = _tipUsuActual.trim().toLowerCase();
    return val == '1' || val == 'admin' || val == 'administrador';
  }

  bool _puedeEliminar(int autorId) {
    if (_usuarioActualId == null) return false;
    return _esAdmin || autorId == _usuarioActualId;
  }

  Future<void> _cargarComentarios() async {
    setState(() => _cargando = true);
    try {
      final url = Uri.parse('${widget.baseUrl}/comentarios/blog/${widget.blogId}');
      final res = await http.get(url);

      if (res.statusCode == 200 && mounted) {
        setState(() {
          _comentarios = jsonDecode(utf8.decode(res.bodyBytes));
        });
      }
    } catch (e) {
      _notificar('Error de conexión al cargar comentarios');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _publicarComentario() async {
    final texto = _comentarioCtrl.text.trim();
    if (texto.isEmpty || _enviando) return;

    if (_usuarioActualId == null) {
      _notificar('No se detectó sesión activa. Vuelve a iniciar sesión.');
      return;
    }

    setState(() => _enviando = true);

    try {
      final url = Uri.parse('${widget.baseUrl}/comentarios');
      final res = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'comentario': texto,
          'usr_id': _usuarioActualId,
          'blog_id': widget.blogId,
        }),
      );

      if (res.statusCode == 201) {
        _comentarioCtrl.clear();
        await _cargarComentarios();
        _notificar('Comentario publicado');
      } else {
        final body = jsonDecode(utf8.decode(res.bodyBytes));
        _notificar(body['detail']?.toString() ?? 'No se pudo publicar');
      }
    } catch (e) {
      _notificar('Error de red: el comentario no se guardó');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _eliminarComentario(int idCom) async {
    if (_usuarioActualId == null) return;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar comentario'),
        content: const Text('¿Seguro que deseas eliminar este comentario?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colorVino),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      final url = Uri.parse(
        '${widget.baseUrl}/comentarios/$idCom?usr_id=$_usuarioActualId',
      );
      final res = await http.delete(url);

      if (res.statusCode == 200) {
        setState(() {
          _comentarios.removeWhere((c) => c['id_com'] == idCom);
        });
        _notificar('Comentario eliminado');
      } else {
        final body = jsonDecode(utf8.decode(res.bodyBytes));
        _notificar(body['detail']?.toString() ?? 'No tienes permiso para eliminar');
      }
    } catch (e) {
      _notificar('Error de red al eliminar');
    }
  }

  void _notificar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Text(
          'Comentarios (${_comentarios.length})',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: colorVino,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _comentarioCtrl,
                enabled: !_enviando,
                decoration: const InputDecoration(
                  hintText: 'Escribe un comentario...',
                  border: OutlineInputBorder(),
                ),
                maxLines: null,
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _enviando ? null : _publicarComentario,
              icon: _enviando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send, color: colorVino),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_cargando)
          const Center(child: CircularProgressIndicator(color: colorVino))
        else if (_comentarios.isEmpty)
          const Text('Aún no hay comentarios. ¡Sé el primero en comentar!')
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _comentarios.length,
            itemBuilder: (context, index) {
              final com = _comentarios[index];
              final int idCom = com['id_com'];
              final int autorId = com['usr_id'];
              final String nombreAutor = com['nom_usr'] ?? 'Usuario #$autorId';
              final String texto = com['comentario'] ?? '';

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    nombreAutor,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(texto),
                  ),
                  trailing: _puedeEliminar(autorId)
                      ? IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () => _eliminarComentario(idCom),
                        )
                      : null,
                ),
              );
            },
          ),
      ],
    );
  }
}