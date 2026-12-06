.PHONY: up down build logs ps psql test lint seed

up:
	docker compose up -d --build

down:
	docker compose down

build:
	docker compose build

logs:
	docker compose logs -f --tail=100

ps:
	docker compose ps

psql:
	docker compose exec postgres sh -c 'psql -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"'

seed:
	docker compose exec backend python -m app.seed

test:
	cd backend && python -m pytest -q
	cd frontend && npm test

lint:
	cd backend && ruff check . && mypy app
	cd dashboard && ruff check .
	cd frontend && npm run lint && npm run typecheck
