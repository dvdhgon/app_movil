class ComentarioModel {
  final int id;
  final String comentario;
  final String fecha;
  final int estatus;
  final int usuarioId;
  final int blogId;
  final String autor;

  ComentarioModel({
    required this.id,
    required this.comentario,
    required this.fecha,
    required this.estatus,
    required this.usuarioId,
    required this.blogId,
    required this.autor,
  });

  factory ComentarioModel.fromJson(Map<String, dynamic> json) {
    final int usrId = int.tryParse(json['usr_id']?.toString() ?? '0') ?? 0;

    // Toma el nombre real del usuario desde FastAPI (nom_usr)
    final String nombreReal = (json['nom_usr'] ??
            json['autor'] ??
            (json['usuario'] is Map ? json['usuario']['nom_usr'] : null) ??
            'Usuario #$usrId')
        .toString();

    return ComentarioModel(
      id: int.tryParse((json['id_com'] ?? json['id'])?.toString() ?? '0') ?? 0,
      comentario: json['comentario']?.toString() ?? '',
      fecha: json['fecha']?.toString() ?? '',
      estatus: int.tryParse(json['estatus']?.toString() ?? '1') ?? 1,
      usuarioId: usrId,
      blogId: int.tryParse(json['blog_id']?.toString() ?? '0') ?? 0,
      autor: nombreReal,
    );
  }
}