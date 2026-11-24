"""Testes da API HTTP (pytest).

Usamos o TestClient do FastAPI: ele chama a aplicação diretamente, sem subir
um servidor nem abrir porta. Cada função `test_*` é um teste; o pytest as
encontra sozinho.

Rodar: `uv run pytest` (na pasta backend) ou `make test-backend` (na raiz).

As regras do Castelo são testadas em Prolog (prolog/test_*.pl). Aqui
conferimos só a "cola": rotas, formato do JSON e códigos de status. Nada é
simulado: cada teste passa pelo janus e pelo Prolog de verdade.
"""

import json
import re
from pathlib import Path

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
    assert [p["id"] for p in puzzles] == [1, 2, 3, 4, 5, 6]
    assert [p["name"] for p in puzzles] == [
        "O Empurrão Decisivo",
        "O Decreto da Torre",
        "O Corredor Espelhado",
        "O Espelho da Muralha",
        "O Escudo Empurrado",
        "A Sombra",
    ]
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
    push_right = {"type": "push", "direction": "right"}

    # Estado malformado.
    assert_rejected(client.post("/api/move", json={"state": {}, "action": push_right}))
    # Jogada ilegal: o arqueiro bloqueia a casa à direita.
    step_right = {"type": "step", "direction": "right"}
    assert_rejected(client.post("/api/move", json={"state": state, "action": step_right}))
    # Jogada depois de a partida terminar.
    actions = client.post("/api/solve", json={"state": state}).json()["actions"]
    final = state
    for action in actions:
        body = client.post("/api/move", json={"state": final, "action": action}).json()
        final = body["game"]["state"]
    response = client.post("/api/move", json={"state": final, "action": push_right})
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
    assert body["action"] == {"type": "push", "direction": "right"}
    assert isinstance(body["reason"], str) and body["reason"]


def test_messages_cover_every_api_error():
    """Cada átomo de erro de api.pl tem mensagem própria em MESSAGES.

    Um átomo novo ou renomeado no Prolog cairia na mensagem genérica
    "Pedido recusado.", e o jogador perderia a explicação.
    """
    from app.main import MESSAGES

    # Os códigos vêm da seção "ERROS" do cabeçalho de api.pl (uma linha por
    # código, recuada, começando pelo átomo), não de uma lista digitada aqui.
    source = (Path(__file__).parents[1] / "prolog" / "api.pl").read_text(encoding="utf-8")
    section = source.split("ERROS", 1)[1].split("FORMA DA RESPOSTA", 1)[0]
    api_errors = set(re.findall(r"^\s{8}([a-z_]+)\s", section, re.MULTILINE))
    assert len(api_errors) == 8, api_errors
    assert set(MESSAGES) == api_errors
    assert all(text.endswith(".") for text in MESSAGES.values())


def test_elm_fixtures_match_api():
    """As respostas gravadas em frontend/tests/Fixtures.elm são as da API.

    Os decoders de Api.elm são testados contra essas fixtures; este teste
    garante que elas não envelheceram em relação ao Prolog de verdade.
    O Prolog é a autoridade: se algo divergir, corrija o Fixtures.elm.
    """
    source = Path(__file__).parents[2] / "frontend" / "tests" / "Fixtures.elm"
    blocks = re.findall(r'(\w+)\s*=\s*"""(.*?)"""', source.read_text(encoding="utf-8"), re.DOTALL)
    fixtures = {name: json.loads(text) for name, text in blocks}
    # Conferir os nomes evita que um erro na regex passe sem comparar nada.
    move_pairs = {"pushMoveJson", "waitLossJson", "rewriteMoveJson", "winMoveJson"}
    assert set(fixtures) == {
        "puzzleEntryJson",
        "moveResultJson",
        "solutionJson",
        "hintJson",
        "generatedPuzzleJson",
    } | move_pairs

    # Jogadas com arqueiros, ameaças e todos os tipos de evento: a fixture
    # traz a requisição, e a resposta gravada tem de ser a da API agora.
    for name in sorted(move_pairs):
        pair = fixtures[name]
        response = client.post("/api/move", json=pair["request"])
        assert response.status_code == 200, name
        assert response.json() == pair["response"], name
    event_types = {
        event["type"]
        for name in move_pairs | {"moveResultJson"}
        for event in (
            fixtures[name]["response"]["events"]
            if "response" in fixtures[name]
            else fixtures[name]["events"]
        )
    }
    assert event_types == {
        "knight_moved",
        "knight_waited",
        "wall_moved",
        "wall_bounced",
        "arrow_fired",
        "archer_pushed",
        "archer_removed",
        "decree_rewritten",
        "game_won",
        "game_lost",
    }

    puzzles = client.get("/api/puzzles").json()
    entry = next(p for p in puzzles if p["id"] == 1)
    assert fixtures["puzzleEntryJson"] == entry

    state = entry["game"]["state"]
    push_right = {"type": "push", "direction": "right"}
    move = client.post("/api/move", json={"state": state, "action": push_right})
    assert fixtures["moveResultJson"] == move.json()

    solution = client.post("/api/solve", json={"state": state})
    assert fixtures["solutionJson"] == solution.json()

    # Na dica, só a ação e o formato são contrato; o texto da explicação
    # pode mudar de redação sem quebrar o Elm.
    hint = client.post("/api/hint", json={"state": state}).json()
    assert fixtures["hintJson"]["action"] == hint["action"]
    assert set(fixtures["hintJson"]) == set(hint)

    generated = client.get("/api/generate", params={"seed": 1})
    assert fixtures["generatedPuzzleJson"] == generated.json()


