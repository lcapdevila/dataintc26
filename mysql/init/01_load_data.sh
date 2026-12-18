#!/bin/bash
# Crea las tablas y carga los CSV. Usa LOAD DATA LOCAL (lo lee el cliente), así
# /import puede montarse en solo lectura.
set -euo pipefail
mysql --local-infile=1 -uroot -p"$MYSQL_ROOT_PASSWORD" < /sql/schema_and_data.sql
