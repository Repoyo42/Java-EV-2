# syntax=docker/dockerfile:1

# ---------- Etapa 1: compilación ----------
FROM maven:3.9.9-eclipse-temurin-17 AS build
WORKDIR /app

# Se copia primero el pom para aprovechar la caché de dependencias
COPY pom.xml .
RUN mvn -B -q dependency:go-offline

COPY src ./src
# Las pruebas se ejecutan en el pipeline de CI, no al construir la imagen
RUN mvn -B -q clean package -DskipTests

# ---------- Etapa 2: ejecución ----------
FROM eclipse-temurin:17-jre

LABEL org.opencontainers.image.title="inventario-service" \
      org.opencontainers.image.description="Microservicio de inventario - BodegaNube" \
      org.opencontainers.image.authors="BodegaNube"

# curl para el HEALTHCHECK; usuario sin privilegios para ejecutar la app
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 1001 spring \
    && useradd --system --uid 1001 --gid spring --shell /usr/sbin/nologin spring

WORKDIR /app

COPY --from=build --chown=spring:spring /app/target/*.jar app.jar

ENV JAVA_OPTS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError -Djava.awt.headless=true" \
    SERVER_PORT=6767

USER spring:spring

EXPOSE 6767

HEALTHCHECK --interval=30s --timeout=5s --start-period=90s --retries=3 \
    CMD curl -fsS "http://127.0.0.1:${SERVER_PORT}/actuator/health" || exit 1

# Si existe el secreto de Docker Swarm, se usa como contraseña de la BD
ENTRYPOINT ["/bin/sh", "-c", "if [ -f /run/secrets/db_password ]; then DB_PASSWORD=\"$(cat /run/secrets/db_password)\"; export DB_PASSWORD; fi; exec java $JAVA_OPTS -jar app.jar"]
