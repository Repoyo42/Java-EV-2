"""Consumidor SQS de eventos OrdenCreada.

Cada mensaje lo publica ordenes-service cuando se crea una orden.
La función deja trazabilidad en CloudWatch Logs (ver IE13/IE14 de la EP3).
"""

import json
import logging
import os

logger = logging.getLogger()
logger.setLevel(os.getenv("LOG_LEVEL", "INFO"))


def _parsear(record):
    body = record.get("body")
    if isinstance(body, str):
        return json.loads(body)
    return body or {}


def handler(event, context=None):
    records = event.get("Records", []) or []
    procesados = 0
    errores = 0

    for record in records:
        try:
            orden = _parsear(record)
            logger.info(
                "OrdenCreada procesada: ordenId=%s clienteId=%s estado=%s items=%s",
                orden.get("ordenId"),
                orden.get("clienteId"),
                orden.get("estado"),
                orden.get("totalItems"),
            )
            logger.info("Evento completo: %s", json.dumps(orden, ensure_ascii=False))
            procesados += 1
        except Exception:
            errores += 1
            logger.exception("No se pudo procesar el mensaje %s", record.get("messageId"))

    logger.info("Resumen: procesados=%d errores=%d", procesados, errores)
    return {"procesados": procesados, "errores": errores}
