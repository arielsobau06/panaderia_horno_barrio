# Sistema de Gestión — Panadería El Horno de Barrio

Sistema de control operativo y administrativo desarrollado en **Python (CLI)** y **MySQL** para gestionar el catálogo de productos, las tandas de producción, el inventario en tiempo real, las ventas, los pagos únicos y los reportes de negocio de la panadería local **El Horno de Barrio**.

---

## 1. Estructura del repositorio

```
panaderia-horno-barrio/
├── docs/
│   ├── workbench/
│   │   ├── diagrama_er.png                  # Diagrama Entidad-Relación exportado
│   │   └── reverse engineer panaderia.mwb   # Modelo editable en MySQL Workbench
│   └── matriz_pruebas.md                    # Matriz de pruebas obligatorias (P01–P22)
├── sql/
│   ├── 01_schema_y_objetos.sql              # Creación de BD, tablas, vistas, funciones, SP, triggers y usuario
│   └── 02_datos_prueba.sql                  # Datos iniciales no sensibles para demostración
├── src/
│   ├── db.py                                # Gestión de conexión segura y consultas parametrizadas
│   └── main.py                              # Interfaz de línea de comandos (CLI) y menús operativos
├── .env.example                             # Plantilla de variables de entorno (sin contraseñas reales)
├── .gitignore                               # Exclusión de credenciales locales y archivos temporales
├── requirements.txt                         # Dependencias de Python
└── README.md                                # Documentación del proyecto

```

---

## 2. Supuestos y decisiones de diseño

1. **Integridad histórica sin borrado físico:** Ninguna categoría o producto se elimina físicamente de la base de datos (`ON DELETE RESTRICT`). Cuando un artículo deja de ofrecerse, se marca como inactivo (`activa = FALSE` o `disponible = FALSE`), impidiendo nuevas tandas o ventas pero conservando intacto su historial contable y operativo.
2. **Inmutabilidad de precios en ventas:** La tabla `detalle_ventas` almacena `nombre_producto_historico` y `precio_unitario_aplicado` al momento de agregar el producto a una venta en captura. Si posteriormente cambia el precio vigente en `productos`, las ventas previas mantienen exactamente los importes pactados.
3. **Ciclo de vida de una venta:** Toda venta inicia en estado `EN_CAPTURA` (permite agregar, modificar o quitar partidas sin afectar inventario). Al confirmarse mediante `sp_confirmar_venta`, se valida atómicamente el stock de todos los productos, se descuenta el inventario y la venta pasa a `CONFIRMADA` (quedando bloqueada para edición). Finalmente, al liquidarse en una sola exhibición, pasa automáticamente a `PAGADA`.
4. **Control exclusivo de producto terminado:** Conforme al alcance definido por el cliente, el sistema controla existencias de piezas terminadas a partir de tandas horneadas (inventario inicial en 0), sin gestionar recetas, materias primas ni mermas.
5. **Seguridad y separación de privilegios:** La creación de objetos DDL y administración se realiza con `root`, mientras que la aplicación Python opera exclusivamente con el usuario restringido `panaderia_app`@`localhost`, leyendo credenciales desde un archivo local `.env` excluido del control de versiones.

---

## 3. Modelo Entidad-Relación

El diagrama actualizado se encuentra en [docs/workbench/diagrama_er.png](docs/workbench/diagrama_er.png).

* **Entidades principales:** `categorias`, `productos`, `tandas_produccion`, `ventas`, `detalle_ventas` y `pagos`.
* **Prevención de redundancia (Normalización):** Los catálogos se normalizan en Tercera Forma Normal (3FN) evitando repetir nombres de categorías o descripciones en cada movimiento. La única desnormalización controlada reside en `detalle_ventas` para congelar el nombre y precio histórico del producto al momento de la transacción.

---

## 4. Objetos de Base de Datos Implementados

### 4.1 Usuario de aplicación (`panaderia_app`@`localhost`)

* **Permisos otorgados:** `SELECT`, `INSERT`, `UPDATE`, `DELETE` y `EXECUTE` exclusivamente sobre el esquema `panaderia_horno_barrio`.
* **Restricciones:** Carece de privilegios administrativos (`CREATE`, `DROP`, `ALTER`, `GRANT OPTION`) y no tiene acceso a otras bases de datos del servidor. Las credenciales de prueba se entregan al docente por separado fuera del repositorio.

### 4.2 Vistas (`VIEW`)

