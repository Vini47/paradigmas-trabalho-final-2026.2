module Fixtures exposing
    ( generatedPuzzleJson
    , hintJson
    , moveResultJson
    , pushMoveJson
    , puzzleEntryJson
    , rewriteMoveJson
    , solutionJson
    , waitLossJson
    , winMoveJson
    )

{-| Respostas reais da API, geradas pelo Prolog (`state_dict/2`,
`action_dict/2`, `event_dict/2`, `move/3`, `threatened/2`, `solve/2` e
`hint_dict/2`). As chaves ficam em ordem alfabética e as listas `threats` e
`actions` seguem a ordem-padrão dos termos do Prolog.

As quatro primeiras são do puzzle 1. As quatro últimas (`*MoveJson` e
`waitLossJson`) guardam `{"request": ..., "response": ...}` de uma jogada em
estados montados à mão, com arqueiros, ameaças e todos os tipos de evento.
`generatedPuzzleJson` é a resposta de `/api/generate` para a semente 1.

O teste do backend extrai os blocos de texto deste arquivo e os compara com a
API de verdade; por isso cada bloco é uma declaração de nível superior com a
forma `nome = "..."` entre aspas triplas, e nada mais neste arquivo usa aspas
triplas.

-}


{-| `GET /api/puzzles`: a primeira fase, com nome e partida inicial.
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
        "direction": "right",
        "type": "push"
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
        "direction": "down",
        "type": "step"
      },
      {
        "direction": "left",
        "type": "step"
      },
      {
        "direction": "up",
        "type": "step"
      }
    ],
    "state": {
      "archers": [
        {
          "col": 2,
          "direction": "up",
          "row": 2
        }
      ],
      "decrees": {
        "push": "single",
        "wall": "block"
      },
      "exit": {
        "col": 4,
        "row": 2
      },
      "knight": {
        "col": 1,
        "row": 2
      },
      "limit": 4,
      "status": "playing",
      "turn": 0,
      "walls": [
        {
          "col": 3,
          "direction": "up",
          "row": 2
        }
      ]
    },
    "threats": [
      {
        "col": 2,
        "row": 0
      },
      {
        "col": 2,
        "row": 1
      }
    ]
  },
  "id": 1,
  "name": "O Empurrão Decisivo"
}
    """


{-| `POST /api/move` na primeira fase com a ação `push right`.
-}
moveResultJson : String
moveResultJson =
    """
{
  "events": [
    {
      "at": {
        "col": 2,
        "row": 2
      },
      "type": "archer_removed"
    },
    {
      "from": {
        "col": 3,
        "row": 2
      },
      "to": {
        "col": 3,
        "row": 1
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
        "direction": "down",
        "type": "step"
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
        "col": 4,
        "row": 2
      },
      "knight": {
        "col": 1,
        "row": 2
      },
      "limit": 4,
      "status": "playing",
      "turn": 1,
      "walls": [
        {
          "col": 3,
          "direction": "up",
          "row": 1
        }
      ]
    },
    "threats": []
  }
}
    """


{-| `POST /api/solve` na primeira fase.
-}
solutionJson : String
solutionJson =
    """
{
  "actions": [
    {
      "direction": "right",
      "type": "push"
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


{-| `POST /api/hint` na primeira fase.
-}
hintJson : String
hintJson =
    """
{
  "action": {
    "direction": "right",
    "type": "push"
  },
  "reason": "Empurre para a direita: o arqueiro é esmagado contra uma muralha ou outro arqueiro. Caminho mais curto: 4 jogada(s)."
}
    """


{-| `POST /api/move`, com a requisição junto da resposta.

Empurrão duplo: o arqueiro anda uma casa e é esmagado contra a muralha;
outra muralha ricocheteia na borda. O `game` tem arqueiro e ameaças.

-}
pushMoveJson : String
pushMoveJson =
    """
{
  "request": {
    "action": {
      "direction": "right",
      "type": "push"
    },
    "state": {
      "archers": [
        {
          "col": 1,
          "direction": "up",
          "row": 5
        },
        {
          "col": 5,
          "direction": "left",
          "row": 2
        }
      ],
      "decrees": {
        "push": "double",
        "wall": "block"
      },
      "exit": {
        "col": 5,
        "row": 0
      },
      "knight": {
        "col": 0,
        "row": 5
      },
      "limit": 10,
      "status": "playing",
      "turn": 0,
      "walls": [
        {
          "col": 3,
          "direction": "up",
          "row": 5
        },
        {
          "col": 0,
          "direction": "up",
          "row": 0
        }
      ]
    }
  },
  "response": {
    "events": [
      {
        "from": {
          "col": 1,
          "row": 5
        },
        "to": {
          "col": 2,
          "row": 5
        },
        "type": "archer_pushed"
      },
      {
        "at": {
          "col": 2,
          "row": 5
        },
        "type": "archer_removed"
      },
      {
        "at": {
          "col": 0,
          "row": 0
        },
        "direction": "down",
        "type": "wall_bounced"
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
            "effect": "single",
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
        "archers": [
          {
            "col": 5,
            "direction": "left",
            "row": 2
          }
        ],
        "decrees": {
          "push": "double",
          "wall": "block"
        },
        "exit": {
          "col": 5,
          "row": 0
        },
        "knight": {
          "col": 0,
          "row": 5
        },
        "limit": 10,
        "status": "playing",
        "turn": 1,
        "walls": [
          {
            "col": 0,
            "direction": "down",
            "row": 0
          },
          {
            "col": 3,
            "direction": "up",
            "row": 4
          }
        ]
      },
      "threats": [
        {
          "col": 0,
          "row": 2
        },
        {
          "col": 1,
          "row": 2
        },
        {
          "col": 2,
          "row": 2
        },
        {
          "col": 3,
          "row": 2
        },
        {
          "col": 4,
          "row": 2
        }
      ]
    }
  }
}
"""


{-| `POST /api/move`, com a requisição junto da resposta.

Com o decreto refletir, a flecha vira na muralha e atinge o cavaleiro
que esperou: derrota por ameaça.

-}
waitLossJson : String
waitLossJson =
    """
{
  "request": {
    "action": {
      "type": "wait"
    },
    "state": {
      "archers": [
        {
          "col": 0,
          "direction": "right",
          "row": 0
        }
      ],
      "decrees": {
        "push": "single",
        "wall": "reflect"
      },
      "exit": {
        "col": 5,
        "row": 5
      },
      "knight": {
        "col": 2,
        "row": 3
      },
      "limit": 10,
      "status": "playing",
      "turn": 0,
      "walls": [
        {
          "col": 3,
          "direction": "up",
          "row": 0
        }
      ]
    }
  },
  "response": {
    "events": [
      {
        "type": "knight_waited"
      },
      {
        "at": {
          "col": 3,
          "row": 0
        },
        "direction": "down",
        "type": "wall_bounced"
      },
      {
        "from": {
          "col": 0,
          "row": 0
        },
        "path": [
          {
            "col": 1,
            "row": 0
          },
          {
            "col": 2,
            "row": 0
          },
          {
            "col": 2,
            "row": 1
          },
          {
            "col": 2,
            "row": 2
          },
          {
            "col": 2,
            "row": 3
          }
        ],
        "type": "arrow_fired"
      },
      {
        "reason": "threatened",
        "type": "game_lost"
      }
    ],
    "game": {
      "actions": [],
      "state": {
        "archers": [
          {
            "col": 0,
            "direction": "right",
            "row": 0
          }
        ],
        "decrees": {
          "push": "single",
          "wall": "reflect"
        },
        "exit": {
          "col": 5,
          "row": 5
        },
        "knight": {
          "col": 2,
          "row": 3
        },
        "limit": 10,
        "status": "lost",
        "turn": 1,
        "walls": [
          {
            "col": 3,
            "direction": "down",
            "row": 0
          }
        ]
      },
      "threats": [
        {
          "col": 1,
          "row": 0
        },
        {
          "col": 2,
          "row": 0
        },
        {
          "col": 2,
          "row": 1
        },
        {
          "col": 2,
          "row": 2
        },
        {
          "col": 2,
          "row": 3
        },
        {
          "col": 2,
          "row": 4
        },
        {
          "col": 2,
          "row": 5
        }
      ]
    }
  }
}
"""


{-| `POST /api/move`, com a requisição junto da resposta.

Reescrever o decreto das muralhas; o arqueiro vizinho deixa o empurrão
entre as jogadas legais do `game` devolvido.

-}
rewriteMoveJson : String
rewriteMoveJson =
    """
{
  "request": {
    "action": {
      "decree": {
        "effect": "reflect",
        "type": "wall"
      },
      "type": "rewrite"
    },
    "state": {
      "archers": [
        {
          "col": 1,
          "direction": "up",
          "row": 5
        },
        {
          "col": 5,
          "direction": "left",
          "row": 4
        }
      ],
      "decrees": {
        "push": "single",
        "wall": "block"
      },
      "exit": {
        "col": 5,
        "row": 0
      },
      "knight": {
        "col": 0,
        "row": 5
      },
      "limit": 10,
      "status": "playing",
      "turn": 0,
      "walls": [
        {
          "col": 2,
          "direction": "right",
          "row": 2
        }
      ]
    }
  },
  "response": {
    "events": [
      {
        "decree": {
          "effect": "reflect",
          "type": "wall"
        },
        "type": "decree_rewritten"
      },
      {
        "from": {
          "col": 2,
          "row": 2
        },
        "to": {
          "col": 3,
          "row": 2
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
          "direction": "right",
          "type": "push"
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
            "effect": "block",
            "type": "wall"
          },
          "type": "rewrite"
        },
        {
          "direction": "up",
          "type": "step"
        }
      ],
      "state": {
        "archers": [
          {
            "col": 5,
            "direction": "left",
            "row": 4
          },
          {
            "col": 1,
            "direction": "up",
            "row": 5
          }
        ],
        "decrees": {
          "push": "single",
          "wall": "reflect"
        },
        "exit": {
          "col": 5,
          "row": 0
        },
        "knight": {
          "col": 0,
          "row": 5
        },
        "limit": 10,
        "status": "playing",
        "turn": 1,
        "walls": [
          {
            "col": 3,
            "direction": "right",
            "row": 2
          }
        ]
      },
      "threats": [
        {
          "col": 1,
          "row": 0
        },
        {
          "col": 1,
          "row": 1
        },
        {
          "col": 1,
          "row": 2
        },
        {
          "col": 1,
          "row": 3
        },
        {
          "col": 0,
          "row": 4
        },
        {
          "col": 1,
          "row": 4
        },
        {
          "col": 2,
          "row": 4
        },
        {
          "col": 3,
          "row": 4
        },
        {
          "col": 4,
          "row": 4
        }
      ]
    }
  }
}
"""


{-| `POST /api/move`, com a requisição junto da resposta.

Último passo até a saída: vitória.

-}
winMoveJson : String
winMoveJson =
    """
{
  "request": {
    "action": {
      "direction": "right",
      "type": "step"
    },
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
        "col": 4,
        "row": 5
      },
      "limit": 10,
      "status": "playing",
      "turn": 0,
      "walls": []
    }
  },
  "response": {
    "events": [
      {
        "from": {
          "col": 4,
          "row": 5
        },
        "to": {
          "col": 5,
          "row": 5
        },
        "type": "knight_moved"
      },
      {
        "type": "game_won"
      }
    ],
    "game": {
      "actions": [],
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
          "col": 5,
          "row": 5
        },
        "limit": 10,
        "status": "won",
        "turn": 1,
        "walls": []
      },
      "threats": []
    }
  }
}
"""


{-| `GET /api/generate?seed=1`: o puzzle que `generate/2` sorteia com a
semente 1. Tem arqueiros, então `threats` não é vazia. Se uma versão nova
do SWI-Prolog mudar o sorteio, o teste do backend aponta a diferença e esta
fixture precisa ser gravada de novo.
-}
generatedPuzzleJson : String
generatedPuzzleJson =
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
      "archers": [
        {
          "col": 3,
          "direction": "down",
          "row": 2
        },
        {
          "col": 3,
          "direction": "down",
          "row": 3
        }
      ],
      "decrees": {
        "push": "single",
        "wall": "block"
      },
      "exit": {
        "col": 0,
        "row": 2
      },
      "knight": {
        "col": 4,
        "row": 5
      },
      "limit": 12,
      "status": "playing",
      "turn": 0,
      "walls": [
        {
          "col": 1,
          "direction": "up",
          "row": 3
        },
        {
          "col": 5,
          "direction": "down",
          "row": 4
        }
      ]
    },
    "threats": [
      {
        "col": 3,
        "row": 4
      },
      {
        "col": 3,
        "row": 5
      }
    ]
  },
  "seed": 1
}
"""
