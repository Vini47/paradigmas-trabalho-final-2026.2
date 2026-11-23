"""API HTTP do Castelo Inquieto.

Esta camada é só "cola": recebe JSON, chama o Prolog (via app/prolog.py) e
devolve JSON. Nenhuma regra do jogo mora aqui, nem a validação do conteúdo
do estado e da ação: quem decide se eles são válidos é o Prolog (api.pl).
O FastAPI só confere que o corpo tem as chaves certas, como objetos JSON.

Rodar em modo de desenvolvimento (recarrega ao salvar):
    uv run fastapi dev app/main.py

Documentação interativa gerada automaticamente: http://localhost:8000/docs
"""

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel

from app import prolog

app = FastAPI(title="Castelo Inquieto (Prolog + Elm)")


class StateRequest(BaseModel):
    state: dict


class MoveRequest(BaseModel):
    state: dict
    action: dict


# Código de erro da fachada (api.pl) -> mensagem que o Elm mostra na tela.
# As chaves têm de ser exatamente os átomos de erro de api.pl; o teste
# test_messages_cover_every_api_error confere isso.
MESSAGES = {
    "invalid_state": "O estado enviado é inválido.",
    "invalid_action": "A ação enviada é inválida.",
    "illegal_move": "Essa jogada não é permitida neste estado.",
    "game_over": "A partida já terminou.",
    "unsolvable": "Não há solução a partir deste estado.",
    "search_timeout": "A busca demorou demais.",
    "invalid_seed": "A semente precisa ser um número inteiro.",
    "generation_failed": "Não foi possível gerar um puzzle com solução. Tente outra semente.",
}


@app.exception_handler(prolog.ApiRejected)
def api_rejected(_request: Request, error: prolog.ApiRejected) -> JSONResponse:
    # Todo erro de regra vira 422 com `detail` em texto, o formato que o Elm lê.
    detail = MESSAGES.get(error.code, "Pedido recusado.")
    return JSONResponse(status_code=422, content={"detail": detail})


@app.exception_handler(RequestValidationError)
def invalid_body(_request: Request, _error: RequestValidationError) -> JSONResponse:
    # Por padrão o FastAPI põe uma LISTA em `detail`; aqui é sempre texto.
    return JSONResponse(
        status_code=422, content={"detail": "Corpo da requisição inválido."}
    )


@app.get("/api/puzzles")
def list_puzzles() -> list[dict]:
    return prolog.puzzles()


@app.post("/api/move")
def move(request: MoveRequest) -> dict:
    return prolog.move(request.state, request.action)


@app.post("/api/solve")
def solve(request: StateRequest) -> dict:
    return prolog.solve(request.state)


@app.post("/api/hint")
def hint(request: StateRequest) -> dict:
    return prolog.hint(request.state)


@app.get("/api/generate")
def generate(seed: int | None = None) -> dict:
    # `seed` é opcional na query string: /api/generate?seed=42 repete um
    # puzzle; sem ela, o Prolog sorteia a semente.
    return prolog.generate(seed)
