# BodegaNube

## Integrantes

- Mateo Nogueira
- Pablo Rebolledo

## Descripción

Proyecto académico de microservicios con Java y Spring Boot para gestionar usuarios, órdenes, inventario y despacho de pedidos. Cada servicio es una aplicación independiente con su propia base de datos MySQL.

## Arquitectura

| Microservicio | Puerto | Base de datos | Ruta base |
| --- | --- | --- | --- |
| Inventario | 6767 | `inventario_db` | `/inventario` |
| Usuarios | 6768 | `usuarios_db` | `/usuarios` |
| Órdenes | 6769 | `ordenes_db` | `/ordenes` |
| Despacho | 6770 | `despacho_db` | `/despachos` |

Cada servicio expone `/actuator/health`, usado por los `HEALTHCHECK` de Docker, por los Target Groups del ALB y por el pipeline de CI/CD.

## Estructura del proyecto

```text
.
├── docker-compose.yml          # entorno local (Docker Compose)
├── docker-stack.yml            # despliegue en Docker Swarm
├── scripts/
│   ├── swarm-init.sh           # inicia el clúster (manager)
│   ├── swarm-join-worker.sh    # une un worker
│   └── deploy-stack.sh         # crea el secreto, construye y despliega
└── Services/
    ├── Inventario-service/
    ├── Usuarios-Service/
    ├── Ordenes-service/
    └── Despacho-Service/
```

Cada servicio tiene su propio `pom.xml`, `Dockerfile`, `.dockerignore` y `src/` con las capas `controller`, `service`, `repository` y `model`.

## Requisitos

- Java 17 o superior
- Docker Desktop o Docker Engine 24+ con el plugin Compose
- MySQL 8 solo si se ejecuta sin Docker
- Bash (Git Bash, WSL o Linux) para los scripts de Swarm

## Ejecución local sin Docker

Cada microservicio se ejecuta y prueba por separado desde su propia carpeta:

```powershell
.\mvnw.cmd spring-boot:run
.\mvnw.cmd test
```

Las pruebas usan H2 en memoria y no necesitan una instancia MySQL.

## Ejecución con Docker Compose

```powershell
docker compose up -d --build   # construye las imágenes y levanta todo
docker compose ps              # estado de los contenedores
docker compose logs -f         # logs
docker compose down            # detiene los contenedores (conserva los datos)
docker compose down -v         # detiene y borra también las bases de datos
```

| Servicio | URL |
| --- | --- |
| Inventario | http://localhost:6767/inventario |
| Usuarios | http://localhost:6768/usuarios |
| Órdenes | http://localhost:6769/ordenes |
| Despacho | http://localhost:6770/despachos |

## Despliegue en Docker Swarm

### 1. Preparar los nodos

Requisitos del clúster:

- 2 o más máquinas con Docker instalado (por ejemplo, 1 manager + 1 worker en EC2).
- Misma red y puertos abiertos **solo entre los nodos**: `2377/tcp` (administración), `7946/tcp+udp` (gossip) y `4789/udp` (red overlay).
- No es necesario abrir los puertos de las aplicaciones entre nodos: Swarm enruta el tráfico con routing mesh.

### 2. Iniciar el manager

En el nodo manager:

```bash
./scripts/swarm-init.sh 10.0.1.15
```

El argumento es la IP privada del manager. El script ejecuta `docker swarm init` y muestra los tokens de manager y worker.

### 3. Unir los workers

En cada nodo worker, con el token entregado por el manager:

```bash
SWARM_TOKEN=<TOKEN_WORKER> ./scripts/swarm-join-worker.sh 10.0.1.15
```

Verificar desde el manager:

```bash
docker node ls
```

### 4. Desplegar el stack

Desde el manager, en la raíz del repositorio:

```bash
DB_PASSWORD=1234 ./scripts/deploy-stack.sh
```

El script:

1. Crea el secreto `db_password` si no existe.
2. Construye las 4 imágenes (`bodega/<servicio>:latest`).
3. Ejecuta `docker stack deploy -c docker-stack.yml bodega`.

Si las imágenes están en un registro (GHCR/ECR), usar:

