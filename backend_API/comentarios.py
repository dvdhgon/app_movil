from database import obtener_sesion
from fastapi import APIRouter, Body, Depends, Header, HTTPException, Query
from models import Blog, Comentario, Usuario
from pydantic import BaseModel
from schemas import ComentarioCrear, ComentarioRespuesta
from sqlalchemy import select
from sqlalchemy.orm import Session

# APIRouter permite modularizar los endpoints en este archivo y conectarlos en main.py
router = APIRouter(tags=["Comentarios"])


class EliminarComentarioBody(BaseModel):
    usr_id: int | None = None


def es_administrador(tip_usu) -> bool:
    """
    PARTE CRÍTICA 1: Homologación de roles con tu main.py.
    En tu función rol_a_bd(), tanto '1', 'admin' como 'administrador' equivalen a admin.
    """
    if tip_usu is None:
        return False
    return str(tip_usu).strip().lower() in ("1", "admin", "administrador")


def formatear_comentario(comentario: Comentario, usuario: Usuario | None) -> dict:
    """
    Une los datos de la tabla Comentario con el nombre y rol del Usuario
    para que Flutter muestre quién escribió el comentario sin hacer peticiones extra.
    """
    return {
        "id_com": comentario.id_com,
        "comentario": comentario.comentario,
        "fecha": getattr(comentario, "fecha", None),
        "estatus": comentario.estatus,
        "usr_id": comentario.usr_id,
        "blog_id": comentario.blog_id,
        "nom_usr": usuario.nom_usr if usuario else f"Usuario #{comentario.usr_id}",
        "tip_usu": str(usuario.tip_usu) if usuario else "user",
    }


# 1. LISTAR COMENTARIOS (Soporta tanto /comentarios?blog_id=1 como /comentarios/blog/1 y /blogs/1/comentarios)
@router.get("/comentarios", response_model=list[ComentarioRespuesta])
def listar_comentarios(
    blog_id: int | None = Query(default=None),
    db: Session = Depends(obtener_sesion),
):
    consulta = (
        select(Comentario, Usuario)
        .outerjoin(Usuario, Comentario.usr_id == Usuario.id_usr)
        .where(Comentario.estatus == 1)
    )
    if blog_id is not None:
        consulta = consulta.where(Comentario.blog_id == blog_id)

    consulta = consulta.order_by(Comentario.id_com.desc())
    filas = db.execute(consulta).all()
    return [formatear_comentario(com, usr) for com, usr in filas]


@router.get("/comentarios/blog/{blog_id}", response_model=list[ComentarioRespuesta])
@router.get("/blog/{blog_id}/comentarios", response_model=list[ComentarioRespuesta])
@router.get("/blogs/{blog_id}/comentarios", response_model=list[ComentarioRespuesta])
def listar_comentarios_por_blog(
    blog_id: int,
    db: Session = Depends(obtener_sesion),
):
    if db.get(Blog, blog_id) is None:
        raise HTTPException(status_code=404, detail="Publicación no encontrada")

    # PARTE CRÍTICA 2: outerjoin trae el comentario junto con su autor (Usuario)
    # en una sola consulta SQL, filtrando solo los activos (estatus == 1).
    consulta = (
        select(Comentario, Usuario)
        .outerjoin(Usuario, Comentario.usr_id == Usuario.id_usr)
        .where(Comentario.blog_id == blog_id, Comentario.estatus == 1)
        .order_by(Comentario.id_com.desc())
    )
    filas = db.execute(consulta).all()
    return [formatear_comentario(com, usr) for com, usr in filas]


# 2. CREAR COMENTARIO (Disponible tanto para user como para admin)
@router.post("/comentarios", response_model=ComentarioRespuesta, status_code=201)
def crear_comentario(
    datos: ComentarioCrear,
    db: Session = Depends(obtener_sesion),
):
    texto_limpio = datos.comentario.strip()
    if not texto_limpio:
        raise HTTPException(status_code=422, detail="El comentario no puede estar vacío")

    usuario = db.get(Usuario, datos.usr_id)
    if usuario is None:
        raise HTTPException(status_code=404, detail="Usuario no encontrado")

    if db.get(Blog, datos.blog_id) is None:
        raise HTTPException(status_code=404, detail="Publicación no encontrada")

    nuevo = Comentario(
        comentario=texto_limpio,
        usr_id=datos.usr_id,
        blog_id=datos.blog_id,
        estatus=1,
    )
    db.add(nuevo)
    db.commit()
    db.refresh(nuevo)

    return formatear_comentario(nuevo, usuario)


# 3. ELIMINAR COMENTARIO (Solo el admin o el dueño del comentario)
@router.delete("/comentarios/{id_com}")
def eliminar_comentario(
    id_com: int,
    usr_id: int | None = Query(default=None),
    x_user_id: int | None = Header(default=None),
    datos: EliminarComentarioBody | None = Body(default=None),
    db: Session = Depends(obtener_sesion),
):
    """
    PARTE CRÍTICA 3: Flexibilidad al recibir usr_id y control de permisos (RBAC).
    Acepta el ID del usuario por Query (?usr_id=5), Header (X-User-Id) o Body JSON,
    evitando errores 422 sin importar cómo lo mande Flutter.
    """
    usuario_solicitante_id = usr_id or x_user_id or (datos.usr_id if datos else None)
    if usuario_solicitante_id is None:
        raise HTTPException(
            status_code=400,
            detail="Debes enviar el usr_id del usuario que solicita eliminar",
        )

    comentario = db.get(Comentario, id_com)
    if comentario is None:
        raise HTTPException(status_code=404, detail="Comentario no encontrado")

    usuario_solicitante = db.get(Usuario, usuario_solicitante_id)
    if usuario_solicitante is None:
        raise HTTPException(status_code=404, detail="Usuario no encontrado")

    # Validación de permisos: pasa solo si es administrador O si es el autor original
    tiene_permiso_admin = es_administrador(usuario_solicitante.tip_usu)
    es_autor_del_comentario = comentario.usr_id == usuario_solicitante.id_usr

    if not (tiene_permiso_admin or es_autor_del_comentario):
        raise HTTPException(
            status_code=403,
            detail="No tienes permisos para eliminar este comentario",
        )

    db.delete(comentario)
    db.commit()
    return {"mensaje": "Comentario eliminado correctamente", "id_com": id_com}