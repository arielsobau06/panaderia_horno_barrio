import os
import pymysql
from pymysql.cursors import DictCursor
from dotenv import load_dotenv

load_dotenv()


def get_connection():
    """Establece conexión con MySQL usando el usuario limitado de la aplicación."""
    return pymysql.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=int(os.getenv("DB_PORT", 3306)),
        user=os.getenv("DB_USER", "panaderia_app"),
        password=os.getenv("DB_PASSWORD", ""),
        database=os.getenv("DB_NAME", "panaderia_horno_barrio"),
        charset="utf8mb4",
        cursorclass=DictCursor,
        autocommit=False,
    )


def ejecutar_consulta(sql: str, params: tuple = ()) -> list[dict]:
    """Ejecuta SELECT parametrizado (sobre vistas o funciones) y devuelve filas."""
    conn = get_connection()
    try:
        with conn.cursor() as cursor:
            cursor.execute(sql, params)
            return cursor.fetchall()
    finally:
        conn.close()


def ejecutar_procedimiento(nombre_sp: str, args: tuple = ()) -> list[dict]:
    """Invoca un procedimiento almacenado de forma parametrizada."""
    conn = get_connection()
    try:
        with conn.cursor() as cursor:
            cursor.callproc(nombre_sp, args)
            resultados = cursor.fetchall()
        conn.commit()
        return resultados
    except pymysql.MySQLError:
        conn.rollback()
        raise
    finally:
        conn.close()