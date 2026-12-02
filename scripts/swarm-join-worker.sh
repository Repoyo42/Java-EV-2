#!/usr/bin/env bash
# Une el nodo actual como worker al clúster Swarm.
#
# Uso (el token se obtiene en el manager con: docker swarm join-token -q worker):
#   SWARM_TOKEN=<token> ./scripts/swarm-join-worker.sh <IP_O_DNS_DEL_MANAGER> [puerto]
set -euo pipefail

MANAGER_HOST="${1:-}"
PORT="${2:-2377}"
TOKEN="${SWARM_TOKEN:-}"

if [ -z "$MANAGER_HOST" ]; then
  echo "Uso: SWARM_TOKEN=<token> $0 <IP_O_DNS_DEL_MANAGER> [puerto]" >&2
  exit 1
fi

if [ -z "$TOKEN" ]; then
  echo "ERROR: falta la variable SWARM_TOKEN." >&2
  echo "En el manager ejecuta: docker swarm join-token -q worker" >&2
  exit 1
fi

if [ "$(docker info --format '{{.Swarm.LocalNodeState}}')" = "active" ]; then
  echo "Este nodo ya pertenece a un clúster Swarm. Para reiniciar: docker swarm leave --force"
  exit 0
fi

docker swarm join --token "$TOKEN" "${MANAGER_HOST}:${PORT}"

echo "Worker unido correctamente. Verifícalo en el manager con: docker node ls"
