module Fixtures exposing (hintJson, moveResultJson, puzzleEntryJson, solutionJson)

{-| Respostas reais da API para o puzzle 1, geradas pelo Prolog existente
(`state_dict/2`, `action_dict/2`, `event_dict/2`, `move/3`, `threatened/2`,
`solve/2` e `hint_dict/2`). As chaves ficam em ordem alfabética e as listas
`threats` e `actions` seguem a ordem-padrão dos termos do Prolog.

O teste do backend extrai os quatro blocos de texto deste arquivo e os
compara com a API de verdade; por isso cada bloco é uma declaração de nível
superior com a forma `nome = "..."` entre aspas triplas, e nada mais neste
arquivo usa aspas triplas.

-}


{-| `GET /api/puzzles`: o primeiro elemento da lista (puzzle 1).
-}
puzzleEntryJson : String
puzzleEntryJson =
    """
{
  "game": {
    "actions": [
      {
        "type": "wait"
      },
      {
        "decree": {
          "effect": "double",
          "type": "push"
        },
        "type": "rewrite"
      },
      {
        "decree": {
          "effect": "reflect",
          "type": "wall"
        },
        "type": "rewrite"
      },
      {
        "direction": "right",
        "type": "step"
      },
      {
        "direction": "up",
        "type": "step"
      }
    ],
    "state": {
      "archers": [],
      "decrees": {
        "push": "single",
        "wall": "block"
      },
      "exit": {
        "col": 5,
        "row": 5
      },
      "knight": {
        "col": 0,
        "row": 5
      },
      "limit": 8,
      "status": "playing",
      "turn": 0,
      "walls": [
        {
          "col": 3,
          "direction": "up",
          "row": 5
        }
      ]
    },
    "threats": []
  },
  "id": 1
}
    """


{-| `POST /api/move` no puzzle 1 inicial com a ação `step right`.
-}
moveResultJson : String
moveResultJson =
    """
{
  "events": [
    {
      "from": {
        "col": 0,
        "row": 5
      },
      "to": {
        "col": 1,
        "row": 5
      },
      "type": "knight_moved"
    },
    {
      "from": {
        "col": 3,
        "row": 5
      },
      "to": {
        "col": 3,
        "row": 4
      },
      "type": "wall_moved"
    }
  ],
  "game": {
    "actions": [
      {
        "type": "wait"
      },
      {
        "decree": {
          "effect": "double",
          "type": "push"
        },
        "type": "rewrite"
      },
      {
        "decree": {
          "effect": "reflect",
          "type": "wall"
        },
        "type": "rewrite"
      },
      {
        "direction": "left",
        "type": "step"
      },
      {
        "direction": "right",
        "type": "step"
      },
      {
        "direction": "up",
        "type": "step"
      }
    ],
    "state": {
      "archers": [],
      "decrees": {
        "push": "single",
        "wall": "block"
      },
      "exit": {
        "col": 5,
        "row": 5
      },
      "knight": {
        "col": 1,
        "row": 5
      },
      "limit": 8,
      "status": "playing",
      "turn": 1,
      "walls": [
        {
          "col": 3,
          "direction": "up",
          "row": 4
        }
      ]
    },
    "threats": []
  }
}
    """


{-| `POST /api/solve` no puzzle 1 inicial.
-}
solutionJson : String
solutionJson =
    """
{
  "actions": [
    {
      "direction": "right",
      "type": "step"
    },
    {
      "direction": "right",
      "type": "step"
    },
    {
      "direction": "right",
      "type": "step"
    },
    {
      "direction": "right",
      "type": "step"
    },
    {
      "direction": "right",
      "type": "step"
    }
  ]
}
    """


{-| `POST /api/hint` no puzzle 1 inicial.
-}
hintJson : String
hintJson =
    """
{
  "action": {
    "direction": "right",
    "type": "step"
  },
  "reason": "Ande para a direita: é o próximo passo do caminho mais curto até a saída. Caminho mais curto: 5 jogada(s)."
}
    """
