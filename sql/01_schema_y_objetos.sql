DROP DATABASE IF EXISTS panaderia_horno_barrio;
CREATE DATABASE panaderia_horno_barrio
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE panaderia_horno_barrio;

-- ----------------------------------------------------------------------------
-- 1. TABLAS Y RESTRICCIONES
-- ----------------------------------------------------------------------------

CREATE TABLE categorias (
    id_categoria INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(80) NOT NULL UNIQUE,
    activa BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT chk_categoria_nombre CHECK (CHAR_LENGTH(TRIM(nombre)) > 0)
) ENGINE=InnoDB;

CREATE TABLE productos (
    id_producto INT AUTO_INCREMENT PRIMARY KEY,
    id_categoria INT NOT NULL,
    nombre VARCHAR(120) NOT NULL UNIQUE,
    descripcion VARCHAR(255) NOT NULL DEFAULT '',
    precio_vigente DECIMAL(10, 2) NOT NULL,
    existencias INT NOT NULL DEFAULT 0,
    disponible BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_productos_categoria
        FOREIGN KEY (id_categoria) REFERENCES categorias(id_categoria)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_producto_nombre CHECK (CHAR_LENGTH(TRIM(nombre)) > 0),
    CONSTRAINT chk_producto_precio CHECK (precio_vigente >= 0),
    CONSTRAINT chk_producto_existencias CHECK (existencias >= 0)
) ENGINE=InnoDB;

CREATE TABLE tandas_produccion (
    id_tanda INT AUTO_INCREMENT PRIMARY KEY,
    id_producto INT NOT NULL,
    fecha_produccion DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    cantidad INT NOT NULL,
    CONSTRAINT fk_tandas_producto
        FOREIGN KEY (id_producto) REFERENCES productos(id_producto)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_tanda_cantidad CHECK (cantidad > 0)
) ENGINE=InnoDB;

CREATE TABLE ventas (
    id_venta INT AUTO_INCREMENT PRIMARY KEY,
    fecha_venta DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    estado ENUM('EN_CAPTURA', 'CONFIRMADA', 'PAGADA', 'CANCELADA') NOT NULL DEFAULT 'EN_CAPTURA',
    total DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    CONSTRAINT chk_venta_total CHECK (total >= 0)
) ENGINE=InnoDB;

CREATE TABLE detalle_ventas (
    id_detalle INT AUTO_INCREMENT PRIMARY KEY,
    id_venta INT NOT NULL,
    id_producto INT NOT NULL,
    nombre_producto_historico VARCHAR(120) NOT NULL,
    precio_unitario_aplicado DECIMAL(10, 2) NOT NULL,
    cantidad INT NOT NULL,
    subtotal DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_detalle_venta
        FOREIGN KEY (id_venta) REFERENCES ventas(id_venta)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_detalle_producto
        FOREIGN KEY (id_producto) REFERENCES productos(id_producto)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT uk_venta_producto UNIQUE (id_venta, id_producto),
    CONSTRAINT chk_detalle_precio CHECK (precio_unitario_aplicado >= 0),
    CONSTRAINT chk_detalle_cantidad CHECK (cantidad > 0),
    CONSTRAINT chk_detalle_subtotal CHECK (subtotal >= 0)
) ENGINE=InnoDB;

