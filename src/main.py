from datetime import datetime
import pymysql
from db import ejecutar_consulta, ejecutar_procedimiento


def limpiar_error_mysql(err: pymysql.MySQLError) -> str:
    """Extrae un mensaje legible de los errores SIGNAL SQLSTATE o de integridad."""
    codigo = err.args[0] if err.args else 0
    mensaje = err.args[1] if len(err.args) > 1 else str(err)
    if codigo == 1062:
        return "Ya existe un registro con ese nombre o identificador único."
    if codigo == 1452:
        return "Referencia inválida: el registro relacionado (categoría, producto o venta) no existe."
    if codigo == 1142:
        return "Permiso denegado por la base de datos para esta operación."
    return mensaje


def input_entero(mensaje: str) -> int | None:
    try:
        return int(input(mensaje).strip())
    except ValueError:
        print("  [!] Error: Debes ingresar un número entero válido.")
        return None


def input_decimal(mensaje: str) -> float | None:
    try:
        return float(input(mensaje).strip())
    except ValueError:
        print("  [!] Error: Debes ingresar un número decimal válido.")
        return None


def menu_catalogo():
    while True:
        print("\n--- GESTIÓN DE CATÁLOGO ---")
        print("1. Listar categorías")
        print("2. Crear categoría")
        print("3. Editar / Desactivar categoría")
        print("4. Listar productos y existencias (Vista)")
        print("5. Crear producto")
        print("6. Editar / Desactivar producto")
        print("0. Volver al menú principal")
        op = input("Seleccione una opción: ").strip()

        try:
            if op == "1":
                filas = ejecutar_consulta(
                    "SELECT id_categoria, nombre, activa FROM categorias ORDER BY id_categoria"
                )
                print("\nID  | Categoría                 | Estado")
                print("-" * 45)
                for f in filas:
                    est = "Activa" if f["activa"] else "Desactivada"
                    print(f"{f['id_categoria']:<3} | {f['nombre']:<25} | {est}")

            elif op == "2":
                nombre = input("Nombre de la nueva categoría: ").strip()
                res = ejecutar_procedimiento("sp_crear_categoria", (nombre,))
                print(f"  [OK] Categoría creada con ID: {res[0]['id_categoria']}")

            elif op == "3":
                id_cat = input_entero("ID de la categoría a modificar: ")
                if id_cat is None:
                    continue
                nombre = input("Nuevo nombre: ").strip()
                act = input("¿Activa? (s/n): ").strip().lower()
                if act not in ("s", "n"):
                    print("  [!] Respuesta inválida. Use 's' o 'n'.")
                    continue
                ejecutar_procedimiento("sp_actualizar_categoria", (id_cat, nombre, act == "s"))
                print("  [OK] Categoría actualizada correctamente.")

            elif op == "4":
                filas = ejecutar_consulta(
                    "SELECT * FROM vw_existencias_productos ORDER BY id_producto"
                )
                print("\nID  | Producto                       | Categoría            | Precio   | Stock | Estado")
                print("-" * 88)
                for f in filas:
                    print(
                        f"{f['id_producto']:<3} | {f['producto']:<30} | {f['categoria']:<20} | "
                        f"${f['precio_vigente']:>7.2f} | {f['existencias']:>5} | {f['estatus_catalogo']}"
                    )

            elif op == "5":
                id_cat = input_entero("ID de categoría: ")
                if id_cat is None:
                    continue
                nombre = input("Nombre del producto: ").strip()
                desc = input("Descripción breve: ").strip()
                precio = input_decimal("Precio vigente ($): ")
                if precio is None:
                    continue
                res = ejecutar_procedimiento("sp_crear_producto", (id_cat, nombre, desc, precio))
                print(f"  [OK] Producto registrado con ID: {res[0]['id_producto']}")

            elif op == "6":
                id_prod = input_entero("ID del producto a modificar: ")
                if id_prod is None:
                    continue
                id_cat = input_entero("ID de categoría: ")
                if id_cat is None:
                    continue
                nombre = input("Nuevo nombre: ").strip()
                desc = input("Nueva descripción: ").strip()
                precio = input_decimal("Nuevo precio vigente ($): ")
                if precio is None:
                    continue
                disp = input("¿Disponible para producción y venta? (s/n): ").strip().lower()
                if disp not in ("s", "n"):
                    print("  [!] Respuesta inválida. Use 's' o 'n'.")
                    continue
                ejecutar_procedimiento(
                    "sp_actualizar_producto",
                    (id_prod, id_cat, nombre, desc, precio, disp == "s"),
                )
                print("  [OK] Producto actualizado correctamente.")

            elif op == "0":
                break
            else:
                print("  [!] Opción no válida.")
        except pymysql.MySQLError as e:
            print(f"  [ERROR] {limpiar_error_mysql(e)}")


