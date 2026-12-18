#!/bin/bash
# Usuario de solo lectura para Airbyte, como el airbyte_readonly de la clase.
set -euo pipefail
mysql -uroot -p"$MYSQL_ROOT_PASSWORD" <<SQL
CREATE USER IF NOT EXISTS '${MYSQL_AIRBYTE_USER}'@'%' IDENTIFIED BY '${MYSQL_AIRBYTE_PASSWORD}';
GRANT SELECT, SHOW VIEW ON maven_fuzzy_factory.* TO '${MYSQL_AIRBYTE_USER}'@'%';
FLUSH PRIVILEGES;
SQL
