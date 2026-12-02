package com.OrdenesService.Ordenes_service.Messaging;

import com.OrdenesService.Ordenes_service.Model.Orden;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.sqs.SqsClient;
import software.amazon.awssdk.services.sqs.model.MessageAttributeValue;
import software.amazon.awssdk.services.sqs.model.SendMessageRequest;
import tools.jackson.databind.ObjectMapper;

import java.util.Map;

/**
 * Publica el evento OrdenCreada en SQS.
 *
 * Si no se configura app.sqs.queue-url (por ejemplo en local o en los tests),
 * el publicador queda deshabilitado y no se crea ningún cliente AWS.
 */
@Component
public class OrdenEventoPublisher {

    private static final Logger log = LoggerFactory.getLogger(OrdenEventoPublisher.class);
    private static final String EVENTO = "OrdenCreada";

    private final ObjectMapper mapper;
    private final String queueUrl;
    private final SqsClient sqsClient;

    public OrdenEventoPublisher(
            ObjectMapper mapper,
            @Value("${app.sqs.queue-url:}") String queueUrl,
            @Value("${app.sqs.region:us-east-1}") String region) {
        this.mapper = mapper;
        this.queueUrl = queueUrl;
        this.sqsClient = (queueUrl == null || queueUrl.isBlank())
                ? null
                : SqsClient.builder().region(Region.of(region)).build();
    }

    public boolean habilitado() {
        return sqsClient != null;
    }

    /**
     * Publica el evento. Un fallo de SQS no debe impedir que la orden quede creada.
     */
    public void publicar(Orden orden) {
        if (sqsClient == null) {
            log.debug("SQS no configurado; no se publica el evento de la orden {}", orden.getId());
            return;
        }

        try {
            OrdenEvento evento = new OrdenEvento(
                    EVENTO,
                    orden.getId(),
                    orden.getClienteId(),
                    orden.getEstado() == null ? null : orden.getEstado().name(),
                    orden.getItems() == null ? 0 : orden.getItems().size(),
                    orden.getCreadaEn());

            sqsClient.sendMessage(SendMessageRequest.builder()
                    .queueUrl(queueUrl)
                    .messageBody(mapper.writeValueAsString(evento))
                    .messageAttributes(Map.of(
                            "eventType", MessageAttributeValue.builder()
                                    .dataType("String")
                                    .stringValue(EVENTO)
                                    .build()))
                    .build());

            log.info("Evento {} enviado a SQS (ordenId={})", EVENTO, orden.getId());
        } catch (Exception e) {
            log.error("No se pudo enviar el evento {} de la orden {} a SQS", EVENTO, orden.getId(), e);
        }
    }
}