def menu_produccion():
    while True:
        print("\n--- PRODUCCIÓN Y EXISTENCIAS ---")
        print("1. Registrar tanda de producción")
        print("2. Consultar historial de tandas")
        print("3. Consultar existencias actuales (Vista)")
        print("0. Volver al menú principal")
        op = input("Seleccione una opción: ").strip()

        try:
            if op == "1":
                id_prod = input_entero("ID del producto horneado: ")
                if id_prod is None:
                    continue
                cant = input_entero("Cantidad producida: ")
                if cant is None:
                    continue
                ejecutar_procedimiento("sp_registrar_tanda", (id_prod, cant, None))
                print("  [OK] Tanda registrada y existencias actualizadas automáticamente.")

            elif op == "2":
                filas = ejecutar_consulta(
                    """
                    SELECT t.id_tanda, t.fecha_produccion, p.nombre AS producto, t.cantidad
                      FROM tandas_produccion t
                      JOIN productos p ON t.id_producto = p.id_producto
                     ORDER BY t.fecha_produccion DESC, t.id_tanda DESC
                     LIMIT 30
                    """
                )
                print("\nID  | Fecha y Hora        | Producto                       | Cantidad")
                print("-" * 72)
                for f in filas:
                    print(
                        f"{f['id_tanda']:<3} | {str(f['fecha_produccion']):<19} | "
                        f"{f['producto']:<30} | {f['cantidad']:>8}"
                    )

            elif op == "3":
                filas = ejecutar_consulta(
                    "SELECT id_producto, producto, categoria, existencias, estatus_catalogo FROM vw_existencias_productos"
                )
                print("\nID  | Producto                       | Categoría            | Existencias | Estado")
                print("-" * 82)
                for f in filas:
                    print(
                        f"{f['id_producto']:<3} | {f['producto']:<30} | {f['categoria']:<20} | "
                        f"{f['existencias']:>11} | {f['estatus_catalogo']}"
                    )

            elif op == "0":
                break
            else:
                print("  [!] Opción no válida.")
        except pymysql.MySQLError as e:
            print(f"  [ERROR] {limpiar_error_mysql(e)}")


def mostrar_detalle_venta(id_venta: int):
    filas = ejecutar_consulta(
        "SELECT * FROM vw_detalle_ventas_completo WHERE id_venta = %s",
        (id_venta,),
    )
    if not filas:
        print(f"  [!] No se encontró la venta #{id_venta}.")
        return

    cab = filas[0]
    print(f"\n=== VENTA #{cab['id_venta']} ===")
    print(f"Fecha:  {cab['fecha_venta']}")
    print(f"Estado: {cab['estado']}")
    print("-" * 68)
    if cab["id_detalle"] is None:
        print("  (Sin productos agregados aún)")
    else:
        print("ID Prod | Producto                       | Cant. | P. Unit. | Subtotal")
        print("-" * 68)
        for f in filas:
            print(
                f"{f['id_producto']:<7} | {f['producto']:<30} | {f['cantidad']:>5} | "
                f"${f['precio_unitario_aplicado']:>7.2f} | ${f['subtotal']:>8.2f}"
            )
    print("-" * 68)
    print(f"TOTAL VENTA: ${cab['total_venta']:.2f}")
    if cab["id_pago"]:
        print(
            f"PAGO REGISTRADO: #{cab['id_pago']} | Método: {cab['metodo_pago']} | "
            f"Importe: ${cab['importe_pagado']:.2f} | Fecha: {cab['fecha_pago']}"
        )


