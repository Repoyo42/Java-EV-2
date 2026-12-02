# Lambda `notificar-despacho`

Función serverless (FaaS) que consume los eventos `OrdenCreada` publicados por
`ordenes-service` en la cola SQS `ordenes-eventos` y deja trazabilidad en
CloudWatch Logs.

## Estructura

```text
serverless/notificar-despacho/
├── handler.py        # código de la función (solo stdlib)
├── template.yaml     # plantilla SAM con el trigger SQS
└── sample_event.json # evento de prueba para ejecución local
```

## Qué hace

Por cada mensaje:

1. Lee el cuerpo JSON del evento.
2. Registra `ordenId`, `clienteId`, `estado` y `totalItems`.
3. Devuelve un resumen `{ "procesados": n, "errores": m }`.

Un mensaje inválido se registra como error y no detiene el resto del lote.

## Requisitos

- AWS CLI configurada (Learner Lab).
- [AWS SAM CLI](https://docs.aws.amazon.com/serverless-application-model/latest/developerguide/install-sam-cli.html).
- La cola `ordenes-eventos` ya creada (la crea el pipeline de GitHub Actions).

## Despliegue

```bash
# 1. Obtener el ARN de la cola
QUEUE_URL=$(aws sqs get-queue-url --queue-name ordenes-eventos --query QueueUrl --output text)
QUEUE_ARN=$(aws sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' --output text)

# 2. Construir y desplegar
sam build
sam deploy --guided \
  --stack-name bodega-lambda \
  --parameter-overrides QueueArn="$QUEUE_ARN"
```

En el asistente: región `us-east-1`, confirmar cambios con `y`, y aceptar los
valores por defecto.

Después del despliegue, la cola dispara la función automáticamente
(`BatchSize=5`, ventana de 5 segundos).

## Prueba

### Local (sin AWS)

```bash
sam local invoke -e sample_event.json
```

Requiere Docker corriendo.

### En AWS

```bash
# Enviar un mensaje de prueba a la cola
aws sqs send-message \
  --queue-url "$QUEUE_URL" \
  --message-body '{"evento":"OrdenCreada","ordenId":99,"clienteId":1,"estado":"PENDIENTE","totalItems":3}'

# Ver los logs de la función
aws logs tail /aws/lambda/bodega-consumer --follow
```

También sirve crear una orden real por el API Gateway y revisar los logs.

## Variables de entorno

| Variable | Valor | Uso |
| --- | --- | --- |
| `LOG_LEVEL` | `INFO` | Nivel de logging |

## Permisos

La plantilla usa `AWSLambdaBasicExecutionRole` (escritura en CloudWatch Logs).
El permiso para leer de SQS lo agrega SAM al crear el event source mapping.

## Limpieza

```bash
sam delete --stack-name bodega-lambda
```
