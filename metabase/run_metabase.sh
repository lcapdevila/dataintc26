#!/bin/bash
# Levanta Metabase local con el driver DuckDB de MotherDuck.
#
# Es la misma combinación que la imagen ghcr.io/motherduckdb/metabase-duckdb:0.65.10-duckdb2.0.1.0
# (Metabase 0.65.10 + driver DuckDB 2.0.1.0), pero corriendo el JAR con Java 21:
# ocupa unos 800 MB en lugar de ~2 GB de la imagen. Con espacio suficiente, la
# alternativa de la clase es:
#   docker run -d --name metabase_duckdb -p 3000:3000 -v metabase-data:/metabase.db \
#     ghcr.io/motherduckdb/metabase-duckdb:0.65.10-duckdb2.0.1.0
#
# Uso (desde la raíz del repo): bash metabase/run_metabase.sh   → http://localhost:3000
set -euo pipefail

METABASE_VERSION="0.65.10"
DRIVER_VERSION="2.0.1.0"
DIR="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$DIR/bin" "$DIR/plugins" "$DIR/data"

[ -s "$DIR/bin/metabase-$METABASE_VERSION.jar" ] || curl -fL -o "$DIR/bin/metabase-$METABASE_VERSION.jar" \
    "https://downloads.metabase.com/v$METABASE_VERSION/metabase.jar"
[ -s "$DIR/plugins/duckdb.metabase-driver.jar" ] || curl -fL -o "$DIR/plugins/duckdb.metabase-driver.jar" \
    "https://github.com/motherduckdb/metabase_duckdb_driver/releases/download/$DRIVER_VERSION/duckdb.metabase-driver.jar"

export MB_DB_FILE="$DIR/data/metabase.db"   # base interna de Metabase (H2), no se versiona
export MB_PLUGINS_DIR="$DIR/plugins"
export MB_JETTY_HOST="127.0.0.1"
export MB_JETTY_PORT="3000"
# La primera conexión a MotherDuck desde la JVM tarda más que los 10 s por defecto
export MB_DB_CONNECTION_TIMEOUT_MS="60000"
exec java -Xmx1536m --add-opens java.base/java.nio=ALL-UNNAMED -jar "$DIR/bin/metabase-$METABASE_VERSION.jar"
