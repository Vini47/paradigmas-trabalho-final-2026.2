module Api exposing
    ( Error(..)
    , GeneratedPuzzle
    , Hint
    , MoveResult
    , PuzzleEntry
    , actionDecoder
    , encodeAction
    , encodeGameState
    , errorToString
    , eventDecoder
    , fromResponse
    , gameDecoder
    , gameStateDecoder
    , generate
    , generatedPuzzleDecoder
    , hint
    , hintDecoder
    , move
    , moveResultDecoder
    , puzzleEntryDecoder
    , puzzles
    , solutionDecoder
    , solve
    )

{-| Comunicação com o backend (FastAPI + Prolog).

Em Elm, uma requisição HTTP não "acontece" quando chamamos uma função. As
funções deste módulo devolvem um `Cmd msg`: uma DESCRIÇÃO do efeito que
queremos. Quem executa o efeito é o runtime do Elm; quando a resposta chega,
ele chama nosso `update` com a mensagem que indicamos (por exemplo,
`GotMove resultado`). É assim que o Elm mantém todas as funções puras.

As URLs começam com `/api/...`. Em desenvolvimento, o Vite repassa essas
requisições para o backend em <http://localhost:8000> (veja vite.config.js).

Os formatos JSON são os de `state_dict/2`, `action_dict/2` e `event_dict/2`
do `backend/prolog/state.pl`. Os decoders são ESTRITOS: posição fora do
tabuleiro, texto desconhecido (direção, decreto, status, tipo de evento) ou
campo faltando fazem a decodificação falhar com uma mensagem. Nunca
inventamos um valor padrão, porque isso esconderia uma mudança no contrato.

-}

import Castle
    exposing
        ( Action(..)
        , Archer
        , Decree(..)
        , Decrees
        , Direction(..)
        , Event(..)
        , Game
        , GameState
        , LossReason(..)
        , Position
        , PushRange(..)
        , Status(..)
        , Wall
        , WallEffect(..)
        )
import Http
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode



-- RESPOSTAS


{-| Uma fase da lista: seu número, nome e partida inicial.
-}
type alias PuzzleEntry =
    { id : Int
    , name : String
    , game : Game
    }


{-| Um puzzle sorteado pelo `generate/2` do Prolog. Pedir a mesma `seed` de
novo devolve o mesmo puzzle.
-}
type alias GeneratedPuzzle =
    { seed : Int
    , game : Game
    }


{-| Resposta de uma jogada: a nova partida e os eventos do turno, em ordem.
-}
type alias MoveResult =
    { game : Game
    , events : List Event
    }


{-| Dica: a próxima ação e a justificativa em texto.
-}
type alias Hint =
    { action : Action
    , reason : String
    }



-- ERROS


{-| Tudo o que pode dar errado numa requisição.

  - `NetworkError`: a requisição nem chegou ao servidor.
  - `Timeout`: o servidor não respondeu a tempo.
  - `Rejected`: o servidor recusou (422) e explicou o motivo em `detail`.
  - `ServerError`: qualquer outro status de erro, ou 422 sem `detail` em texto.
    Atrás do proxy do Vite, um backend desligado chega como 5xx.
  - `BadBody`: resposta 200 que não bate com o contrato; leva a mensagem do
    decoder.

-}
type Error
    = NetworkError
    | Timeout
    | Rejected String
    | ServerError Int
    | BadBody String


errorToString : Error -> String
errorToString error =
    case error of
        NetworkError ->
            "Não foi possível falar com o servidor. Verifique a conexão."

        Timeout ->
            "O servidor demorou demais para responder."

        Rejected detail ->
            detail

        ServerError status ->
            "O servidor não respondeu como esperado (código "
                ++ String.fromInt status
                ++ "). Ele pode estar desligado."

        BadBody message ->
            "Resposta inesperada do servidor: " ++ message



-- REQUISIÇÕES
--
-- Todas recebem uma função `toMsg` que diz como embrulhar o resultado numa
-- mensagem. `Result Error a` é: ou `Ok valor`, ou `Err erro`.
--
-- Usamos `Http.request` (e não `Http.get`/`Http.post`) porque só ele aceita
-- um `timeout`, e assim nenhuma requisição deixa a tela esperando para sempre.


