# Inception — Developer Documentation (`DEV_DOC.md`)

This technical documentation provides everything a software engineer or system administrator needs to understand, configure, develop, debug, and maintain the Inception infrastructure.

---

## Table of Contents

1. [Architectural Overview](#1-architectural-overview)
2. [Environment Setup from Scratch](#2-environment-setup-from-scratch)
   - [2.1 Prerequisites](#21-prerequisites)
   - [2.2 Host DNS Resolution (`/etc/hosts`)](#22-host-dns-resolution-etchosts)
   - [2.3 Configuration Files & Secrets (`.env`)](#23-configuration-files--secrets-env)
   - [2.4 Host Storage Directory Preparation](#24-host-storage-directory-preparation)
3. [Building & Launching the Infrastructure](#3-building--launching-the-infrastructure)
   - [3.1 Build & Launch with Makefile](#31-build--launch-with-makefile)
   - [3.2 Build & Launch with Native Docker Compose](#32-build--launch-with-native-docker-compose)
   - [3.3 Startup Sequence & Inter-Service Dependencies](#33-startup-sequence--inter-service-dependencies)
4. [Container, Volume & Network Management Commands](#4-container-volume--network-management-commands)
   - [4.1 Makefile Target Reference](#41-makefile-target-reference)
   - [4.2 Inspecting Running Services](#42-inspecting-running-services)
   - [4.3 Accessing Container Shells](#43-accessing-container-shells)
   - [4.4 Viewing Real-Time Logs](#44-viewing-real-time-logs)
   - [4.5 Network Inspection & Port Isolation Verification](#45-network-inspection--port-isolation-verification)
   - [4.6 Volume Inspection & Data Auditing](#46-volume-inspection--data-auditing)
5. [Data Persistence Architecture & Storage Layout](#5-data-persistence-architecture--storage-layout)
   - [5.1 Storage Locations & Bind Mounts](#51-storage-locations--bind-mounts)
   - [5.2 How Persistence Works Across Container Lifecycles](#52-how-persistence-works-across-container-lifecycles)
   - [5.3 File Permissions and UID/GID Mappings](#53-file-permissions-and-uidgid-mappings)
   - [5.4 Resetting Persistent Data](#54-resetting-persistent-data)
6. [Developer Verification & Testing Playbook](#6-developer-verification--testing-playbook)
   - [6.1 TLS/SSL Handshake & Protocols Test](#61-tlsssl-handshake--protocols-test)
   - [6.2 Port Isolation Verification](#62-port-isolation-verification)
   - [6.3 Database Connectivity & Integrity Test](#63-database-connectivity--integrity-test)
   - [6.4 FastCGI & PHP-FPM Execution Verification](#64-fastcgi--php-fpm-execution-verification)
7. [Troubleshooting Common Issues](#7-troubleshooting-common-issues)

---

## 1. Architectural Overview

The Inception project orchestrates a multi-container LEMP-like stack (Linux, NGINX, MariaDB, PHP/WordPress) running on **Debian Bookworm**.

```
                           +------------------------------------+
                           |             Host Machine           |
                           |       (Domain: yaaitmou.42.fr)     |
                           +-----------------+------------------+
                                             |
                                    HTTPS Port 443
                                             |
                                             v
                           +-----------------+------------------+
                           |         NGINX Container            |
                           |   (TLSv1.2 / TLSv1.3 Termination)  |
                           +--------+-----------------+---------+
                                    |                 |
             Mounts wordpress_data  |                 | FastCGI (Port 9000)
             (/var/www/html)        |                 v
                                    |     +-----------+---------+
                                    |     | WordPress Container |
                                    |     |     (PHP-FPM 8.2)   |
                                    |     +-----------+---------+
                                    |                 |
                                    |                 | MySQL Protocol (Port 3306)
                                    |                 v
                                    |     +-----------+---------+
                                    |     |  MariaDB Container  |
                                    |     |  (Storage Engine)   |
                                    |     +-----------+---------+
                                    |                 |
                                    v                 v
                       +------------+----+       +----+------------+
                       | Host Directory  |       | Host Directory  |
                       |  .../wordpress  |       |   .../mariadb   |
                       +-----------------+       +-----------------+
```

### Key Architectural Constraints:
- **No Third-Party Images**: All Docker images (`nginx:v1`, `wordpress:v1`, `mariadb:v1`) are compiled from raw `debian:bookworm` base images.
- **Single Host Ingress**: Only **port 443 (HTTPS)** on NGINX is published to the host (`0.0.0.0:443:443`).
- **Internal Network**: All inter-service traffic runs on a private user-defined bridge network (`inception_net`). MariaDB (port 3306) and WordPress FastCGI (port 9000) are never exposed to the host machine.
- **Foreground Process Model**: Containers execute their primary daemon in the foreground as PID 1 (`nginx -g 'daemon off;'`, `/usr/sbin/php-fpm8.2 -F`, `mysqld_safe`) for proper UNIX signal propagation (`SIGTERM`, `SIGQUIT`).

---

## 2. Environment Setup from Scratch

### 2.1 Prerequisites

A development machine must meet the following software requirements:
- **Operating System**: Linux (Ubuntu 22.04+, Debian 12+, or compatible Linux distribution).
- **Docker Engine**: Version `24.0.0` or later.
- **Docker Compose Plugin**: Version `v2.0.0` or later (`docker compose` command syntax).
- **GNU Make**: Version `4.3` or later.
- **OpenSSL & cURL**: For TLS certificate verification and endpoint testing.
- **User Privileges**:
  - The current user must be added to the `docker` group to run Docker commands without `sudo`:
    ```bash
    sudo usermod -aG docker $USER
    newgrp docker
    ```
  - Sudo access is required to map `/etc/hosts` and to purge root-owned files during full cleanups.

---

### 2.2 Host DNS Resolution (`/etc/hosts`)

Because NGINX is configured with `server_name yaaitmou.42.fr;` and WordPress routes URLs through this domain, the domain name must resolve to loopback on the host machine.

Add the host mapping to `/etc/hosts`:

```bash
echo "127.0.0.1 yaaitmou.42.fr" | sudo tee -a /etc/hosts
```

Verify that local resolution works:
```bash
ping -c 1 yaaitmou.42.fr
# Expected: PING yaaitmou.42.fr (127.0.0.1) 56(84) bytes of data.
```

---

### 2.3 Configuration Files & Secrets (`.env`)

All sensitive database credentials, site URLs, and user accounts are injected at runtime through environment variables defined in `srcs/.env`. 

> **Security Rule**: The `.env` file contains production secrets and must **never** be checked into version control. Ensure it is listed in `.gitignore`.

#### Required Environment Variables

Create or configure `srcs/.env` with the following variables:

| Variable | Description | Example Value |
| :--- | :--- | :--- |
| `DOMAIN_NAME` | Domain name pointing to NGINX | `yaaitmou.42.fr` |
| `WP_TITLE` | WordPress website title | `Inception` |
| `WP_ADMIN_USER` | WordPress Administrator username | `supervisor` *(Cannot contain 'admin' or 'administrator')* |
| `WP_ADMIN_PASSWORD` | WordPress Administrator password | `AdminPass123!` |
| `WP_ADMIN_EMAIL` | WordPress Administrator email | `admin@example.com` |
| `WP_USER` | Secondary standard WordPress user | `yaaitmou` |
| `WP_PASSWORD` | Secondary user password | `UserPass123!` |
| `WP_EMAIL` | Secondary user email | `yaaitmou@student.1337.ma` |
| `DB_NAME` | MariaDB database name for WordPress | `wordpress_db` |
| `DB_USER` | MariaDB non-root username | `wp_user` |
| `DB_PASSWORD` | MariaDB non-root user password | `DBUserPass123!` |
| `DB_HOST` | Hostname of the MariaDB container | `mariadb` |
| `DB_PORT` | Port MariaDB listens on inside the network | `3306` |
| `DB_ROOT_PASSWORD` | MariaDB root administrator password | `RootPass123!` |

#### Template: `srcs/.env.example`
Developers can quickly bootstrap their environment by creating `srcs/.env`:

```env
DOMAIN_NAME=yaaitmou.42.fr

WP_TITLE=Inception

WP_ADMIN_USER=supervisor
WP_ADMIN_PASSWORD=adminpass123
WP_ADMIN_EMAIL=admin@student.42.fr

WP_USER=yaaitmou
WP_PASSWORD=Userpass123
WP_EMAIL=yaaitmou@student.1337.ma

DB_NAME=wordpress_db
DB_USER=wp_user
DB_PASSWORD=12345
DB_HOST=mariadb
DB_PORT=3306
DB_ROOT_PASSWORD=rootpass123
```

---

### 2.4 Host Storage Directory Preparation

The project persists database tables and CMS files to the host filesystem using Docker bind-mount volumes:
- MariaDB storage: `$(DATA_PATH)/mariadb`
- WordPress storage: `$(DATA_PATH)/wordpress`

Check the `DATA_PATH` definition in `Makefile` and `srcs/docker-compose.yml`:
- **Default path**: `/home/aniki/Desktop/data` *(or `/home/yaaitmou/data` depending on the host user environment)*.

To adapt the path for your user environment:
1. Update `DATA_PATH` in `Makefile`:
   ```makefile
   DATA_PATH = /home/<your-username>/data
   ```
2. Update the volume `device` paths in `srcs/docker-compose.yml`:
   ```yaml
   volumes:
     wordpress_data:
       driver: local
       driver_opts:
         type: none
         o: bind
         device: /home/<your-username>/data/wordpress

     mariadb_data:
       driver: local
       driver_opts:
         type: none
         o: bind
         device: /home/<your-username>/data/mariadb
   ```
3. Run `make prepare` to create the target directories with the correct permissions:
   ```bash
   make prepare
   ```

---

## 3. Building & Launching the Infrastructure

### 3.1 Build & Launch with Makefile

The root `Makefile` automates directory creation, image compilation, network setup, and service orchestration.

#### Build and Launch in Detached Mode
```bash
make
# or
make up
```
This command performs:
1. `prepare`: Recursively creates `$(DATA_PATH)/mariadb` and `$(DATA_PATH)/wordpress` on the host.
2. `docker compose -f srcs/docker-compose.yml up -d --build`:
   - Builds `mariadb:v1`, `wordpress:v1`, and `nginx:v1` from their respective Dockerfiles.
   - Instantiates the `inception_net` bridge network.
   - Mounts the host persistent volumes.
   - Launches containers in the background (`-d`).

---

### 3.2 Build & Launch with Native Docker Compose

Developers who wish to run Docker Compose directly without `make` can execute:

```bash
# 1. Create storage directories on the host
mkdir -p /home/aniki/Desktop/data/mariadb
mkdir -p /home/aniki/Desktop/data/wordpress

# 2. Build and start services from repository root
docker compose -f srcs/docker-compose.yml up -d --build
```

---

### 3.3 Startup Sequence & Inter-Service Dependencies

Services start in a coordinated order to prevent race conditions during database provisioning:

```
[1. MariaDB Container Starts]
       |
       v
  mariadb.sh starts temporary mysqld daemon
       |
  Creates database (${DB_NAME}) and user (${DB_USER})
       |
  Stops temporary service & executes mysqld_safe (PID 1)
       |
       +----------------------------+
                                    |
[2. WordPress Container Starts]     |
       |                            |
  wordpress.sh polls MariaDB <------+ (until connection succeeds on 3306)
       |
  Downloads WordPress core (WP-CLI) if wp-config.php absent
       |
  Creates wp-config.php & runs wp core install
       |
  Creates secondary user & fixes ownership to www-data:www-data
       |
  Executes php-fpm8.2 -F (PID 1)
       |
       +----------------------------+
                                    |
[3. NGINX Container Starts]         |
       |                            |
  Listens on 443 SSL <--------------+ (Reverse-proxies dynamic requests to wordpress:9000)
```

1. **MariaDB (`mariadb.sh`)**:
   - Creates `/run/mysqld` owned by `mysql:mysql`.
   - Starts MariaDB temporarily in the background via `service mariadb start`.
   - Executes SQL statements to initialize `DB_NAME`, create `DB_USER` allowed from `%`, grant all privileges, and flush privileges.
   - Halts the temporary daemon and launches `mysqld_safe` in the foreground.
2. **WordPress (`wordpress.sh`)**:
   - `depends_on: mariadb` starts MariaDB first.
   - Actively polls `mariadb -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -p"$DB_PASSWORD" -e "SELECT 1;"` until the database responds.
   - If `wp-config.php` does not exist:
     - Downloads WordPress core files via `wp core download --allow-root`.
     - Generates `wp-config.php` configured to use MariaDB.
     - Installs WordPress (`wp core install`) with administrator credentials.
     - Creates the secondary standard user (`wp user create`).
     - Adjusts filesystem ownership to `www-data:www-data`.
   - Replaces the shell with PHP-FPM (`exec /usr/sbin/php-fpm8.2 -F`).
3. **NGINX**:
   - Starts after WordPress (`depends_on: wordpress`).
   - Serves static assets directly from `/var/www/html` and passes PHP execution requests to `wordpress:9000` via FastCGI.

---

## 4. Container, Volume & Network Management Commands

### 4.1 Makefile Target Reference

The `Makefile` at the repository root contains standard targets:

| Command | Action Performed |
| :--- | :--- |
| `make` / `make all` | Creates host data directories and builds/starts all containers in the background. |
| `make prepare` | Creates the required host volume directories (`$(DATA_PATH)/mariadb` and `$(DATA_PATH)/wordpress`). |
| `make up` | Builds missing images and starts containers in detached mode (`-d --build`). |
| `make down` | Gracefully stops and removes all project containers and networks. |
| `make start` | Resumes existing stopped containers without rebuilding. |
| `make stop` | Pauses/stops active containers without removing them or their storage. |
| `make status` | Displays container status (`docker compose ps`). |
| `make logs` | Attaches to live, combined log output of all services (`docker compose logs -f`). |
| `make clean` | Executes `down` and prunes dangling images and unused build artifacts (`docker system prune -f`). |
| `make fclean` | Complete environment purge: stops all containers, prunes all images, volumes, networks, and wipes host data directories with `sudo rm -rf`. |
| `make re` | Performs a full reset (`fclean`) followed by a clean rebuild (`all`). |

---

### 4.2 Inspecting Running Services

To inspect container state, IP addresses, ports, and health:

```bash
# Check status of containers managed by the compose file
docker compose -f srcs/docker-compose.yml ps

# List all running containers on the host
docker ps

# Display real-time CPU, Memory, and I/O consumption
docker stats
```

---

### 4.3 Accessing Container Shells

Developers can execute interactive Bash shells inside any container for live debugging:

```bash
# Enter NGINX container
docker exec -it nginx /bin/bash

# Enter WordPress container
docker exec -it wordpress /bin/bash

# Enter MariaDB container
docker exec -it mariadb /bin/bash
```

#### Running In-Container Debugging Commands
- **Test NGINX Configuration**:
  ```bash
  docker exec -it nginx nginx -t
  ```
- **List WordPress Users via WP-CLI**:
  ```bash
  docker exec -it wordpress wp user list --allow-root --path=/var/www/html
  ```
- **Access MariaDB CLI Directly**:
  ```bash
  docker exec -it mariadb mariadb -u wp_user -p wordpress_db
  ```

---

### 4.4 Viewing Real-Time Logs

To follow output streams from all or individual services:

```bash
# Stream consolidated logs from all services
make logs

# Stream logs from a single container
docker logs -f nginx
docker logs -f wordpress
docker logs -f mariadb

# View the last 50 lines with timestamps
docker logs --tail 50 -t wordpress
```

---

### 4.5 Network Inspection & Port Isolation Verification

The network `inception_net` isolates container communication. To inspect connected containers and assigned IP addresses:

```bash
# List Docker networks
docker network ls

# Inspect inception_net configuration
docker network inspect srcs_inception_net
# (or inspect inception_net if launched with custom name)
```

To verify that **only port 443** is exposed to the host machine:
```bash
docker ps --format "table {{.Names}}\t{{.Ports}}\t{{.Status}}"
```
*Expected Output:*
```
NAMES       PORTS                                 STATUS
nginx       0.0.0.0:443->443/tcp, [::]:443->443/tcp Up
wordpress   9000/tcp                              Up
mariadb     3306/tcp                              Up
```
*Notice that ports `9000` and `3306` do not have host bindings (`0.0.0.0:...->`), proving complete port isolation.*

---

### 4.6 Volume Inspection & Data Auditing

To list and inspect the Docker volumes:

```bash
# List volumes
docker volume ls

# Inspect volume driver options and host binding path
docker volume inspect srcs_mariadb_data
docker volume inspect srcs_wordpress_data
```

---

## 5. Data Persistence Architecture & Storage Layout

### 5.1 Storage Locations & Bind Mounts

Data persistence is implemented using **Docker local bind mounts** declared under the `volumes` section of `srcs/docker-compose.yml`:

```yaml
volumes:
  wordpress_data:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/aniki/Desktop/data/wordpress

  mariadb_data:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/aniki/Desktop/data/mariadb
```

#### Mapping Table

| Logical Volume | Container Destination | Host Storage Path | Stored Artifacts |
| :--- | :--- | :--- | :--- |
| `mariadb_data` | `/var/lib/mysql` *(MariaDB)* | `$(DATA_PATH)/mariadb` | InnoDB system tables, database schemas, user privileges, WordPress tables (`wp_posts`, `wp_users`, etc.). |
| `wordpress_data` | `/var/www/html` *(WordPress & NGINX)* | `$(DATA_PATH)/wordpress` | WordPress PHP core files, `wp-config.php`, uploaded media (`wp-content/uploads/`), installed themes, plugins. |

---

### 5.2 How Persistence Works Across Container Lifecycles

1. **Volume Decoupling**: Docker containers are ephemeral by default; when a container is destroyed, its writable layer is discarded. However, any directory mounted through a volume points directly to a host directory node (`inode`).
2. **Re-Attachment on Restart**:
   - Running `make down` destroys the container instances.
   - The files on the host (`$(DATA_PATH)/*`) remain untouched.
   - Running `make up` recreates new containers from the same images and binds them back to the exact same host directories.
3. **Idempotent Initialization**:
   - `mariadb.sh` uses `CREATE DATABASE IF NOT EXISTS` and `CREATE USER IF NOT EXISTS`. Existing tables are preserved.
   - `wordpress.sh` explicitly checks:
     ```bash
     if [ ! -f "wp-config.php" ]; then
         # Runs installation
     else
         echo "WordPress is already configured. Skipping setup."
     fi
     ```
     Because `wp-config.php` persists on the host, the installation script will not overwrite an existing database or reset credentials on subsequent boots.

---

### 5.3 File Permissions and UID/GID Mappings

Because files inside bind mounts are shared between host and container kernels, user and group ownership must align with container processes:

- **MariaDB (`/var/lib/mysql`)**:
  - Inside the container, MariaDB runs as user `mysql` (`UID:GID` typically `105:106` or `999:999` in Debian).
  - Database files created on the host will be owned by this UID.
- **WordPress & NGINX (`/var/www/html`)**:
  - NGINX worker processes and PHP-FPM pool (`conf/www.conf`) execute as `www-data:www-data` (`UID 33`, `GID 33`).
  - `wordpress.sh` executes `chown -R www-data:www-data /var/www/html` to grant read/write access to WordPress for media uploads, plugin updates, and caching.

---

### 5.4 Resetting Persistent Data

If you need to reset the application to a pristine state (for example, to test fresh deployment or change `.env` database passwords):

```bash
# Complete wipe of containers, networks, images, and host directories
make fclean
```

> **Warning**: `make fclean` executes `sudo rm -rf $(DATA_PATH)/mariadb/*` and `sudo rm -rf $(DATA_PATH)/wordpress/*`. All blog posts, accounts, uploaded media, and custom configs will be permanently deleted.

To rebuild everything cleanly:
```bash
make re
```

---

## 6. Developer Verification & Testing Playbook

Run through this test suite to verify project compliance and health.

### 6.1 TLS/SSL Handshake & Protocols Test

The project requires TLSv1.2 or TLSv1.3 encryption. Older protocols (SSLv3, TLSv1.0, TLSv1.1) must be rejected.

```bash
# 1. Test supported TLSv1.2 (Should succeed with HTTP 200/301/302)
curl -I -k --tlsv1.2 --tls-max 1.2 https://yaaitmou.42.fr

# 2. Test supported TLSv1.3 (Should succeed)
curl -I -k --tlsv1.3 --tls-max 1.3 https://yaaitmou.42.fr

# 3. Test deprecated TLSv1.1 (Must FAIL / handshake error)
curl -I -k --tlsv1.1 --tls-max 1.1 https://yaaitmou.42.fr

# 4. Test deprecated TLSv1.0 (Must FAIL / handshake error)
curl -I -k --tlsv1.0 --tls-max 1.0 https://yaaitmou.42.fr
```

To inspect certificate parameters and cipher suites:
```bash
openssl s_client -connect yaaitmou.42.fr:443 -tls1_3
```

---

### 6.2 Port Isolation Verification

Ensure no container ports except NGINX `443` are reachable from outside Docker:

```bash
# Attempt direct TCP connection to MariaDB port 3306 on host (Must be refused)
nc -zv 127.0.0.1 3306

# Attempt direct TCP connection to WordPress FastCGI port 9000 on host (Must be refused)
nc -zv 127.0.0.1 9000

# Attempt TCP connection to NGINX HTTPS port 443 (Must succeed)
nc -zv 127.0.0.1 443
```

---

### 6.3 Database Connectivity & Integrity Test

Verify that MariaDB is functioning and populated with WordPress tables:

```bash
# Run SQL query from host through docker exec
docker exec -it mariadb mariadb -u wp_user -p12345 -e "SHOW TABLES IN wordpress_db;"
```
*Expected Output:* Tables such as `wp_commentmeta`, `wp_options`, `wp_posts`, `wp_users` should be listed.

---

### 6.4 FastCGI & PHP-FPM Execution Verification

Confirm that PHP code is being executed rather than served as plain text:

```bash
# Request the root page and verify that PHP generated HTML
curl -k https://yaaitmou.42.fr | grep -i "WordPress"
```

---

## 7. Troubleshooting Common Issues

### Issue 1: "Host name yaaitmou.42.fr could not be resolved"
- **Cause**: Missing host mapping in `/etc/hosts`.
- **Solution**:
  ```bash
  echo "127.0.0.1 yaaitmou.42.fr" | sudo tee -a /etc/hosts
  ```

---

### Issue 2: "Error establishing a database connection" on WordPress
- **Cause**: MariaDB did not finish initializing before WordPress attempted connection, or password mismatch in `.env`.
- **Solution**:
  1. Inspect MariaDB logs: `docker logs mariadb`
  2. Inspect WordPress logs: `docker logs wordpress`
  3. If passwords in `.env` were altered after first launch, database data must be purged:
     ```bash
     make fclean && make
     ```

---

### Issue 3: "Permission Denied" on Host Data Directories
- **Cause**: Host directory created with restrictive root permissions, preventing container users (`mysql` or `www-data`) from writing.
- **Solution**:
  Ensure directories exist before launching, or adjust permissions:
  ```bash
  sudo chown -R $USER:$USER /home/aniki/Desktop/data
  make
  ```

---

### Issue 4: "Port 443 already in use"
- **Cause**: Another web server (e.g., local Apache or Nginx service) is running on the host and binding port 443.
- **Solution**:
  Identify and stop the conflicting service on the host:
  ```bash
  sudo ss -tulpn | grep :443
  sudo systemctl stop nginx # or apache2
  make up
  ```

---

### Issue 5: Self-Signed Certificate Warning in Browser
- **Cause**: The SSL/TLS certificate was generated locally with OpenSSL and is not signed by a recognized Certificate Authority (CA).
- **Solution**:
  This is expected in local development. Click **"Advanced"** and choose **"Proceed to yaaitmou.42.fr (unsafe)"**.
