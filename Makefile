# Atalhos para as tarefas mais comuns. Uso: `make <alvo>`.
#
# O `make` só interpreta as linhas de receita (indentadas com TAB), cada uma
# executada num shell separado; por isso usamos `cd pasta && comando`.

UV ?= uv

.PHONY: help check-uv install dev backend frontend build build-frontend test test-prolog test-backend test-elm validar

.DEFAULT_GOAL := help

help:            ## lista os comandos disponíveis
	@grep -h -E '^[a-zA-Z_-]+:.*##' $(MAKEFILE_LIST) | sort

check-uv:
	@command -v $(UV) >/dev/null 2>&1 || { \
		echo "Erro: 'uv' não foi encontrado no PATH."; \
		echo "Instale com: curl -LsSf https://astral.sh/uv/install.sh | sh"; \
		exit 127; \
	}

install: check-uv  ## instala as dependências do backend e do frontend
	cd backend && $(UV) sync
	cd frontend && npm install

dev: check-uv       ## sobe backend e frontend juntos (Ctrl+C encerra ambos)
	$(MAKE) -j2 backend frontend

backend: check-uv ## só o backend: http://localhost:8000/docs
	cd backend && $(UV) run fastapi dev app/main.py

frontend:           ## só o frontend: http://localhost:5173
	cd frontend && npm run dev

build:              ## compila o frontend para produção
	cd frontend && npm run build

build-frontend: build ## alias explícito para o build do Elm/Vite

test: test-prolog test-backend test-elm

test-prolog:
	swipl -g run_tests -t halt backend/prolog/test_state.pl
	swipl -g run_tests -t halt backend/prolog/test_engine.pl
	swipl -g run_tests -t halt backend/prolog/test_solver.pl
	swipl -g run_tests -t halt backend/prolog/test_tactics.pl
	swipl -g run_tests -t halt backend/prolog/test_hint.pl
	swipl -g run_tests -t halt backend/prolog/test_generator.pl
	swipl -g run_tests -t halt backend/prolog/test_api.pl
	swipl -g run_tests -t halt backend/prolog/test_analysis.pl

test-backend: check-uv
	cd backend && $(UV) run pytest

test-elm:           ## testes do Elm; `npm test` usa o elm-test fixado em package.json
	cd frontend && npm test

validar: check-uv ## confere a forma do RELATORIO.md e das avaliações 360
	$(UV) run scripts/validar_entrega.py