CREATE TABLE pagos (
    id_pago INT AUTO_INCREMENT PRIMARY KEY,
    id_venta INT NOT NULL UNIQUE,
    fecha_pago DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    importe DECIMAL(10, 2) NOT NULL,
    metodo_pago ENUM('EFECTIVO', 'TARJETA', 'TRANSFERENCIA') NOT NULL,
    CONSTRAINT fk_pagos_venta
        FOREIGN KEY (id_venta) REFERENCES ventas(id_venta)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_pago_importe CHECK (importe > 0)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 2. FUNCIONES ALMACENADAS
-- ----------------------------------------------------------------------------

DELIMITER //

CREATE FUNCTION fn_total_venta(p_id_venta INT)
RETURNS DECIMAL(10, 2)
DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_total DECIMAL(10, 2);
    SELECT COALESCE(SUM(subtotal), 0.00)
      INTO v_total
      FROM detalle_ventas
     WHERE id_venta = p_id_venta;
    RETURN v_total;
END //

CREATE FUNCTION fn_ingresos_periodo(p_fecha_inicio DATE, p_fecha_fin DATE)
RETURNS DECIMAL(10, 2)
DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_ingresos DECIMAL(10, 2);
    SELECT COALESCE(SUM(importe), 0.00)
      INTO v_ingresos
      FROM pagos
     WHERE DATE(fecha_pago) BETWEEN p_fecha_inicio AND p_fecha_fin;
    RETURN v_ingresos;
END //

-- ----------------------------------------------------------------------------
-- 3. TRIGGERS
-- ----------------------------------------------------------------------------

CREATE TRIGGER trg_before_insert_tanda
BEFORE INSERT ON tandas_produccion
FOR EACH ROW
BEGIN
    DECLARE v_disponible BOOLEAN;
    DECLARE v_cat_activa BOOLEAN;

    IF NEW.cantidad <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: La cantidad producida debe ser mayor a cero.';
    END IF;

    SELECT p.disponible, c.activa
      INTO v_disponible, v_cat_activa
      FROM productos p
      JOIN categorias c ON p.id_categoria = c.id_categoria
     WHERE p.id_producto = NEW.id_producto;

    IF v_disponible IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: El producto indicado no existe.';
    END IF;

    IF v_disponible = FALSE OR v_cat_activa = FALSE THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: No se puede registrar producción de un producto o categoría desactivada.';
    END IF;
END //

CREATE TRIGGER trg_after_insert_tanda
AFTER INSERT ON tandas_produccion
FOR EACH ROW
BEGIN
    UPDATE productos
       SET existencias = existencias + NEW.cantidad
     WHERE id_producto = NEW.id_producto;
END //

CREATE TRIGGER trg_before_insert_pago
BEFORE INSERT ON pagos
FOR EACH ROW
BEGIN
    DECLARE v_estado VARCHAR(20);
    DECLARE v_total DECIMAL(10, 2);

    SELECT estado, total
      INTO v_estado, v_total
      FROM ventas
     WHERE id_venta = NEW.id_venta;

    IF v_estado IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: La venta indicada no existe.';
    END IF;

    IF v_estado = 'PAGADA' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: Esta venta ya cuenta con un pago registrado.';
    END IF;

    IF v_estado <> 'CONFIRMADA' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: Solo se pueden pagar ventas que estén CONFIRMADAS.';
    END IF;

    IF NEW.importe <> v_total THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: El importe del pago debe ser exactamente igual al total de la venta.';
    END IF;
END //

CREATE TRIGGER trg_after_insert_pago
AFTER INSERT ON pagos
FOR EACH ROW
BEGIN
    UPDATE ventas
       SET estado = 'PAGADA'
     WHERE id_venta = NEW.id_venta;
END //

-- ----------------------------------------------------------------------------
-- 4. VISTAS
-- ----------------------------------------------------------------------------

CREATE VIEW vw_existencias_productos AS
SELECT
    p.id_producto,
    p.nombre AS producto,
    c.id_categoria,
    c.nombre AS categoria,
    p.descripcion,
    p.precio_vigente,
    p.existencias,
    CASE
        WHEN p.disponible = TRUE AND c.activa = TRUE THEN 'DISPONIBLE'
        ELSE 'DESACTIVADO'
    END AS estatus_catalogo
FROM productos p
JOIN categorias c ON p.id_categoria = c.id_categoria;

CREATE VIEW vw_detalle_ventas_completo AS
SELECT
    v.id_venta,
    v.fecha_venta,
    v.estado,
    v.total AS total_venta,
    dv.id_detalle,
    dv.id_producto,
    dv.nombre_producto_historico AS producto,
    dv.precio_unitario_aplicado,
    dv.cantidad,
    dv.subtotal,
    pg.id_pago,
    pg.fecha_pago,
    pg.metodo_pago,
    pg.importe AS importe_pagado
FROM ventas v
LEFT JOIN detalle_ventas dv ON v.id_venta = dv.id_venta
LEFT JOIN pagos pg ON v.id_venta = pg.id_venta;

CREATE VIEW vw_ingresos_diarios AS
SELECT
    DATE(pg.fecha_pago) AS fecha,
    COUNT(pg.id_pago) AS ventas_pagadas,
    SUM(pg.importe) AS total_ingresos
FROM pagos pg
GROUP BY DATE(pg.fecha_pago);

CREATE VIEW vw_productos_vendidos_periodo AS
SELECT
    DATE(v.fecha_venta) AS fecha,
    dv.id_producto,
    dv.nombre_producto_historico AS producto,
    SUM(dv.cantidad) AS unidades_vendidas,
    SUM(dv.subtotal) AS monto_generado
FROM ventas v
JOIN detalle_ventas dv ON v.id_venta = dv.id_venta
WHERE v.estado IN ('CONFIRMADA', 'PAGADA')
GROUP BY DATE(v.fecha_venta), dv.id_producto, dv.nombre_producto_historico;

-- ----------------------------------------------------------------------------
-- 5. PROCEDIMIENTOS ALMACENADOS
-- ----------------------------------------------------------------------------

CREATE PROCEDURE sp_crear_categoria(IN p_nombre VARCHAR(80))
BEGIN
    IF p_nombre IS NULL OR TRIM(p_nombre) = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El nombre de la categoría es obligatorio.';
    END IF;
    INSERT INTO categorias (nombre, activa) VALUES (TRIM(p_nombre), TRUE);
    SELECT LAST_INSERT_ID() AS id_categoria;
END //

CREATE PROCEDURE sp_actualizar_categoria(
    IN p_id_categoria INT,
    IN p_nombre VARCHAR(80),
    IN p_activa BOOLEAN
)
BEGIN
    IF NOT EXISTS (SELECT 1 FROM categorias WHERE id_categoria = p_id_categoria) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La categoría no existe.';
    END IF;
    IF p_nombre IS NULL OR TRIM(p_nombre) = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El nombre de la categoría no puede estar vacío.';
    END IF;
    UPDATE categorias
       SET nombre = TRIM(p_nombre),
           activa = p_activa
     WHERE id_categoria = p_id_categoria;
END //

CREATE PROCEDURE sp_crear_producto(
    IN p_id_categoria INT,
    IN p_nombre VARCHAR(120),
    IN p_descripcion VARCHAR(255),
    IN p_precio DECIMAL(10, 2)
)
BEGIN
    IF p_nombre IS NULL OR TRIM(p_nombre) = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El nombre del producto es obligatorio.';
    END IF;
    IF p_precio IS NULL OR p_precio < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El precio no puede ser negativo.';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM categorias WHERE id_categoria = p_id_categoria AND activa = TRUE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La categoría no existe o está desactivada.';
    END IF;

    INSERT INTO productos (id_categoria, nombre, descripcion, precio_vigente, existencias, disponible)
    VALUES (p_id_categoria, TRIM(p_nombre), COALESCE(TRIM(p_descripcion), ''), p_precio, 0, TRUE);
    SELECT LAST_INSERT_ID() AS id_producto;
END //

CREATE PROCEDURE sp_actualizar_producto(
    IN p_id_producto INT,
    IN p_id_categoria INT,
    IN p_nombre VARCHAR(120),
    IN p_descripcion VARCHAR(255),
    IN p_precio DECIMAL(10, 2),
    IN p_disponible BOOLEAN
)
BEGIN
    IF NOT EXISTS (SELECT 1 FROM productos WHERE id_producto = p_id_producto) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El producto no existe.';
    END IF;
    IF p_nombre IS NULL OR TRIM(p_nombre) = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El nombre del producto es obligatorio.';
    END IF;
    IF p_precio IS NULL OR p_precio < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El precio no puede ser negativo.';
    END IF;

    UPDATE productos
       SET id_categoria = p_id_categoria,
           nombre = TRIM(p_nombre),
           descripcion = COALESCE(TRIM(p_descripcion), ''),
           precio_vigente = p_precio,
           disponible = p_disponible
     WHERE id_producto = p_id_producto;
END //

CREATE PROCEDURE sp_registrar_tanda(
    IN p_id_producto INT,
    IN p_cantidad INT,
    IN p_fecha DATETIME
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
        INSERT INTO tandas_produccion (id_producto, fecha_produccion, cantidad)
        VALUES (p_id_producto, COALESCE(p_fecha, NOW()), p_cantidad);
    COMMIT;
END //

CREATE PROCEDURE sp_crear_venta(IN p_fecha DATETIME)
BEGIN
    INSERT INTO ventas (fecha_venta, estado, total)
    VALUES (COALESCE(p_fecha, NOW()), 'EN_CAPTURA', 0.00);
    SELECT LAST_INSERT_ID() AS id_venta;
END //

CREATE PROCEDURE sp_agregar_detalle_venta(
    IN p_id_venta INT,
    IN p_id_producto INT,
    IN p_cantidad INT
)
BEGIN
    DECLARE v_estado VARCHAR(20);
    DECLARE v_nombre VARCHAR(120);
    DECLARE v_precio DECIMAL(10, 2);
    DECLARE v_disponible BOOLEAN;
    DECLARE v_cat_activa BOOLEAN;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
        SELECT estado INTO v_estado FROM ventas WHERE id_venta = p_id_venta FOR UPDATE;
        IF v_estado IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta no existe.';
        END IF;
        IF v_estado <> 'EN_CAPTURA' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede modificar una venta que ya fue confirmada, pagada o cancelada.';
        END IF;
        IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La cantidad debe ser mayor a cero.';
        END IF;

        SELECT p.nombre, p.precio_vigente, p.disponible, c.activa
          INTO v_nombre, v_precio, v_disponible, v_cat_activa
          FROM productos p
          JOIN categorias c ON p.id_categoria = c.id_categoria
         WHERE p.id_producto = p_id_producto;

        IF v_nombre IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El producto no existe.';
        END IF;
        IF v_disponible = FALSE OR v_cat_activa = FALSE THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El producto está desactivado y no puede agregarse a una venta.';
        END IF;

        INSERT INTO detalle_ventas (
            id_venta, id_producto, nombre_producto_historico,
            precio_unitario_aplicado, cantidad, subtotal
        )
        VALUES (
            p_id_venta, p_id_producto, v_nombre,
            v_precio, p_cantidad, v_precio * p_cantidad
        )
        ON DUPLICATE KEY UPDATE
            nombre_producto_historico = v_nombre,
            precio_unitario_aplicado = v_precio,
            cantidad = p_cantidad,
            subtotal = v_precio * p_cantidad;

        UPDATE ventas
           SET total = fn_total_venta(p_id_venta)
         WHERE id_venta = p_id_venta;
    COMMIT;
END //

CREATE PROCEDURE sp_quitar_detalle_venta(
    IN p_id_venta INT,
    IN p_id_producto INT
)
BEGIN
    DECLARE v_estado VARCHAR(20);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
        SELECT estado INTO v_estado FROM ventas WHERE id_venta = p_id_venta FOR UPDATE;
        IF v_estado <> 'EN_CAPTURA' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se pueden quitar productos de una venta EN_CAPTURA.';
        END IF;

        DELETE FROM detalle_ventas
         WHERE id_venta = p_id_venta AND id_producto = p_id_producto;

        UPDATE ventas
           SET total = fn_total_venta(p_id_venta)
         WHERE id_venta = p_id_venta;
    COMMIT;
END //

CREATE PROCEDURE sp_confirmar_venta(IN p_id_venta INT)
BEGIN
    DECLARE v_estado VARCHAR(20);
    DECLARE v_partidas INT;
    DECLARE v_prod_insuficiente VARCHAR(120);
    DECLARE v_msg VARCHAR(255);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
        SELECT estado INTO v_estado FROM ventas WHERE id_venta = p_id_venta FOR UPDATE;

        IF v_estado IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta no existe.';
        END IF;
        IF v_estado <> 'EN_CAPTURA' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta ya no se encuentra en captura.';
        END IF;

        SELECT COUNT(*) INTO v_partidas FROM detalle_ventas WHERE id_venta = p_id_venta;
        IF v_partidas = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede confirmar una venta sin productos.';
        END IF;

        SELECT p.nombre INTO v_prod_insuficiente
          FROM detalle_ventas dv
          JOIN productos p ON dv.id_producto = p.id_producto
         WHERE dv.id_venta = p_id_venta
           AND p.existencias < dv.cantidad
         LIMIT 1
         FOR UPDATE;

        IF v_prod_insuficiente IS NOT NULL THEN
            SET v_msg = CONCAT('Existencias insuficientes para el producto: ', v_prod_insuficiente);
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
        END IF;

        UPDATE productos p
          JOIN detalle_ventas dv ON p.id_producto = dv.id_producto
           SET p.existencias = p.existencias - dv.cantidad
         WHERE dv.id_venta = p_id_venta;

        UPDATE ventas
           SET total = fn_total_venta(p_id_venta),
               estado = 'CONFIRMADA'
         WHERE id_venta = p_id_venta;
    COMMIT;
END //

CREATE PROCEDURE sp_registrar_pago(
    IN p_id_venta INT,
    IN p_importe DECIMAL(10, 2),
    IN p_metodo VARCHAR(20),
    IN p_fecha DATETIME
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_metodo NOT IN ('EFECTIVO', 'TARJETA', 'TRANSFERENCIA') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Método de pago inválido. Use EFECTIVO, TARJETA o TRANSFERENCIA.';
    END IF;

    START TRANSACTION;
        INSERT INTO pagos (id_venta, fecha_pago, importe, metodo_pago)
        VALUES (p_id_venta, COALESCE(p_fecha, NOW()), p_importe, p_metodo);
    COMMIT;
END //

DELIMITER ;

-- ----------------------------------------------------------------------------
-- 6. USUARIO DE APLICACIÓN CON PRIVILEGIOS MÍNIMOS
-- ----------------------------------------------------------------------------

DROP USER IF EXISTS 'panaderia_app'@'localhost';
CREATE USER 'panaderia_app'@'localhost' IDENTIFIED BY 'HornoBarrio_2026!';

GRANT SELECT, INSERT, UPDATE, DELETE ON panaderia_horno_barrio.* TO 'panaderia_app'@'localhost';
GRANT EXECUTE ON panaderia_horno_barrio.* TO 'panaderia_app'@'localhost';

FLUSH PRIVILEGES;