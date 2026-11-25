"""Testes de integração: partidas inteiras jogadas pela API, como a tela joga.

test_api.py confere cada rota. Aqui as rotas são usadas em sequência: a
resposta de uma vira a entrada da próxima, turno a turno, sem conversão no
meio. Nada é simulado: cada chamada passa pelo janus e pelo Prolog.
"""

import pytest
from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def move(state: dict, action: dict) -> dict:
    """Joga uma ação por /api/move e devolve o corpo da resposta."""
    response = client.post("/api/move", json={"state": state, "action": action})
    assert response.status_code == 200, response.json()
    return response.json()


# O shield_puzzle de test_hint.pl: o arqueiro em (5,5) atira para cima e
# ameaça a saída, em (0,5). Andar direto para a saída perde; a dica precisa
# levar em conta a flecha.
GUARDED_EXIT = {
    "knight": {"row": 0, "col": 4},
    "exit": {"row": 0, "col": 5},
    "walls": [{"row": 2, "col": 3, "direction": "right"}],
    "archers": [{"row": 5, "col": 5, "direction": "up"}],
    "decrees": {"wall": "block", "push": "single"},
    "turn": 0,
    "limit": 5,
    "status": "playing",
}


def test_following_hints_wins_a_guarded_exit():
    # A cada turno, pede a dica e joga a ação sugerida. O laço tem no máximo
    # `limit` voltas: se a partida não acabar nesse prazo, o teste falha em
    # vez de ficar preso.
    state = GUARDED_EXIT
    for _ in range(GUARDED_EXIT["limit"]):
        hint = client.post("/api/hint", json={"state": state})
        assert hint.status_code == 200, hint.json()
        body = move(state, hint.json()["action"])
        state = body["game"]["state"]
        if state["status"] != "playing":
            break
    assert state["status"] == "won"
    assert body["events"][-1] == {"type": "game_won"}


def test_waiting_until_the_limit_loses_the_game():
    # A fase 1 tem limite de 4 turnos. Esperar em todos eles perde a partida,
    # e só o último turno traz o evento de derrota.
    state = client.get("/api/puzzles").json()[0]["game"]["state"]
    for turn in range(1, state["limit"] + 1):
        body = move(state, {"type": "wait"})
        state = body["game"]["state"]
        assert state["turn"] == turn
        if turn < state["limit"]:
            assert state["status"] == "playing"
            assert "game_lost" not in [event["type"] for event in body["events"]]
    assert state["status"] == "lost"
    assert body["events"][-1] == {"type": "game_lost", "reason": "turn_limit"}
    assert body["game"]["actions"] == []


@pytest.mark.parametrize("puzzle_id", [1, 2, 3, 4, 5, 6])
def test_every_offered_action_is_accepted(puzzle_id):
    # A tela desenha um botão para cada ação de `game.actions`. Nenhum desses
    # botões pode levar a um 422.
    puzzles = client.get("/api/puzzles").json()
    game = next(p["game"] for p in puzzles if p["id"] == puzzle_id)
    assert game["actions"]
    for action in game["actions"]:
        move(game["state"], action)


def play_solution(puzzle_id: int) -> tuple[dict, list[dict]]:
    """Pede /api/solve para o puzzle e joga o plano por /api/move.

    Devolve o estado final e todos os eventos da partida, em ordem.
    """
    puzzles = client.get("/api/puzzles").json()
    state = next(p["game"]["state"] for p in puzzles if p["id"] == puzzle_id)
    plan = client.post("/api/solve", json={"state": state})
    assert plan.status_code == 200, plan.json()
    events = []
    for action in plan.json()["actions"]:
        body = move(state, action)
        state = body["game"]["state"]
        events += body["events"]
    return state, events


def test_puzzle_4_is_won_by_rewriting_a_decree():
    # Espelho da Muralha: com as muralhas refletindo, as flechas desviadas
    # eliminam dois arqueiros e o caminho até a saída fica livre.
    state, events = play_solution(4)
    assert state["status"] == "won"
    assert {"type": "decree_rewritten", "decree": {"type": "wall", "effect": "reflect"}} in events
    removed = [e["at"] for e in events if e["type"] == "archer_removed"]
    assert removed == [{"row": 2, "col": 5}, {"row": 3, "col": 3}]
    assert state["decrees"]["wall"] == "reflect"


def test_puzzle_5_is_won_by_pushing_an_archer():
    # Escudo Empurrado: o arqueiro do caminho é empurrado uma casa para
    # baixo e o cavaleiro passa por onde ele estava.
    state, events = play_solution(5)
    assert state["status"] == "won"
    pushes = [e for e in events if e["type"] == "archer_pushed"]
    assert pushes == [
        {"type": "archer_pushed", "from": {"row": 2, "col": 4}, "to": {"row": 3, "col": 4}}
    ]


def test_puzzle_6_is_won_by_dodging_the_shadow():
    # A Sombra: a sombra espelha cada passo. A solução dá a volta e, nos
    # últimos passos, a prende na borda esquerda (o espelho sairia do
    # tabuleiro), então o cavaleiro fecha o caminho sem encostar nela.
    state, events = play_solution(6)
    assert state["status"] == "won"
    # A sombra aparece na tela e andou durante a partida.
    assert state["shadow"] is not None
    assert any(e["type"] == "shadow_moved" for e in events)


@pytest.mark.parametrize("seed", [1, 2])
def test_generated_puzzle_is_won_by_following_hints(seed):
    # O gerador promete que o puzzle tem solução. Aqui a promessa é
    # conferida como a tela jogaria: dica, jogada, dica, jogada...
    game = client.get("/api/generate", params={"seed": seed}).json()["game"]
    state = game["state"]
    for _ in range(state["limit"]):
        hint = client.post("/api/hint", json={"state": state})
        assert hint.status_code == 200, hint.json()
        body = move(state, hint.json()["action"])
        state = body["game"]["state"]
        if state["status"] != "playing":
            break
    assert state["status"] == "won"
