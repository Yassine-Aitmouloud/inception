NAME        = inception
COMPOSE_FILE    = srcs/docker-compose.yml
DATA_PATH    = /home/aniki/Desktop/data

all: prepare up

prepare:
	@mkdir -p $(DATA_PATH)/mariadb
	@mkdir -p $(DATA_PATH)/wordpress

up: prepare
	@docker compose -f $(COMPOSE_FILE) up -d --build

down:
	@docker compose -f $(COMPOSE_FILE) down

start:
	@docker compose -f $(COMPOSE_FILE) start

stop:
	@docker compose -f $(COMPOSE_FILE) stop

status:
	@docker compose -f $(COMPOSE_FILE) ps

logs:
	@docker compose -f $(COMPOSE_FILE) logs -f

clean: down
	@docker system prune -f

fclean: down
	@docker stop $$(docker ps -qa) 2>/dev/null || true
	@docker rm -f $$(docker ps -qa) 2>/dev/null || true
	@docker system prune -a --force --volumes
	@docker network prune --force
	@docker volume rm $$(docker volume ls -q) 2>/dev/null || true
	@sudo rm -rf $(DATA_PATH)/mariadb/*
	@sudo rm -rf $(DATA_PATH)/wordpress/*

re: fclean all

.PHONY: all prepare up down start stop status logs clean fclean re
