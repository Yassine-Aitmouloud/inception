#!/bin/bash
set -e

mkdir -p /run/mysqld
chown -R mysql:mysql /run/mysqld

if [ ! -d "/var/lib/mysql/${DB_NAME}" ]; then

    service mariadb start

    echo "Waiting for MariaDB service to be ready..."
    until mariadb-admin ping --silent; do
        sleep 1
    done

    mariadb -e "CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`;"
    mariadb -e "CREATE USER IF NOT EXISTS \`${DB_USER}\`@'%' IDENTIFIED BY '${DB_PASSWORD}';"
    mariadb -e "GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO \`${DB_USER}\`@'%';"
    mariadb -e "FLUSH PRIVILEGES;"

    service mariadb stop

    while mariadb-admin ping --silent 2>/dev/null; do
        sleep 1
    done
fi

exec mysqld_safe