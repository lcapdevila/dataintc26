#!/bin/bash
# Levanta el origen MySQL del pipeline: MySQL 8.4 en Docker con el dataset
# Maven Fuzzy Factory (los CSV originales de Kaggle, copiados en GitHub).
#
# Uso (desde la raíz del repo):  source .env && bash mysql/setup_mysql.sh
#
# - Puerto publicado solo en 127.0.0.1:3306 (no queda expuesto en la red).
# - El contenedor se conecta a la red Docker "kind" para que Airbyte (que corre
#   en un cluster kind creado por abctl) lo alcance con el host "mff-mysql".
set -euo pipefail

: "${MYSQL_ROOT_PASSWORD:?Falta MYSQL_ROOT_PASSWORD (source .env)}"
: "${MYSQL_AIRBYTE_PASSWORD:?Falta MYSQL_AIRBYTE_PASSWORD (source .env)}"

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DATA_DIR="${MFF_DATA_DIR:-$REPO_DIR/mysql/data}"
BASE_URL="https://raw.githubusercontent.com/Bidisha1007/Maven_Fuzzy_Factory_BI_Analytics/master/Dataset/Raw%20Data/Original%20Maven%20Fuzzy%20Factory%20CSV%20datasets"

mkdir -p "$DATA_DIR"
for table in products website_sessions website_pageviews orders order_items order_item_refunds; do
    if [ ! -s "$DATA_DIR/$table.csv" ]; then
        echo "Descargando $table.csv"
        curl -sfL -o "$DATA_DIR/$table.csv" "$BASE_URL/$table.csv"
    fi
done

docker run -d \
    --name mff-mysql \
    --restart unless-stopped \
    -p 127.0.0.1:3306:3306 \
    -e MYSQL_ROOT_PASSWORD \
    -e MYSQL_AIRBYTE_USER \
    -e MYSQL_AIRBYTE_PASSWORD \
    -v mff-mysql-data:/var/lib/mysql \
    -v "$REPO_DIR/mysql/init:/docker-entrypoint-initdb.d:ro" \
    -v "$REPO_DIR/mysql/sql:/sql:ro" \
    -v "$DATA_DIR:/import:ro" \
    mysql:8.4 \
    --local-infile=1

docker network connect kind mff-mysql

echo "Esperando la carga inicial (1–3 minutos)..."
# El entrypoint carga los datos con un servidor temporal y después lo reinicia;
# el mensaje "ready for connections" en el puerto 3306 marca el arranque final.
for _ in $(seq 1 120); do
    if [ "$(docker inspect -f '{{.State.Restarting}}' mff-mysql)" = "true" ]; then
        echo "El contenedor se está reiniciando: revisar 'docker logs mff-mysql'" >&2
        exit 1
    fi
    docker logs mff-mysql 2>&1 | grep -q "port: 3306  MySQL Community Server" && break
    sleep 5
done
docker exec mff-mysql mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -t -e "
    select 'website_sessions' as tabla, count(*) as filas from maven_fuzzy_factory.website_sessions union all
    select 'website_pageviews', count(*) from maven_fuzzy_factory.website_pageviews union all
    select 'orders', count(*) from maven_fuzzy_factory.orders union all
    select 'order_items', count(*) from maven_fuzzy_factory.order_items union all
    select 'order_item_refunds', count(*) from maven_fuzzy_factory.order_item_refunds union all
    select 'products', count(*) from maven_fuzzy_factory.products" 2>/dev/null