puzzles : (Result Error (List PuzzleEntry) -> msg) -> Cmd msg
puzzles toMsg =
    request
        { method = "GET"
        , url = "/api/puzzles"
        , body = Http.emptyBody
        , timeout = 10000
        , decoder = Decode.list puzzleEntryDecoder
        , toMsg = toMsg
        }


move : GameState -> Action -> (Result Error MoveResult -> msg) -> Cmd msg
move state action toMsg =
    request
        { method = "POST"
        , url = "/api/move"
        , body =
            Http.jsonBody
                (Encode.object
                    [ ( "state", encodeGameState state )
                    , ( "action", encodeAction action )
                    ]
                )
        , timeout = 10000
        , decoder = moveResultDecoder
        , toMsg = toMsg
        }


{-| O timeout (15 s) fica acima do teto de 10 s da busca no Prolog, para que o
normal seja receber o 422 com a mensagem "A busca demorou demais." (o teto fica em
`default_search_seconds/1`, no `backend/prolog/api.pl`).
-}
solve : GameState -> (Result Error (List Action) -> msg) -> Cmd msg
solve state toMsg =
    request
        { method = "POST"
        , url = "/api/solve"
        , body = Http.jsonBody (Encode.object [ ( "state", encodeGameState state ) ])
        , timeout = 15000
        , decoder = solutionDecoder
        , toMsg = toMsg
        }


hint : GameState -> (Result Error Hint -> msg) -> Cmd msg
hint state toMsg =
    request
        { method = "POST"
        , url = "/api/hint"
        , body = Http.jsonBody (Encode.object [ ( "state", encodeGameState state ) ])
        , timeout = 15000
        , decoder = hintDecoder
        , toMsg = toMsg
        }


{-| Pede um puzzle novo ao gerador. Com `Just seed`, repete o puzzle daquela
semente; com `Nothing`, o Prolog sorteia a semente. Cada tabuleiro sorteado
passa pelo solver, então o timeout é o mesmo de `solve` e `hint`.
-}
generate : Maybe Int -> (Result Error GeneratedPuzzle -> msg) -> Cmd msg
generate seed toMsg =
    request
        { method = "GET"
        , url =
            case seed of
                Just n ->
                    "/api/generate?seed=" ++ String.fromInt n

                Nothing ->
                    "/api/generate"
        , body = Http.emptyBody
        , timeout = 15000
        , decoder = generatedPuzzleDecoder
        , toMsg = toMsg
        }


request :
    { method : String
    , url : String
    , body : Http.Body
    , timeout : Float
    , decoder : Decoder a
    , toMsg : Result Error a -> msg
    }
    -> Cmd msg
request config =
    Http.request
        { method = config.method
        , headers = []
        , url = config.url
        , body = config.body
        , expect = expectApi config.toMsg config.decoder
        , timeout = Just config.timeout
        , tracker = Nothing
        }


{-| Versão própria de `Http.expectJson`. A original descarta o corpo das
respostas de erro, mas o nosso backend explica a recusa em `{"detail": "..."}`.
-}
expectApi : (Result Error a -> msg) -> Decoder a -> Http.Expect msg
expectApi toMsg decoder =
    Http.expectStringResponse toMsg (fromResponse decoder)


{-| Traduz uma resposta HTTP crua no nosso `Result Error a`. É uma função PURA
(não executa nada), e por isso os testes conseguem chamá-la com respostas
montadas à mão, sem servidor.
-}
fromResponse : Decoder a -> Http.Response String -> Result Error a
fromResponse decoder response =
    case response of
        Http.GoodStatus_ _ body ->
            Decode.decodeString decoder body
                |> Result.mapError (\err -> BadBody (Decode.errorToString err))

        Http.BadStatus_ metadata body ->
            Err (badStatus metadata.statusCode body)

        Http.BadUrl_ _ ->
            -- As URLs são constantes deste módulo; chegar aqui é, na
            -- prática, a requisição não ter saído do navegador.
            Err NetworkError

        Http.Timeout_ ->
            Err Timeout

        Http.NetworkError_ ->
            Err NetworkError


{-| Só um 422 cujo corpo tenha `detail` em texto é uma recusa explicada; o resto
(inclusive um 422 sem `detail` em texto) é falha do servidor.
-}
badStatus : Int -> String -> Error
badStatus status body =
    case ( status, Decode.decodeString (Decode.field "detail" Decode.string) body ) of
        ( 422, Ok detail ) ->
            Rejected detail

        _ ->
            ServerError status