```bash
IMAGE_PREFIX=<usuario>/bodega IMAGE_TAG=<sha> ./scripts/deploy-stack.sh
```

> En un clúster multi-nodo las imágenes deben estar publicadas en un registro y los nodos deben poder descargarlas. Con un solo nodo alcanza con construirlas localmente.

Verificar el despliegue:

```bash
docker stack services bodega
docker service ps bodega_ordenes-service
docker service logs -f bodega_ordenes-service
```

### 5. Escalar réplicas

```bash
docker service scale bodega_ordenes-service=4
docker service scale bodega_ordenes-service=2
docker service ls
```

Los servicios publican sus puertos en modo `ingress`, por lo que el tráfico se reparte entre las réplicas.

### 6. Actualizar una imagen

```bash
IMAGE_PREFIX=<usuario>/bodega IMAGE_TAG=<nuevo-sha> ./scripts/deploy-stack.sh
```

`update_config` aplica los cambios de a una réplica por vez con `order: start-first`, y `failure_action: rollback` revierte si la nueva versión no levanta.

### 7. Secretos

La contraseña de MySQL se guarda en el secreto `db_password`, no en el repositorio:

- MySQL la lee con `MYSQL_ROOT_PASSWORD_FILE`.
- Cada microservicio la lee en su `ENTRYPOINT` desde `/run/secrets/db_password`.

Los secretos de Swarm son inmutables. Para rotarla:

```bash
printf '%s' 'NUEVA_CLAVE' | docker secret create db_password_v2 -
# actualizar la referencia en docker-stack.yml y volver a desplegar
```

### 8. Limpiar el clúster

```bash
docker stack rm bodega
docker secret rm db_password
docker swarm leave --force    # en cada nodo que se quiera sacar
```

## Mensajería asíncrona (SQS)

`ordenes-service` publica el evento `OrdenCreada` en la cola `ordenes-eventos` cada vez que se crea una orden.

- Se configura con `ORDENES_SQS_QUEUE_URL` y `AWS_REGION`.
- Si `ORDENES_SQS_QUEUE_URL` está vacío (por ejemplo en local o en los tests), el publicador queda deshabilitado y no se crea ningún cliente AWS.
- Un fallo al publicar se registra en el log y **no** impide que la orden quede creada.
- Mensaje: `{ "evento": "OrdenCreada", "ordenId", "clienteId", "estado", "totalItems", "creadaEn" }` con el atributo `eventType=OrdenCreada`.

La cola se crea desde el pipeline (`aws sqs create-queue`) y la consume la función Lambda de `serverless/`.

## CI/CD con GitHub Actions

El workflow `.github/workflows/ci-cd.yml` se ejecuta en cada push o pull request a `main` y `develop`.

| Job | Qué hace |
| --- | --- |
| `build-test` | Matriz de los 4 servicios: `mvn -B clean verify` y sube el JAR como artefacto |
| `docker` | Construye y publica las 4 imágenes en GitHub Container Registry (GHCR) usando `GITHUB_TOKEN`, con tag = SHA del commit y `latest` |
| `deploy` | Solo en push a `main`: crea la cola SQS, publica los JAR y el stack en S3, y despliega en Swarm vía SSM |

### Secrets del repositorio

| Secret | Valor |
| --- | --- |
| `AWS_ACCESS_KEY_ID` | Credenciales temporales de AWS Academy |
| `AWS_SECRET_ACCESS_KEY` | Credenciales temporales de AWS Academy |
| `AWS_SESSION_TOKEN` | Credenciales temporales de AWS Academy |

Las imágenes se publican en **GHCR** (`ghcr.io/<usuario>/bodega/<servicio>`) con el `GITHUB_TOKEN` del propio workflow, por lo que **no se necesitan secrets de Docker Hub**.

> La primera vez, entra a GitHub → **Packages** → cada imagen → **Package settings** → **Change visibility** → **Public**. Así las EC2 pueden descargarlas sin credenciales.

### Variables del repositorio

