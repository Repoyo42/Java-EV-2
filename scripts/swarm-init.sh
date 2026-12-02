#!/usr/bin/env bash
# Inicializa el nodo actual como manager del clúster Docker Swarm.
#
# Uso:
#   ./scripts/swarm-init.sh                 # detecta la IP automáticamente
#   ./scripts/swarm-init.sh 10.0.1.15       # IP privada del manager (recomendado en AWS)
set -euo pipefail

ADVERTISE_ADDR="${1:-}"
if [ -z "$ADVERTISE_ADDR" ]; then
  ADVERTISE_ADDR="$(hostname -I | awk '{print $1}')"
fi

if ! docker info >/dev/null 2>&1; then
  echo "ERROR: Docker no está corriendo o no tienes permisos." >&2
  exit 1
fi

if [ "$(docker info --format '{{.Swarm.LocalNodeState}}')" = "active" ]; then
  echo "Este nodo ya pertenece a un clúster Swarm."
else
  echo "Inicializando Swarm con advertise-addr=${ADVERTISE_ADDR} ..."
  docker swarm init --advertise-addr "$ADVERTISE_ADDR"
fi

echo
echo "=== Tokens del clúster ==="
echo "Manager: docker swarm join-token -q manager"
docker swarm join-token -q manager
echo
echo "Worker:  docker swarm join-token -q worker"
WORKER_TOKEN="$(docker swarm join-token -q worker)"
echo "$WORKER_TOKEN"
echo
echo "En cada worker ejecuta:"
echo "  SWARM_TOKEN=${WORKER_TOKEN} ./scripts/swarm-join-worker.sh ${ADVERTISE_ADDR}"