def menu_ventas():
    while True:
        print("\n--- GESTIÓN DE VENTAS ---")
        print("1. Crear nueva venta (en captura)")
        print("2. Agregar o modificar producto en venta en captura")
        print("3. Quitar producto de venta en captura")
        print("4. Confirmar venta (valida y descuenta inventario)")
        print("5. Consultar detalle de venta por número (Vista)")
        print("6. Buscar ventas por fecha o estado")
        print("0. Volver al menú principal")
        op = input("Seleccione una opción: ").strip()

        try:
            if op == "1":
                res = ejecutar_procedimiento("sp_crear_venta", (None,))
                print(f"  [OK] Venta creada en estado EN_CAPTURA con ID: {res[0]['id_venta']}")

            elif op == "2":
                id_v = input_entero("ID de la venta: ")
                id_p = input_entero("ID del producto: ")
                cant = input_entero("Cantidad: ")
                if None in (id_v, id_p, cant):
                    continue
                ejecutar_procedimiento("sp_agregar_detalle_venta", (id_v, id_p, cant))
                print("  [OK] Producto agregado/actualizado en la venta.")
                mostrar_detalle_venta(id_v)

            elif op == "3":
                id_v = input_entero("ID de la venta: ")
                id_p = input_entero("ID del producto a quitar: ")
                if None in (id_v, id_p):
                    continue
                ejecutar_procedimiento("sp_quitar_detalle_venta", (id_v, id_p))
                print("  [OK] Producto eliminado de la venta en captura.")
                mostrar_detalle_venta(id_v)

            elif op == "4":
                id_v = input_entero("ID de la venta a confirmar: ")
                if id_v is None:
                    continue
                mostrar_detalle_venta(id_v)
                conf = input("¿Confirmar venta y descontar inventario? (s/n): ").strip().lower()
                if conf == "s":
                    ejecutar_procedimiento("sp_confirmar_venta", (id_v,))
                    print("  [OK] Venta CONFIRMADA e inventario descontado correctamente.")

            elif op == "5":
                id_v = input_entero("Ingrese número (ID) de venta: ")
                if id_v is not None:
                    mostrar_detalle_venta(id_v)

            elif op == "6":
                print("Filtrar por: [1] Fecha (YYYY-MM-DD)  [2] Estado  [3] Ver últimas 20")
                sub = input("Opción: ").strip()
                if sub == "1":
                    fecha = input("Fecha (YYYY-MM-DD): ").strip()
                    filas = ejecutar_consulta(
                        """
                        SELECT DISTINCT id_venta, fecha_venta, estado, total_venta
                          FROM vw_detalle_ventas_completo
                         WHERE DATE(fecha_venta) = %s
                         ORDER BY id_venta DESC
                        """,
                        (fecha,),
                    )
                elif sub == "2":
                    estado = input("Estado (EN_CAPTURA / CONFIRMADA / PAGADA / CANCELADA): ").strip().upper()
                    filas = ejecutar_consulta(
                        """
                        SELECT DISTINCT id_venta, fecha_venta, estado, total_venta
                          FROM vw_detalle_ventas_completo
                         WHERE estado = %s
                         ORDER BY id_venta DESC
                        """,
                        (estado,),
                    )
                else:
                    filas = ejecutar_consulta(
                        """
                        SELECT DISTINCT id_venta, fecha_venta, estado, total_venta
                          FROM vw_detalle_ventas_completo
                         ORDER BY id_venta DESC
                         LIMIT 20
                        """
                    )
                print("\nID Venta | Fecha y Hora        | Estado       | Total")
                print("-" * 58)
                for f in filas:
                    print(
                        f"{f['id_venta']:<8} | {str(f['fecha_venta']):<19} | "
                        f"{f['estado']:<12} | ${f['total_venta']:>8.2f}"
                    )

            elif op == "0":
                break
            else:
                print("  [!] Opción no válida.")
        except pymysql.MySQLError as e:
            print(f"  [ERROR] {limpiar_error_mysql(e)}")