| Variable | Ejemplo |
| --- | --- |
| `AWS_REGION` | `us-east-1` |
| `S3_BUCKET` | `bodega-ep3-apellido` |
| `EC2_INSTANCE_ID` | `i-0123456789abcdef0` (instancia manager) |
| `QUEUE_NAME` | `ordenes-eventos` |
| `HEALTH_URL` | `https://<api-id>.execute-api.us-east-1.amazonaws.com/inventario` |

### Requisitos en la instancia manager

- Docker instalado y el nodo como manager del clúster.
- `amazon-ssm-agent` activo y la instancia **Online** en Fleet Manager.
- Rol de instancia con permisos `ssm`, `s3:GetObject` sobre `stack/*` y `releases/*`.
- Acceso a `ghcr.io` (las imágenes son públicas si el paquete se marca como público).

> Mientras no exista el API Gateway, `HEALTH_URL` puede apuntar temporalmente a `http://<IP_PUBLICA_MANAGER>:6767/actuator/health`. Cuando el backend quede cerrado al público, debe apuntar sí o sí a la Invoke URL del Gateway.

## Endpoints principales

| Servicio | Operaciones |
| --- | --- |
| Inventario | `POST/GET /inventario`, `GET/PUT/DELETE /inventario/{id}` |
| Usuarios | `POST/GET /usuarios`, `GET/PUT/DELETE /usuarios/{id}` |
| Órdenes | `POST/GET /ordenes`, `GET/PUT/DELETE /ordenes/{id}`, `GET /ordenes/cliente/{clienteId}` |
| Despacho | `POST/GET /despachos`, `GET /despachos/{id}`, `GET /despachos/orden/{ordenId}`, `PATCH /despachos/{id}/estado` |

Todos los servicios exponen además `GET /actuator/health`.

El flujo de despacho inicial es `PENDIENTE -> EN_PICKING -> PREPARADO -> EN_TRANSITO -> ENTREGADO`; desde `PENDIENTE`, `EN_PICKING` o `PREPARADO` también se permite `CANCELADO`. Las transiciones no válidas responden con HTTP 409.

Los IDs de clientes, productos y órdenes se guardan como referencias. Los servicios todavía no se llaman entre sí ni comprueban que esos IDs existan en los otros servicios.

## Variables de entorno

| Variable | Uso | Valor por defecto |
| --- | --- | --- |
| `INVENTARIO_DB_URL` | JDBC de inventario | `jdbc:mysql://localhost:3306/inventario_db` |
| `USUARIOS_DB_URL` | JDBC de usuarios | `jdbc:mysql://localhost:3306/usuarios_db` |
| `ORDENES_DB_URL` | JDBC de órdenes | `jdbc:mysql://localhost:3306/ordenes_db` |
| `DESPACHO_DB_URL` | JDBC de despacho | `jdbc:mysql://localhost:3306/despacho_db` |
| `DB_USERNAME` | Usuario de MySQL | `root` |
| `DB_PASSWORD` | Contraseña de MySQL | `1234` |
| `SERVER_PORT` | Puerto del servicio | según servicio |
| `JAVA_OPTS` | Opciones de la JVM | `-XX:MaxRAMPercentage=75 ...` |

## Solución de problemas

| Síntoma | Causa probable | Solución |
| --- | --- | --- |
| `docker stack deploy` falla con `secret db_password not found` | El secreto no existe | Ejecutar `scripts/deploy-stack.sh` o crearlo con `docker secret create` |
| Servicio en `0/2` con `no suitable node` | Las BD están fijadas al manager | Verificar `docker node ls` y que el manager esté `Ready` |
| Servicio reiniciándose | MySQL aún no está listo | Revisar `docker service logs`; la app reintenta por `restart_policy` |
| `Dockerfile` no encuentra el JAR | El `package` falló | Ejecutar `mvn -B clean verify` en el servicio |
| Health check en `unhealthy` | Actuator no responde | Probar `curl http://localhost:6767/actuator/health` |
| Worker no aparece | Puertos 2377/7946/4789 cerrados | Abrirlos solo entre los nodos |

## Tecnologías

Java 17, Spring Boot, Maven, Spring Web, Spring Data JPA, Spring Boot Actuator, MySQL, H2 para pruebas, Docker, Docker Compose, Docker Swarm, Git y Postman.
