"""Testes da API HTTP (pytest).

Usamos o TestClient do FastAPI: ele chama a aplicação diretamente, sem subir
um servidor nem abrir porta. Cada função `test_*` é um teste; o pytest as
encontra sozinho.

Rodar: `uv run pytest` (na pasta backend) ou `make test-backend` (na raiz).

As regras do Castelo são testadas em Prolog (prolog/test_*.pl). Aqui
conferimos só a "cola": rotas, formato do JSON e códigos de status. Nada é
simulado: cada teste passa pelo janus e pelo Prolog de verdade.
"""

from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def puzzle(puzzle_id: int) -> dict:
    """O `game` (estado, ameaças, ações) do puzzle pedido, vindo da API."""
    puzzles = client.get("/api/puzzles").json()
    return next(p["game"] for p in puzzles if p["id"] == puzzle_id)


def assert_rejected(response):
    """Toda recusa é um 422 com `detail` em texto (é o que o Elm exibe)."""
    assert response.status_code == 422
    assert isinstance(response.json()["detail"], str)


def test_list_puzzles():
    response = client.get("/api/puzzles")
    assert response.status_code == 200
    puzzles = response.json()
    assert [p["id"] for p in puzzles] == [1, 2, 3]
    assert set(puzzles[0]["game"]) == {"state", "threats", "actions"}


def test_play_puzzle_1_until_won():
    state = puzzle(1)["state"]
    actions = client.post("/api/solve", json={"state": state}).json()["actions"]
    assert actions

    # Reenvia a cada jogada o estado devolvido pela anterior: confere que o
    # que sai do Prolog entra de volta sem perdas.
    for action in actions:
        response = client.post("/api/move", json={"state": state, "action": action})
        assert response.status_code == 200
        body = response.json()
        state = body["game"]["state"]

    assert state["status"] == "won"
    assert body["events"][-1]["type"] == "game_won"


def test_rejections():
    state = puzzle(1)["state"]
    step_right = {"type": "step", "direction": "right"}

    # Estado malformado.
    assert_rejected(client.post("/api/move", json={"state": {}, "action": step_right}))
    # Jogada ilegal: o cavaleiro está na borda esquerda.
    left = {"type": "step", "direction": "left"}
    assert_rejected(client.post("/api/move", json={"state": state, "action": left}))
    # Jogada depois de a partida terminar.
    actions = client.post("/api/solve", json={"state": state}).json()["actions"]
    final = state
    for action in actions:
        body = client.post("/api/move", json={"state": final, "action": action}).json()
        final = body["game"]["state"]
    response = client.post("/api/move", json={"state": final, "action": step_right})
    assert_rejected(response)
    assert response.json()["detail"] == "A partida já terminou."
    # Busca sem solução dentro do limite de turnos.
    short = {**puzzle(2)["state"], "limit": 5}
    assert_rejected(client.post("/api/solve", json={"state": short}))
    # Corpo sem a chave `action`.
    assert_rejected(client.post("/api/move", json={"state": state}))


def test_hint_shape():
    response = client.post("/api/hint", json={"state": puzzle(1)["state"]})
    assert response.status_code == 200
    body = response.json()
    assert set(body) == {"action", "reason"}
    assert body["action"] == {"type": "step", "direction": "right"}
    assert isinstance(body["reason"], str) and body["reason"]


def test_messages_cover_every_api_error():
    """Cada átomo de erro de api.pl tem mensagem própria em MESSAGES.

    Um átomo novo ou renomeado no Prolog cairia na mensagem genérica
    "Pedido recusado.", e o jogador perderia a explicação.
    """
    from app.main import MESSAGES

    api_errors = {
        "invalid_state",
        "invalid_action",
        "illegal_move",
        "game_over",
        "unsolvable",
        "search_timeout",
    }
    assert set(MESSAGES) == api_errors
    assert all(text.endswith(".") for text in MESSAGES.values())