-- DECODERS
--
-- Elm não converte JSON em valores "magicamente". Escrevemos DECODERS, que
-- descrevem a forma esperada do JSON. Se o JSON vier diferente, a decodificação
-- falha com uma mensagem de erro, em vez de gerar um valor inválido.


puzzleEntryDecoder : Decoder PuzzleEntry
puzzleEntryDecoder =
    Decode.map3 PuzzleEntry
        (Decode.field "id" Decode.int)
        (Decode.field "name" Decode.string)
        (Decode.field "game" gameDecoder)


{-| Lê `{"seed": 42, "game": {...}}` da rota `/api/generate`.
-}
generatedPuzzleDecoder : Decoder GeneratedPuzzle
generatedPuzzleDecoder =
    Decode.map2 GeneratedPuzzle
        (Decode.field "seed" Decode.int)
        (Decode.field "game" gameDecoder)


moveResultDecoder : Decoder MoveResult
moveResultDecoder =
    Decode.map2 MoveResult
        (Decode.field "game" gameDecoder)
        (Decode.field "events" (Decode.list eventDecoder))


hintDecoder : Decoder Hint
hintDecoder =
    Decode.map2 Hint
        (Decode.field "action" actionDecoder)
        (Decode.field "reason" Decode.string)


{-| Lê `{"actions": [...]}` da rota `/api/solve`.
-}
solutionDecoder : Decoder (List Action)
solutionDecoder =
    Decode.field "actions" (Decode.list actionDecoder)


gameDecoder : Decoder Game
gameDecoder =
    Decode.map3 Game
        (Decode.field "state" gameStateDecoder)
        (Decode.field "threats" (Decode.list positionDecoder))
        (Decode.field "actions" (Decode.list actionDecoder))


gameStateDecoder : Decoder GameState
gameStateDecoder =
    Decode.map8 GameState
        (Decode.field "knight" positionDecoder)
        (Decode.field "exit" positionDecoder)
        (Decode.field "walls" (Decode.list wallDecoder))
        (Decode.field "archers" (Decode.list archerDecoder))
        (Decode.field "decrees" decreesDecoder)
        (Decode.field "turn" nonNegativeIntDecoder)
        (Decode.field "limit" nonNegativeIntDecoder)
        (Decode.field "status" statusDecoder)
        |> andMap shadowDecoder


{-| Encadeia o nono campo do estado, já que `Json.Decode` só vai até `map8`.
`andMap decoderDoCampo decoderDaFunção` aplica a função ao valor do campo.
-}
andMap : Decoder a -> Decoder (a -> b) -> Decoder b
andMap =
    Decode.map2 (|>)


{-| A sombra é um campo OPCIONAL: a chave `shadow` só existe quando o puzzle
usa o Eco. Ausente, é `Nothing`; presente, tem de ser uma posição válida (um
`shadow` malformado faz o decoder falhar, como os demais campos). Não há valor
padrão que esconda uma mudança no contrato.
-}
shadowDecoder : Decoder (Maybe Position)
shadowDecoder =
    Decode.maybe (Decode.field "shadow" Decode.value)
        |> Decode.andThen
            (\present ->
                case present of
                    Nothing ->
                        Decode.succeed Nothing

                    Just _ ->
                        Decode.map Just (Decode.field "shadow" positionDecoder)
            )


{-| Turno e limite: inteiros a partir de 0, a mesma regra de `state_dict/2`
no Prolog.
-}
nonNegativeIntDecoder : Decoder Int
nonNegativeIntDecoder =
    Decode.int
        |> Decode.andThen
            (\n ->
                if n >= 0 then
                    Decode.succeed n

                else
                    Decode.fail ("inteiro negativo: " ++ String.fromInt n)
            )


{-| Lê `{"row": 5, "col": 1}`. Passa por `Castle.position`, que recusa casas
fora do tabuleiro.
-}
positionDecoder : Decoder Position
positionDecoder =
    Decode.map2 Tuple.pair
        (Decode.field "row" Decode.int)
        (Decode.field "col" Decode.int)
        |> Decode.andThen
            (\( r, c ) ->
                case Castle.position r c of
                    Just pos ->
                        Decode.succeed pos

                    Nothing ->
                        Decode.fail
                            ("posição fora do tabuleiro: linha "
                                ++ String.fromInt r
                                ++ ", coluna "
                                ++ String.fromInt c
                            )
            )


