# User Documentation

Welcome to the Inception project. This document serves as a clear guide for end-users and administrators to easily understand, launch, and manage the web infrastructure.

## 1. Services Provided by the Stack
This project deploys a secure web infrastructure using three isolated services that work together to host a fully functional website:
* **NGINX:** The web server. It acts as the secure front door to the website, receiving your web requests over an encrypted connection (HTTPS) and serving the web pages.
* **WordPress (with PHP-FPM):** The website's engine. WordPress is the content management system (CMS) where the site is built and managed, while PHP-FPM processes the underlying code.
* **MariaDB:** The database. It acts as a secure, isolated vault that stores all the website's essential data, such as user accounts, blog posts, comments, and site configurations.

## 2. Starting and Stopping the Project
The entire infrastructure is managed through simple terminal commands using the `Makefile` located at the root of the project repository.
* **To start the project:** Open your terminal in the project folder and run `make up`. This will automatically build the environment and start all services in the background.
* **To stop the project:** Run `make down`. This safely halts the running services without deleting any of your saved data or website changes.

## 3. Accessing the Website and Administration Panel
Once the project is successfully running, you can interact with it using your web browser:
* **Main Website:** Navigate to `https://yaaitmou.42.fr`. *(Note: Because the site uses a self-signed security certificate for local development, your browser will display a "Not Secure" warning. You can safely click "Advanced" and proceed to view the site).*
* **Administration Panel:** Navigate to `https://yaaitmou.42.fr/wp-admin`. This is the WordPress dashboard where you can log in to customize the site's appearance, publish content, and manage users.

## 4. Locating and Managing Credentials
All sensitive information—such as database passwords, system users, and the WordPress administrator login—is centralized in one location.
* **Location:** The credentials are stored in a hidden file named `.env`, located inside the `srcs/` directory.
* **Management:** To modify any credentials, open the `srcs/.env` file in a text editor and update the desired values. 
  * *Important:* If you change database passwords *after* the project has already run once, you will need to completely reset the project data (using `make fclean`) before running `make up` again so the new credentials can take effect. 

## 5. Checking that the Services are Running Correctly
If you need to verify the health of the infrastructure, you can run the following commands in your terminal:
* **Check running containers:** Run `make status` (or `docker ps`). You should see exactly three containers listed (`nginx`, `wordpress`, and `mariadb`) and their status should say "Up".
* **Check system logs:** If a service is behaving unexpectedly, you can view the live logs of all services by running `make logs`. Alternatively, you can check a specific container by running `docker logs <container_name>` (for example, `docker logs wordpress`). This will print out any errors or status messages from that specific service.