def archer_state(knight_col: int) -> dict:
    """Arqueiro em (0,0) atirando para baixo: a coluna 0 inteira fica ameaçada.

    Estado montado à mão para isolar ameaças e a derrota por flecha na API.
    """
    return {
        "knight": {"row": 5, "col": knight_col},
        "exit": {"row": 0, "col": 5},
        "walls": [],
        "archers": [{"row": 0, "col": 0, "direction": "down"}],
        "decrees": {"wall": "block", "push": "single"},
        "turn": 0,
        "limit": 10,
        "status": "playing",
    }


def test_archer_threats_and_loss():
    column_0 = [{"row": r, "col": 0} for r in range(1, 6)]
    wait = {"type": "wait"}

    # Fora da linha de tiro: a partida segue e as ameaças vêm do Prolog.
    safe = client.post("/api/move", json={"state": archer_state(1), "action": wait})
    assert safe.status_code == 200
    safe = safe.json()
    assert safe["game"]["state"]["status"] == "playing"
    assert safe["game"]["threats"] == column_0
    assert [e["type"] for e in safe["events"]] == ["knight_waited"]

    # Na linha de tiro: derrota, com a flecha e o motivo nos eventos.
    hit = client.post("/api/move", json={"state": archer_state(0), "action": wait})
    assert hit.status_code == 200
    hit = hit.json()
    assert hit["game"]["state"]["status"] == "lost"
    assert hit["game"]["actions"] == []
    assert [e["type"] for e in hit["events"]] == [
        "knight_waited",
        "arrow_fired",
        "game_lost",
    ]
    arrow = hit["events"][1]
    assert arrow["from"] == {"row": 0, "col": 0}
    assert arrow["path"] == column_0
    assert hit["events"][2]["reason"] == "threatened"


def test_elm_timeout_exceeds_prolog_search_limit():
    """O timeout do Elm em solve/hint/generate fica acima do teto da busca no Prolog.

    Se ficasse abaixo, o Elm desistiria antes e mostraria um Timeout genérico
    em vez da mensagem "A busca demorou demais." vinda do servidor.
    """
    root = Path(__file__).parents[2]
    api_pl = (root / "backend" / "prolog" / "api.pl").read_text(encoding="utf-8")
    api_elm = (root / "frontend" / "src" / "Api.elm").read_text(encoding="utf-8")
    prolog_seconds = int(re.search(r"^default_search_seconds\((\d+)\)\.", api_pl, re.MULTILINE)[1])
    for route, argument in (("solve", "state"), ("hint", "state"), ("generate", "seed")):
        # O primeiro `timeout = N` depois de `route arg toMsg =` é o dela.
        match = re.search(rf"^{route} {argument} toMsg =.*?timeout = (\d+)", api_elm, re.MULTILINE | re.DOTALL)
        assert match, f"timeout de {route} não encontrado em Api.elm"
        assert int(match[1]) > prolog_seconds * 1000, route


def test_generate_with_a_seed():
    response = client.get("/api/generate", params={"seed": 1})
    assert response.status_code == 200
    body = response.json()
    assert body["seed"] == 1
    assert set(body["game"]) == {"state", "threats", "actions"}
    assert body["game"]["state"]["turn"] == 0
    assert body["game"]["state"]["status"] == "playing"
    # A mesma semente devolve o mesmo puzzle.
    assert client.get("/api/generate", params={"seed": 1}).json() == body


def test_generate_without_a_seed_reports_the_one_it_used():
    body = client.get("/api/generate").json()
    assert isinstance(body["seed"], int)
    again = client.get("/api/generate", params={"seed": body["seed"]}).json()
    assert again == body


def test_generate_rejects_a_non_integer_seed():
    assert_rejected(client.get("/api/generate", params={"seed": "abc"}))
