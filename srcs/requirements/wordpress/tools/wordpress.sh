#!/bin/bash
set -e

WEB_ROOT="/var/www/html"
mkdir -p "$WEB_ROOT"
cd "$WEB_ROOT"

# 1. Wait for MariaDB to be fully responsive
echo "Waiting for MariaDB connection..."
until mariadb -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -p"$DB_PASSWORD" -e "SELECT 1;" >/dev/null 2>&1; do
    sleep 2
done
echo "MariaDB is ready."

# 2. Download WordPress core files if missing
if [ ! -f "wp-config.php" ]; then
    echo "Downloading WordPress core..."
    wp core download --allow-root

    echo "Creating wp-config.php..."
    wp config create \
        --dbname="$DB_NAME" \
        --dbuser="$DB_USER" \
        --dbpass="$DB_PASSWORD" \
        --dbhost="$DB_HOST":$DB_PORT \
        --allow-root

    echo "Installing WordPress site and creating admin user..."
    wp core install \
        --url="https://$DOMAIN_NAME" \
        --title="$WP_TITLE" \
        --admin_user="$WP_ADMIN_USER" \
        --admin_password="$WP_ADMIN_PASSWORD" \
        --admin_email="$WP_ADMIN_EMAIL" \
        --skip-email \
        --allow-root

    echo "Creating secondary standard user..."
    wp user create "$WP_USER" "$WP_EMAIL" \
        --role=author \
        --user_pass="$WP_PASSWORD" \
        --allow-root

    # Set ownership for NGINX/PHP-FPM access
    chown -R www-data:www-data "$WEB_ROOT"
    echo "WordPress automation completed successfully."
else
    echo "WordPress is already configured. Skipping setup."
fi

echo "Starting PHP-FPM..."
exec "$@"
