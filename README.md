*This project has been created as part of the 42 curriculum by [yaaitmou].*

# Inception

A multi-container virtualization project designed to build, configure, and orchestrate a secure web infrastructure using Docker, Docker Compose, and custom Debian-based services.

---

## Description

The goal of Inception is to deepen system administration and containerization knowledge by setting up an isolated, modular infrastructure from the ground up without relying on automated or pre-configured third-party application images.

The infrastructure consists of three distinct microservices running in isolated containers:
* **NGINX:** A web server configured as the single public-facing entrypoint, handling encrypted HTTPS requests via TLSv1.2 and TLSv1.3 on port 443.
* **WordPress + PHP-FPM:** The content management system executing dynamic PHP code over FastCGI on port 9000, decoupled from the web server.
* **MariaDB:** A relational database dedicated to WordPress data storage, listening exclusively on an internal port (6666) within a private container network.

### Docker Usage & Project Sources

Every service is built locally from scratch using minimal `Dockerfile` configurations based on Debian Bookworm. The project sources are organized cleanly under the `srcs/` directory:
* `srcs/docker-compose.yml`: Defines services, volume drivers, private networks, and container dependencies.
* `srcs/.env`: Centralizes runtime environment variables and secrets (passwords, usernames, domain names).
* `srcs/requirements/`: Contains individual build contexts, configuration templates (`nginx.conf`, `50-server.cnf`, `www.conf`), and initialization scripts (`mariadb.sh`, `wordpress.sh`).

### Main Design Choices

* **Single Ingress Vector:** Only port 443 on NGINX is published to the host. MariaDB and WordPress are completely inaccessible from outside the Docker virtual network.
* **Separation of Concerns:** NGINX handles static files and SSL/TLS termination, delegating dynamic execution to PHP-FPM.
* **Foreground Process Execution (PID 1):** All service daemons (`nginx`, `php-fpm`, `mysqld_safe`) run in the foreground to maintain container lifecycle integrity and enable clean signal handling (`SIGTERM`).
* **Host Persistence:** Application data and database tables are persisted via host bind mounts under `/home/yaaitmou/data/`.

---

### Architectural Comparisons

#### 1. Virtual Machines vs. Docker
* **Virtual Machines (Hypervisor Virtualization):**
  * Run on top of a hypervisor (Type-1 bare-metal or Type-2 hosted).
  * Each VM packages a complete guest operating system, including its own kernel, system drivers, and init system (`systemd`).
  * Emulates virtual hardware (CPU, NIC, disk controllers), resulting in substantial memory footprint, slower startup times (minutes), and CPU overhead for syscall translation.
* **Docker Containers (OS-Level Virtualization):**
  * Containers share the host Linux kernel directly.
  * Isolation is maintained via kernel primitives: Namespaces (isolating PIDs, network interfaces, mount points, IPC) and Control Groups / cgroups (enforcing CPU, memory, and I/O resource limits).
  * Containers execute as native processes on the host, achieving near-zero virtualization overhead, negligible memory footprint, and near-instantaneous startup (sub-second).

#### 2. Secrets vs. Environment Variables
* **Environment Variables (`.env`):**
  * Injected into the container's environment space upon process initialization via Docker Compose.
  * Straightforward to configure and manage across development environments.
  * Less secure in production: child processes can inherit them, they appear in plain text in process listings (`/proc/<pid>/environ`), and their values can be inspected using `docker inspect`.
* **Docker Secrets:**
  * Native secret management mechanisms (supported primarily in Docker Swarm or orchestrated environments like Kubernetes).
  * Secrets are encrypted in transit and at rest, then mounted directly into the container as in-memory temporary filesystems (`tmpfs` at `/run/secrets/<secret_name>`).
  * Secrets are never written to disk inside the container, cannot leak via `docker inspect`, and are inaccessible to processes that lack explicit file permissions.