{-| Muralha: a posição e a direção ficam no mesmo objeto JSON
(`{"row", "col", "direction"}`).
-}
wallDecoder : Decoder Wall
wallDecoder =
    Decode.map2 Wall positionDecoder (Decode.field "direction" directionDecoder)


archerDecoder : Decoder Archer
archerDecoder =
    Decode.map2 Archer positionDecoder (Decode.field "direction" directionDecoder)


decreesDecoder : Decoder Decrees
decreesDecoder =
    Decode.map2 Decrees
        (Decode.field "wall" wallEffectDecoder)
        (Decode.field "push" pushRangeDecoder)


actionDecoder : Decoder Action
actionDecoder =
    Decode.field "type" Decode.string
        |> Decode.andThen
            (\kind ->
                case kind of
                    "step" ->
                        Decode.map Step (Decode.field "direction" directionDecoder)

                    "wait" ->
                        Decode.succeed Wait

                    "push" ->
                        Decode.map Push (Decode.field "direction" directionDecoder)

                    "rewrite" ->
                        Decode.map Rewrite (Decode.field "decree" decreeDecoder)

                    _ ->
                        Decode.fail ("tipo de ação desconhecido: " ++ kind)
            )


{-| Lê `{"type": "wall", "effect": "reflect"}`.
-}
decreeDecoder : Decoder Decree
decreeDecoder =
    Decode.field "type" Decode.string
        |> Decode.andThen
            (\kind ->
                case kind of
                    "wall" ->
                        Decode.map WallDecree (Decode.field "effect" wallEffectDecoder)

                    "push" ->
                        Decode.map PushDecree (Decode.field "effect" pushRangeDecoder)

                    _ ->
                        Decode.fail ("tipo de decreto desconhecido: " ++ kind)
            )


eventDecoder : Decoder Event
eventDecoder =
    Decode.field "type" Decode.string
        |> Decode.andThen
            (\kind ->
                case kind of
                    "knight_moved" ->
                        Decode.map2 KnightMoved
                            (Decode.field "from" positionDecoder)
                            (Decode.field "to" positionDecoder)

                    "knight_waited" ->
                        Decode.succeed KnightWaited

                    "wall_moved" ->
                        Decode.map2 WallMoved
                            (Decode.field "from" positionDecoder)
                            (Decode.field "to" positionDecoder)

                    "wall_bounced" ->
                        Decode.map2 WallBounced
                            (Decode.field "at" positionDecoder)
                            (Decode.field "direction" directionDecoder)

                    "arrow_fired" ->
                        Decode.map2 ArrowFired
                            (Decode.field "from" positionDecoder)
                            (Decode.field "path" (Decode.list positionDecoder))

                    "archer_pushed" ->
                        Decode.map2 ArcherPushed
                            (Decode.field "from" positionDecoder)
                            (Decode.field "to" positionDecoder)

                    "archer_removed" ->
                        Decode.map ArcherRemoved (Decode.field "at" positionDecoder)

                    "shadow_moved" ->
                        Decode.map2 ShadowMoved
                            (Decode.field "from" positionDecoder)
                            (Decode.field "to" positionDecoder)

                    "decree_rewritten" ->
                        Decode.map DecreeRewritten (Decode.field "decree" decreeDecoder)

                    "game_won" ->
                        Decode.succeed GameWon

                    "game_lost" ->
                        Decode.map GameLost (Decode.field "reason" lossReasonDecoder)

                    _ ->
                        Decode.fail ("tipo de evento desconhecido: " ++ kind)
            )


directionDecoder : Decoder Direction
directionDecoder =
    enumDecoder "direção"
        [ ( "up", Up ), ( "down", Down ), ( "left", Left ), ( "right", Right ) ]


wallEffectDecoder : Decoder WallEffect
wallEffectDecoder =
    enumDecoder "efeito de muralha" [ ( "block", Block ), ( "reflect", Reflect ) ]


pushRangeDecoder : Decoder PushRange
pushRangeDecoder =
    enumDecoder "alcance de empurrão" [ ( "single", Single ), ( "double", Double ) ]


statusDecoder : Decoder Status
statusDecoder =
    enumDecoder "status" [ ( "playing", Playing ), ( "won", Won ), ( "lost", Lost ) ]


lossReasonDecoder : Decoder LossReason
lossReasonDecoder =
    enumDecoder "motivo de derrota"
        [ ( "threatened", Threatened ), ( "turn_limit", TurnLimit ), ( "caught", Caught ) ]