* **`vw_existencias_productos`**: Muestra el inventario actual, precio vigente y estatus operativo (`DISPONIBLE` / `DESACTIVADO`) cruzando `productos` y `categorias`.
* **`vw_detalle_ventas_completo`**: Presenta el desglose legible de cada venta con sus partidas, precios aplicados, estado e información del pago asociado.
* **`vw_ingresos_diarios`**: Agrupa los pagos cobrados por fecha indicando número de ventas liquidadas y monto total ingresado.
* **`vw_productos_vendidos_periodo`**: Consolida unidades vendidas y montos generados por producto y fecha para ventas en estado `CONFIRMADA` y `PAGADA`.

### 4.3 Procedimientos Almacenados (`PROCEDURE`)

* **`sp_crear_categoria` / `sp_actualizar_categoria`**: Alta, edición y desactivación de categorías validando nombres no vacíos.
* **`sp_crear_producto` / `sp_actualizar_producto`**: Alta, edición de precios y disponibilidad de productos validando que no existan precios negativos ni categorías inactivas.
* **`sp_registrar_tanda`**: Inserta una tanda de producción dentro de una transacción segura (`START TRANSACTION` / `COMMIT` / `ROLLBACK`).
* **`sp_crear_venta`, `sp_agregar_detalle_venta`, `sp_quitar_detalle_venta`**: Gestionan las ventas mientras están en estado `EN_CAPTURA`, bloqueando cambios si ya fueron confirmadas.
* **`sp_confirmar_venta`**: Verifica con bloqueo de filas (`FOR UPDATE`) que existan existencias suficientes para todos los productos de la venta; si alguno es insuficiente, revierte toda la transacción (`ROLLBACK`) y emite un error descriptivo sin descuentos parciales.
* **`sp_registrar_pago`**: Registra el pago único de una venta confirmada dentro de una transacción atómica.

### 4.4 Funciones Almacenadas (`FUNCTION`)

* **`fn_total_venta(p_id_venta)`**: Calcula y devuelve el importe total (`DECIMAL(10,2)`) sumando los subtotales de `detalle_ventas` para la venta indicada.
* **`fn_ingresos_periodo(p_fecha_inicio, p_fecha_fin)`**: Calcula el total de ingresos cobrados en `pagos` dentro del rango de fechas indicado (devuelve `0.00` si no hay cobros).

### 4.5 Triggers (`TRIGGER`)

* **`trg_before_insert_tanda` y `trg_after_insert_tanda`**: Se activan al insertar registros en `tandas_produccion`. Validan que la cantidad sea mayor a cero y que tanto el producto como su categoría estén activos; tras la inserción, suman automáticamente la cantidad horneada a `productos.existencias`.
* **`trg_before_insert_pago` y `trg_after_insert_pago`**: Se activan al insertar registros en `pagos`. Verifican que la venta exista, esté en estado `CONFIRMADA`, no tenga pagos previos y que el importe coincida exactamente con el total de la venta; tras la inserción, actualizan automáticamente `ventas.estado` a `PAGADA`.

---

## 5. Instrucciones de instalación y ejecución

### Paso 1: Preparar la base de datos (MySQL Workbench)

1. Abrir MySQL Workbench con una cuenta administradora (`root`).
2. Ejecutar el script `sql/01_schema_y_objetos.sql` (modificar previamente la contraseña de `panaderia_app` en la sección 6 si se desea).
3. Ejecutar el script `sql/02_datos_prueba.sql` para cargar el catálogo inicial, tandas y ventas de demostración.

### Paso 2: Configurar el entorno Python (VS Code / Terminal)

1. Abrir la carpeta del proyecto en VS Code.
2. Crear y activar un entorno virtual:
```
python -m venv .venv
# En Windows:
.venv\Scripts\activate
# En Linux/macOS:
source .venv/bin/activate

```


3. Instalar dependencias:
```
pip install -r requirements.txt

```


4. Crear el archivo de credenciales locales a partir de la plantilla:
```
copy .env.example .env

```


Editar `.env` y colocar la contraseña asignada a `panaderia_app`.

### Paso 3: Ejecutar el sistema

```
python src/main.py

```

---

## 6. Guía rápida de uso del programa

1. **Catálogo (`Opción 1`):** Permite listar categorías y productos disponibles, registrar nuevos artículos, modificar precios o desactivar productos que ya no se hornean.
2. **Producción y Existencias (`Opción 2`):** Permite capturar cada tanda que sale del horno (aumentando existencias automáticamente), revisar el historial de horneado y consultar el stock vigente.
3. **Ventas (`Opción 3`):** Permite abrir una venta (`EN_CAPTURA`), agregar o ajustar productos y cantidades, confirmar la venta (descontando inventario) y consultar ventas por número, fecha o estado.
4. **Pagos e Informes (`Opción 4`):** Permite registrar el pago único exacto de una venta confirmada y generar reportes de ingresos por periodo y productos más vendidos.