#### 3. Docker Network vs. Host Network
* **Host Network (`network_mode: host`):**
  * Removes network namespace isolation between the container and the host machine.
  * The container binds directly to host network interfaces; port 80 in the container binds directly to port 80 on the host physical NIC.
  * Offers marginally lower network latency but introduces security risks and port collision hazards across running containers.
* **Docker Network (Bridge):**
  * Creates an isolated virtual bridge interface (e.g., `docker0` or user-defined bridge networks like `inception_net`).
  * Each container receives its own private IP address, routing table, and virtual ethernet pair (`veth`).
  * Enables embedded DNS resolution (allowing containers to communicate using service names such as `mariadb` and `wordpress`) while isolating ports behind internal NAT rules.

#### 4. Docker Volumes vs. Bind Mounts
* **Docker Managed Volumes:**
  * Storage directories managed entirely by the Docker daemon inside a dedicated host directory (typically `/var/lib/docker/volumes/<volume-name>/_data`).
  * Decoupled from the host directory structure; easily backed up, migrated, or shared across multiple containers via Docker CLI commands (`docker volume ls`, `docker volume rm`).
  * Isolated from direct, accidental user tampering on the host OS.
* **Bind Mounts:**
  * Maps an explicit, arbitrary directory or file from the host filesystem directly into the container's filesystem namespace.
  * Relies entirely on the host machine's directory layout and file permissions (e.g., `/home/yaaitmou/data/mariadb`).
  * High transparency: developers can view, modify, or debug files directly from the host system, but it creates a strict dependency on host directory structures.

---

## Instructions

### 1. Prerequisites
* Linux-based operating system (Debian/Ubuntu recommended).
* Docker Engine (v24.0+) and Docker Compose plugin (v2.0+).
* GNU Make and standard system utilities (`curl`, `openssl`).

### 2. Host DNS Configuration
The project domain must resolve locally to your loopback address. Add the entry to `/etc/hosts`:

```bash
echo "127.0.0.1 yaaitmou.42.fr" | sudo tee -a /etc/hosts
```

#            3. Build & Execution
All operations are managed via the root Makefile:

##      Build and start the infrastructure

make
# or
make up
Creates /home/yaaitmou/data/{mariadb,wordpress}, builds container images, initializes networks, and runs services in detached mode.

##          Stop running containers:
make stop

##          Start stopped containers:
make start
##          Inspect service status:
make status
##         Stream consolidated logs:
make logs
##       Tear down containers and networks:
make down
##      Clean dangling images and stopped containers:
make clean
##     Full system purge (Containers, images, volumes, networks, and host data):
make fclean
##        Rebuild from scratch:
make re
##         4. Verification & Testing
Access the Website: Open a web browser and visit [https://yaaitmou.42.fr](https://yaaitmou.42.fr). Accept the self-signed certificate warning to view the WordPress site.

Access the Admin Dashboard: Navigate to [https://yaaitmou.42.fr/wp-admin](https://yaaitmou.42.fr/wp-admin) and authenticate using the credentials defined in srcs/.env.

## Port Isolation Test: Verify only port 443 is exposed to the host:
docker ps
## TLS Security Test: Verify that deprecated TLS versions are rejected:
curl -I -v --tlsv1.1 --tls-max 1.1 https://yaaitmou.42.fr
(Must return a handshake failure or connection error).

##                   Resources
Docker Documentation: Compose File Specification

Docker Documentation: Manage Data with Volumes & Bind Mounts

NGINX Core Documentation: ngx_http_ssl_module

NGINX FastCGI Module Directives

MariaDB Server Knowledge Base: mysqld Options & Configuration

WP-CLI Command Reference & Automation Guide

Linux Kernel Documentation: Namespaces (man 7 namespaces)

Linux Kernel Documentation: Cgroups (man 7 cgroups)

##                 ai usage:
Documentation & Defense Preparation: Generating architectural flowcharts, structuring the README according to 42 requirements, helping with docker commands.

Storage Troubleshooting: Diagnosing Linux bind mount permission issues across container boundaries, ensuring data directory persistence