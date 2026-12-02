#!/usr/bin/env bash
# Crea el secreto de BD (si no existe), construye las 4 imágenes y despliega el stack.
#
# Uso:
#   DB_PASSWORD=1234 ./scripts/deploy-stack.sh
#   IMAGE_PREFIX=usuario/bodega IMAGE_TAG=sha-abc123 ./scripts/deploy-stack.sh
#
# Variables:
#   STACK_NAME    nombre del stack            (por defecto: bodega)
#   IMAGE_PREFIX  prefijo de las imágenes     (por defecto: bodega)
#   IMAGE_TAG     etiqueta de las imágenes    (por defecto: latest)
#   DB_PASSWORD   contraseña de MySQL         (por defecto: 1234)
set -euo pipefail

STACK_NAME="${STACK_NAME:-bodega}"
IMAGE_PREFIX="${IMAGE_PREFIX:-bodega}"
IMAGE_TAG="${IMAGE_TAG:-latest}"
DB_PASSWORD="${DB_PASSWORD:-1234}"
SECRET_NAME="db_password"

cd "$(dirname "$0")/.."

if [ "$(docker info --format '{{.Swarm.LocalNodeState}}' 2>/dev/null || echo inactive)" != "active" ]; then
  echo "ERROR: este nodo no es parte de un clúster Swarm. Ejecuta scripts/swarm-init.sh primero." >&2
  exit 1
fi

echo "==> Secreto ${SECRET_NAME}"
if docker secret inspect "$SECRET_NAME" >/dev/null 2>&1; then
  echo "    ya existe, se reutiliza (los secretos de Swarm son inmutables)."
else
  printf '%s' "$DB_PASSWORD" | docker secret create "$SECRET_NAME" -
  echo "    creado."
fi

echo "==> Construyendo imágenes"
for service in Inventario-service Usuarios-Service Ordenes-service Despacho-Service; do
  image_name="$(echo "$service" | tr '[:upper:]' '[:lower:]')"
  echo "    ${IMAGE_PREFIX}/${image_name}:${IMAGE_TAG}"
  docker build -t "${IMAGE_PREFIX}/${image_name}:${IMAGE_TAG}" "Services/${service}"
done

echo "==> Desplegando stack ${STACK_NAME}"
IMAGE_PREFIX="$IMAGE_PREFIX" IMAGE_TAG="$IMAGE_TAG" \
  docker stack deploy -c docker-stack.yml --with-registry-auth "$STACK_NAME"

echo "==> Estado de los servicios"
docker stack services "$STACK_NAME"

cat <<EOF

Listo. Comandos útiles:
  docker stack services ${STACK_NAME}
  docker service logs -f ${STACK_NAME}_ordenes-service
  docker service scale ${STACK_NAME}_ordenes-service=4
  docker stack rm ${STACK_NAME}
EOF
