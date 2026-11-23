"""Ponte entre Python e Prolog usando a biblioteca janus.

janus (pacote `janus-swi`) embute o SWI-Prolog dentro do processo Python.
Não há servidor Prolog separado nem troca de mensagens: chamamos predicados
diretamente e recebemos as respostas como dicionários Python.

Conversão automática de tipos:
    Python -> Prolog:  int -> inteiro, str -> string, list -> lista,
                       dict -> dict do SWI-Prolog
    Prolog -> Python:  inteiro -> int, string e ÁTOMO -> str, lista -> list,
                       dict -> dict. Termos compostos (como `1-2` ou
                       `step(up)`) NÃO atravessam: por isso a fachada
                       `api.pl` só devolve dicts, listas, átomos e números.

Para mais detalhes: https://www.swi-prolog.org/pldoc/man?section=janus

Este é o ÚNICO arquivo do projeto que conhece o janus. O resto do backend
só chama as funções abaixo.
"""

from pathlib import Path

import janus_swi as janus

PROLOG_FILE = Path(__file__).parent.parent / "prolog" / "api.pl"

# consult/1 carrega o arquivo .pl (e, por ele, o resto do núcleo do Castelo),
# como `?- [api].` no terminal do swipl.
janus.consult(str(PROLOG_FILE))


class ApiRejected(Exception):
    """A fachada recusou o pedido; `code` é o átomo de erro de api.pl."""

    def __init__(self, code: str):
        super().__init__(code)
        self.code = code


def _result(query: str, inputs: dict | None = None):
    # query_once devolve um dict com uma chave por variável NOMEADA da
    # consulta. Só `Result` pode ter nome: as internas começam com `_`, pois
    # um termo composto numa variável nomeada falharia na conversão.
    result = janus.query_once(query, inputs or {})["Result"]
    # Os predicados de api.pl devolvem um dict/lista de resposta ou um átomo
    # de erro; átomos chegam ao Python como `str`.
    if isinstance(result, str):
        raise ApiRejected(result)
    return result


def puzzles() -> list[dict]:
    return _result("api:api_puzzles(Result)")


def move(state: dict, action: dict) -> dict:
    return _result(
        "api:api_move(_State, _Action, Result)", {"_State": state, "_Action": action}
    )


def solve(state: dict) -> dict:
    return _result("api:api_solve(_State, Result)", {"_State": state})


def hint(state: dict) -> dict:
    return _result("api:api_hint(_State, Result)", {"_State": state})


def generate(seed: int | None) -> dict:
    # Sem semente, o próprio Prolog sorteia uma (api_generate/1).
    if seed is None:
        return _result("api:api_generate(Result)")
    return _result("api:api_generate(_Seed, Result)", {"_Seed": seed})
