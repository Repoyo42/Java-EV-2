package com.OrdenesService.Ordenes_service.Messaging;

import com.OrdenesService.Ordenes_service.Model.EstadoOrden;
import com.OrdenesService.Ordenes_service.Model.Orden;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertFalse;

/**
 * Verifica que sin cola configurada no se crea cliente AWS ni se rompe la creación de la orden.
 * No se realizan llamadas reales a SQS.
 */
class OrdenEventoPublisherTest {

    @Test
    void sinUrlQuedaDeshabilitadoYNoFalla() {
        OrdenEventoPublisher publisher = new OrdenEventoPublisher(new ObjectMapper(), "", "us-east-1");
        Orden orden = new Orden(1L, 10L, List.of(), EstadoOrden.PENDIENTE);

        assertFalse(publisher.habilitado());
        assertDoesNotThrow(() -> publisher.publicar(orden));
    }
}