{-| Lê uma string e a troca pelo valor correspondente da tabela. Texto fora da
tabela faz o decoder falhar; não existe valor padrão.
-}
enumDecoder : String -> List ( String, a ) -> Decoder a
enumDecoder name table =
    Decode.string
        |> Decode.andThen
            (\text ->
                case List.filter (\( key, _ ) -> key == text) table of
                    ( _, value ) :: _ ->
                        Decode.succeed value

                    [] ->
                        Decode.fail ("valor desconhecido para " ++ name ++ ": " ++ text)
            )



-- ENCODERS
--
-- O caminho inverso: valores Elm viram JSON no formato que `state_dict/2` e
-- `action_dict/2` aceitam. O servidor não guarda sessão, então o estado
-- completo é reenviado a cada requisição.


encodeGameState : GameState -> Encode.Value
encodeGameState state =
    Encode.object
        ([ ( "knight", encodePosition state.knight )
         , ( "exit", encodePosition state.exit )
         , ( "walls", Encode.list (\w -> encodePiece w.position w.direction) state.walls )
         , ( "archers", Encode.list (\a -> encodePiece a.position a.direction) state.archers )
         , ( "decrees"
           , Encode.object
                [ ( "wall", Encode.string (wallEffectToString state.decrees.wall) )
                , ( "push", Encode.string (pushRangeToString state.decrees.push) )
                ]
           )
         , ( "turn", Encode.int state.turn )
         , ( "limit", Encode.int state.limit )
         , ( "status", Encode.string (statusToString state.status) )
         ]
            ++ encodeShadow state.shadow
        )


{-| A chave `shadow` só é enviada quando há sombra, igual ao `state_dict/2`
do Prolog: um estado sem sombra tem o mesmo JSON de antes da mecânica.
-}
encodeShadow : Maybe Castle.Position -> List ( String, Encode.Value )
encodeShadow maybeShadow =
    case maybeShadow of
        Just pos ->
            [ ( "shadow", encodePosition pos ) ]

        Nothing ->
            []


encodeAction : Action -> Encode.Value
encodeAction action =
    case action of
        Step direction ->
            Encode.object
                [ ( "type", Encode.string "step" )
                , ( "direction", Encode.string (directionToString direction) )
                ]

        Wait ->
            Encode.object [ ( "type", Encode.string "wait" ) ]

        Push direction ->
            Encode.object
                [ ( "type", Encode.string "push" )
                , ( "direction", Encode.string (directionToString direction) )
                ]

        Rewrite decree ->
            Encode.object
                [ ( "type", Encode.string "rewrite" )
                , ( "decree", encodeDecree decree )
                ]


encodeDecree : Decree -> Encode.Value
encodeDecree decree =
    case decree of
        WallDecree effect ->
            Encode.object
                [ ( "type", Encode.string "wall" )
                , ( "effect", Encode.string (wallEffectToString effect) )
                ]

        PushDecree range ->
            Encode.object
                [ ( "type", Encode.string "push" )
                , ( "effect", Encode.string (pushRangeToString range) )
                ]


encodePosition : Position -> Encode.Value
encodePosition pos =
    Encode.object
        [ ( "row", Encode.int (Castle.row pos) )
        , ( "col", Encode.int (Castle.col pos) )
        ]


{-| Muralhas e arqueiros têm a mesma forma: posição e direção no mesmo objeto.
-}
encodePiece : Position -> Direction -> Encode.Value
encodePiece pos direction =
    Encode.object
        [ ( "row", Encode.int (Castle.row pos) )
        , ( "col", Encode.int (Castle.col pos) )
        , ( "direction", Encode.string (directionToString direction) )
        ]


directionToString : Direction -> String
directionToString direction =
    case direction of
        Up ->
            "up"

        Down ->
            "down"

        Left ->
            "left"

        Right ->
            "right"


wallEffectToString : WallEffect -> String
wallEffectToString effect =
    case effect of
        Block ->
            "block"

        Reflect ->
            "reflect"


pushRangeToString : PushRange -> String
pushRangeToString range =
    case range of
        Single ->
            "single"

        Double ->
            "double"


statusToString : Status -> String
statusToString status =
    case status of
        Playing ->
            "playing"

        Won ->
            "won"

        Lost ->
            "lost"
