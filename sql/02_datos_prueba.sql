USE panaderia_horno_barrio;

-- 1. Categorías iniciales
CALL sp_crear_categoria('Pan Dulce');
CALL sp_crear_categoria('Pan Blanco y Salado');
CALL sp_crear_categoria('Pasteles y Repostería');
CALL sp_crear_categoria('Productos de Temporada');

-- 2. Productos iniciales
CALL sp_crear_producto(1, 'Concha de Vainilla', 'Pan dulce tradicional con cobertura de azúcar sabor vainilla', 12.00);
CALL sp_crear_producto(1, 'Concha de Chocolate', 'Pan dulce tradicional con cobertura de cacao', 12.00);
CALL sp_crear_producto(1, 'Dona Glaseada', 'Dona esponjosa cubierta con glaseado dulce', 15.00);
CALL sp_crear_producto(1, 'Panqué de Nuez', 'Rebanada gruesa de panqué casero con nuez picada', 22.00);
CALL sp_crear_producto(2, 'Bolillo Tradicional', 'Bolillo recién horneado de corteza crujiente', 3.50);
CALL sp_crear_producto(2, 'Telera', 'Pan blanco suave ideal para tortas', 4.00);
CALL sp_crear_producto(3, 'Pastel Tres Leches (Rebanada)', 'Bizcocho bañado en tres leches con crema batida', 45.00);
CALL sp_crear_producto(4, 'Pan de Muerto Individual', 'Pan tradicional aromatizado con azahar y naranja', 25.00);

-- 3. Tandas de producción
CALL sp_registrar_tanda(1, 50, NOW() - INTERVAL 1 DAY);
CALL sp_registrar_tanda(2, 40, NOW() - INTERVAL 1 DAY);
CALL sp_registrar_tanda(3, 30, NOW() - INTERVAL 1 DAY);
CALL sp_registrar_tanda(4, 20, NOW() - INTERVAL 1 DAY);
CALL sp_registrar_tanda(5, 100, NOW());
CALL sp_registrar_tanda(6, 60, NOW());
CALL sp_registrar_tanda(7, 15, NOW());

-- 4. Venta de ejemplo confirmada y pagada (ayer)
CALL sp_crear_venta(NOW() - INTERVAL 1 DAY);
CALL sp_agregar_detalle_venta(1, 1, 4);
CALL sp_agregar_detalle_venta(1, 3, 2);
CALL sp_confirmar_venta(1);
CALL sp_registrar_pago(1, 78.00, 'EFECTIVO', NOW() - INTERVAL 1 DAY);

-- 5. Venta de ejemplo confirmada pendiente de cobro (hoy)
CALL sp_crear_venta(NOW());
CALL sp_agregar_detalle_venta(2, 5, 10);
CALL sp_agregar_detalle_venta(2, 7, 1);
CALL sp_confirmar_venta(2);