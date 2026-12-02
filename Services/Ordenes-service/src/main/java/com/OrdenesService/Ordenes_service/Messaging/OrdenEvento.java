package com.OrdenesService.Ordenes_service.Messaging;

import java.time.LocalDateTime;

/**
 * Evento publicado en la cola SQS cuando se crea una orden.
 */
public record OrdenEvento(
        String evento,
        Long ordenId,
        Long clienteId,
        String estado,
        int totalItems,
        LocalDateTime creadaEn) {
}
