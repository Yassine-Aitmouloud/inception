#!/bin/bash
mkdir -p /run/mysqld
chown mysql:mysql /run/mysqld

# Start the database temporarily in the background to configure it
service mariadb start

# Wait a few seconds for MariaDB to fully wake up before sending commands
sleep 3

# Create the database and user using the CORRECT variables from .env
mariadb -e "CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`;"
mariadb -e "CREATE USER IF NOT EXISTS \`${DB_USER}\`@'%' IDENTIFIED BY '${DB_PASSWORD}';"
mariadb -e "GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO \`${DB_USER}\`@'%';"
mariadb -e "FLUSH PRIVILEGES;"

# Shut down the temporary background service
service mariadb stop

# Launch the database permanently in the foreground
exec mysqld_safe