def menu_pagos_informes():
    while True:
        print("\n--- PAGOS E INFORMES DEL NEGOCIO ---")
        print("1. Registrar pago único de una venta confirmada")
        print("2. Consultar total de una venta (Función fn_total_venta)")
        print("3. Consultar ingresos por fecha o periodo (Función fn_ingresos_periodo + Vista)")
        print("4. Consultar productos más vendidos en un periodo (Vista)")
        print("0. Volver al menú principal")
        op = input("Seleccione una opción: ").strip()

        try:
            if op == "1":
                id_v = input_entero("ID de la venta a cobrar: ")
                if id_v is None:
                    continue
                mostrar_detalle_venta(id_v)
                importe = input_decimal("Importe recibido ($): ")
                if importe is None:
                    continue
                metodo = input("Método de pago (EFECTIVO / TARJETA / TRANSFERENCIA): ").strip().upper()
                ejecutar_procedimiento("sp_registrar_pago", (id_v, importe, metodo, None))
                print("  [OK] Pago registrado y venta marcada automáticamente como PAGADA.")

            elif op == "2":
                id_v = input_entero("ID de la venta: ")
                if id_v is None:
                    continue
                res = ejecutar_consulta("SELECT fn_total_venta(%s) AS total", (id_v,))
                print(f"  -> Total calculado por fn_total_venta({id_v}): ${res[0]['total']:.2f}")

            elif op == "3":
                f_ini = input("Fecha inicial (YYYY-MM-DD): ").strip()
                f_fin = input("Fecha final   (YYYY-MM-DD): ").strip()
                datetime.strptime(f_ini, "%Y-%m-%d")
                datetime.strptime(f_fin, "%Y-%m-%d")

                res_fn = ejecutar_consulta(
                    "SELECT fn_ingresos_periodo(%s, %s) AS ingresos_totales",
                    (f_ini, f_fin),
                )
                desglose = ejecutar_consulta(
                    """
                    SELECT fecha, ventas_pagadas, total_ingresos
                      FROM vw_ingresos_diarios
                     WHERE fecha BETWEEN %s AND %s
                     ORDER BY fecha ASC
                    """,
                    (f_ini, f_fin),
                )
                print("\nFecha      | Ventas Pagadas | Ingresos del Día")
                print("-" * 48)
                for d in desglose:
                    print(f"{str(d['fecha']):<10} | {d['ventas_pagadas']:>14} | ${d['total_ingresos']:>15.2f}")
                print("-" * 48)
                print(
                    f"TOTAL INGRESOS DEL PERIODO ({f_ini} a {f_fin}): "
                    f"${res_fn[0]['ingresos_totales']:.2f}"
                )

            elif op == "4":
                f_ini = input("Fecha inicial (YYYY-MM-DD): ").strip()
                f_fin = input("Fecha final   (YYYY-MM-DD): ").strip()
                datetime.strptime(f_ini, "%Y-%m-%d")
                datetime.strptime(f_fin, "%Y-%m-%d")

                filas = ejecutar_consulta(
                    """
                    SELECT id_producto,
                           producto,
                           SUM(unidades_vendidas) AS total_unidades,
                           SUM(monto_generado) AS total_monto
                      FROM vw_productos_vendidos_periodo
                     WHERE fecha BETWEEN %s AND %s
                     GROUP BY id_producto, producto
                     ORDER BY total_unidades DESC, total_monto DESC
                    """,
                    (f_ini, f_fin),
                )
                print(f"\nTOP PRODUCTOS VENDIDOS ({f_ini} a {f_fin})")
                print("ID  | Producto                       | Unidades | Monto Generado")
                print("-" * 68)
                for f in filas:
                    print(
                        f"{f['id_producto']:<3} | {f['producto']:<30} | "
                        f"{f['total_unidades']:>8} | ${f['total_monto']:>13.2f}"
                    )

            elif op == "0":
                break
            else:
                print("  [!] Opción no válida.")
        except ValueError:
            print("  [!] Formato de fecha inválido. Use YYYY-MM-DD (ejemplo: 2026-12-02).")
        except pymysql.MySQLError as e:
            print(f"  [ERROR] {limpiar_error_mysql(e)}")


def main():
    print("==========================================================")
    print("   SISTEMA DE GESTIÓN - PANADERÍA EL HORNO DE BARRIO")
    print("==========================================================")

    try:
        info = ejecutar_consulta("SELECT CURRENT_USER() AS usuario, DATABASE() AS bd")
        print(f"Conectado como: {info[0]['usuario']} | Base de datos: {info[0]['bd']}")
    except pymysql.MySQLError as e:
        print(f"[ERROR CRÍTICO DE CONEXIÓN] {limpiar_error_mysql(e)}")
        return

    while True:
        print("\n================ MENÚ PRINCIPAL ================")
        print("1. Catálogo (Categorías y Productos)")
        print("2. Producción y Existencias")
        print("3. Ventas")
        print("4. Pagos e Informes")
        print("0. Salir")
        opcion = input("Seleccione una opción: ").strip()

        if opcion == "1":
            menu_catalogo()
        elif opcion == "2":
            menu_produccion()
        elif opcion == "3":
            menu_ventas()
        elif opcion == "4":
            menu_pagos_informes()
        elif opcion == "0":
            print("Cerrando sistema. ¡Hasta pronto!")
            break
        else:
            print("  [!] Opción no válida.")


if __name__ == "__main__":
    main()