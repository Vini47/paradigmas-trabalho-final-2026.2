module ApiTest exposing (suite)

{-| Testes da fronteira entre `Api` e o JSON do servidor:

  - as respostas reais do Prolog (`Fixtures`) são decodificadas;
  - o que o encoder escreve, o decoder lê de volta (`decode (encode x) == Ok x`);
  - cada evento do contrato é aceito, e entradas fora do contrato são recusadas.

-}

import Api
import Castle
    exposing
        ( Action(..)
        , Decree(..)
        , Decrees
        , Direction(..)
        , Event(..)
        , GameState
        , LossReason(..)
        , Position
        , PushRange(..)
        , Status(..)
        , WallEffect(..)
        )
import Dict
import Expect
import Fixtures
import Http
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Test exposing (Test, describe, test)


{-| Constrói uma posição que o teste sabe ser válida.
-}
at : Int -> Int -> Position
at r c =
    case Castle.position r c of
        Just p ->
            p

        Nothing ->
            Debug.todo "posição de teste fora do tabuleiro"


{-| Decodifica um texto JSON com o decoder dado.
-}
decode : Decoder a -> String -> Result String a
decode decoder text =
    Decode.decodeString decoder text
        |> Result.mapError Decode.errorToString


{-| Passa um valor pelo encoder e depois pelo decoder.
-}
roundTrip : (a -> Encode.Value) -> Decoder a -> a -> Result String a
roundTrip encoder decoder value =
    Decode.decodeValue decoder (encoder value)
        |> Result.mapError Decode.errorToString


expectErr : Result String a -> Expect.Expectation
expectErr result =
    case result of
        Ok _ ->
            Expect.fail "esperava uma falha de decodificação, mas decodificou"

        Err _ ->
            Expect.pass


expectErrContaining : String -> Result String a -> Expect.Expectation
expectErrContaining fragment result =
    case result of
        Ok _ ->
            Expect.fail "esperava uma falha de decodificação, mas decodificou"

        Err message ->
            if String.contains fragment message then
                Expect.pass

            else
                Expect.fail ("a mensagem de erro deveria conter \"" ++ fragment ++ "\", mas é: " ++ message)


suite : Test
suite =
    describe "Api"
        [ fixturesTests
        , roundTripTests
        , encodedShapeTests
        , eventTests
        , failureTests
        , errorTextTests
        , encoderAgainstPrologTests
        , movePairTests
        , responseTests
        , shadowTests
        ]



-- O ENCODER CONTRA O JSON REAL DO PROLOG
--
-- `decode (encode x) == Ok x` só prova que encoder e decoder concordam entre
-- si. Aqui o estado que o Prolog escreveu (nas fixtures) é decodificado e
-- reescrito pelo nosso encoder; o resultado tem de ser o MESMO JSON, a menos da
-- ordem das chaves. Assim um campo renomeado no encoder é pego aqui.


{-| Reescreve qualquer JSON numa forma canônica (chaves de objeto em ordem
alfabética, sem espaços), para comparar dois JSON sem depender da ordem.
-}
canonical : Decoder String
canonical =
    Decode.oneOf
        [ Decode.null "null"
        , Decode.map
            (\b ->
                if b then
                    "true"

                else
                    "false"
            )
            Decode.bool
        , Decode.map String.fromInt Decode.int
        , Decode.map (Encode.encode 0 << Encode.string) Decode.string
        , Decode.map (\items -> "[" ++ String.join "," items ++ "]")
            (Decode.list (Decode.lazy (\_ -> canonical)))
        , Decode.map
            (\pairs ->
                "{"
                    ++ String.join ","
                        (List.map (\( key, value ) -> Encode.encode 0 (Encode.string key) ++ ":" ++ value)
                            (List.sortBy Tuple.first pairs)
                        )
                    ++ "}"
            )
            (Decode.keyValuePairs (Decode.lazy (\_ -> canonical)))
        ]


{-| Lê `game.state` de uma fixture duas vezes: cru (como o Prolog escreveu) e
passando por `gameStateDecoder` e `encodeGameState`.
-}
reencodedState : List String -> String -> Expect.Expectation
reencodedState path json =
    let
        raw =
            Decode.decodeString (Decode.at path canonical) json

        reencoded =
            Decode.decodeString (Decode.at path Api.gameStateDecoder) json
                |> Result.map (Api.encodeGameState >> Encode.encode 0)
                |> Result.andThen (Decode.decodeString canonical)
    in
    case ( raw, reencoded ) of
        ( Ok expected, Ok actual ) ->
            Expect.equal expected actual

        _ ->
            Expect.fail "não consegui ler o state da fixture"


encoderAgainstPrologTests : Test
encoderAgainstPrologTests =
    describe "encodeGameState reproduz o JSON do Prolog"
        [ test "estado inicial do puzzle 1 (puzzleEntryJson)" <|
            \_ -> reencodedState [ "game", "state" ] Fixtures.puzzleEntryJson
        , test "estado depois de andar (moveResultJson)" <|
            \_ -> reencodedState [ "game", "state" ] Fixtures.moveResultJson
        , describe "estados com arqueiros e decretos (jogadas gravadas)"
            (List.concatMap
                (\( name, json ) ->
                    [ test (name ++ ": state da requisição") <|
                        \_ -> reencodedState [ "request", "state" ] json
                    , test (name ++ ": state da resposta") <|
                        \_ -> reencodedState [ "response", "game", "state" ] json
                    ]
                )
                movePairs
            )
        ]


{-| As jogadas gravadas com requisição e resposta (`{"request", "response"}`).
-}
movePairs : List ( String, String )
movePairs =
    [ ( "pushMoveJson", Fixtures.pushMoveJson )
    , ( "waitLossJson", Fixtures.waitLossJson )
    , ( "rewriteMoveJson", Fixtures.rewriteMoveJson )
    , ( "winMoveJson", Fixtures.winMoveJson )
    ]


{-| Decodifica a resposta de uma jogada gravada.
-}
decodeMovePair : String -> Result Decode.Error Api.MoveResult
decodeMovePair =
    Decode.decodeString (Decode.field "response" Api.moveResultDecoder)


{-| A ação da requisição gravada, lida pelo nosso decoder e escrita de volta
pelo nosso encoder, tem de ser o mesmo JSON que o Prolog aceitou.
-}
reencodedAction : String -> Expect.Expectation
reencodedAction json =
    let
        path =
            [ "request", "action" ]

        raw =
            Decode.decodeString (Decode.at path canonical) json

        reencoded =
            Decode.decodeString (Decode.at path Api.actionDecoder) json
                |> Result.map (Api.encodeAction >> Encode.encode 0)
                |> Result.andThen (Decode.decodeString canonical)
    in
    case ( raw, reencoded ) of
        ( Ok expected, Ok actual ) ->
            Expect.equal expected actual

        _ ->
            Expect.fail "não consegui ler a ação da fixture"


movePairTests : Test
movePairTests =
    describe "jogadas reais com arqueiros e todos os eventos"
        [ test "pushMoveJson: arqueiro empurrado, esmagado e muralha ricocheteando" <|
            \_ ->
                case decodeMovePair Fixtures.pushMoveJson of
                    Ok result ->
                        Expect.all
                            [ \r -> List.take 2 r.events |> List.map eventKind |> Expect.equal [ "archer_pushed", "archer_removed" ]
                            , \r -> List.any (\e -> eventKind e == "wall_bounced") r.events |> Expect.equal True
                            , \r -> Expect.equal False (List.isEmpty r.game.threats)
                            , \r -> Expect.equal 1 (List.length r.game.state.archers)
                            ]
                            result

                    Err err ->
                        Expect.fail (Decode.errorToString err)
        , test "waitLossJson: flecha refletida e derrota por ameaça" <|
            \_ ->
                case decodeMovePair Fixtures.waitLossJson of
                    Ok result ->
                        Expect.all
                            [ \r -> r.game.state.status |> Expect.equal Lost
                            , \r -> r.game.actions |> Expect.equal []
                            , \r -> List.reverse r.events |> List.head |> Expect.equal (Just (GameLost Threatened))
                            , \r -> List.any (\e -> eventKind e == "arrow_fired") r.events |> Expect.equal True
                            , \r -> r.game.state.decrees.wall |> Expect.equal Reflect
                            ]
                            result

                    Err err ->
                        Expect.fail (Decode.errorToString err)
        , test "rewriteMoveJson: decreto reescrito e empurrão entre as jogadas" <|
            \_ ->
                case decodeMovePair Fixtures.rewriteMoveJson of
                    Ok result ->
                        Expect.all
                            [ \r -> List.head r.events |> Expect.equal (Just (DecreeRewritten (WallDecree Reflect)))
                            , \r -> List.member (Push Right) r.game.actions |> Expect.equal True
                            , \r -> Expect.equal False (List.isEmpty r.game.threats)
                            ]
                            result

                    Err err ->
                        Expect.fail (Decode.errorToString err)
        , test "winMoveJson: vitória" <|
            \_ ->
                case decodeMovePair Fixtures.winMoveJson of
                    Ok result ->
                        Expect.all
                            [ \r -> r.game.state.status |> Expect.equal Won
                            , \r -> List.reverse r.events |> List.head |> Expect.equal (Just GameWon)
                            ]
                            result

                    Err err ->
                        Expect.fail (Decode.errorToString err)
        , describe "a ação de cada requisição gravada volta igual pelo encoder"
            (List.map (\( name, json ) -> test name (\_ -> reencodedAction json)) movePairs)
        ]


{-| Nome do evento no contrato, para comparar listas sem montar posições.
-}
eventKind : Event -> String
eventKind event =
    case event of
        KnightMoved _ _ ->
            "knight_moved"

        KnightWaited ->
            "knight_waited"

        WallMoved _ _ ->
            "wall_moved"

        WallBounced _ _ ->
            "wall_bounced"

        ArrowFired _ _ ->
            "arrow_fired"

        ArcherPushed _ _ ->
            "archer_pushed"

        ArcherRemoved _ ->
            "archer_removed"

        ShadowMoved _ _ ->
            "shadow_moved"

        DecreeRewritten _ ->
            "decree_rewritten"

        GameWon ->
            "game_won"

        GameLost _ ->
            "game_lost"



-- RESPOSTAS HTTP -> Result Error a


metadata : Int -> Http.Metadata
metadata status =
    { url = "/api/move", statusCode = status, statusText = "", headers = Dict.empty }


responseTests : Test
responseTests =
    let
        decodeId =
            Decode.field "id" Decode.int
    in
    describe "fromResponse"
        [ test "422 com detail em texto vira Rejected" <|
            \_ ->
                Api.fromResponse decodeId (Http.BadStatus_ (metadata 422) "{\"detail\": \"A partida já terminou.\"}")
                    |> Expect.equal (Err (Api.Rejected "A partida já terminou."))
        , test "422 com detail em lista (validação do FastAPI) vira ServerError" <|
            \_ ->
                Api.fromResponse decodeId (Http.BadStatus_ (metadata 422) "{\"detail\": [{\"msg\": \"x\"}]}")
                    |> Expect.equal (Err (Api.ServerError 422))
        , test "502 com corpo vazio (proxy do Vite, backend parado) vira ServerError" <|
            \_ ->
                Api.fromResponse decodeId (Http.BadStatus_ (metadata 502) "")
                    |> Expect.equal (Err (Api.ServerError 502))
        , test "500 mesmo com detail em texto vira ServerError" <|
            \_ ->
                Api.fromResponse decodeId (Http.BadStatus_ (metadata 500) "{\"detail\": \"boom\"}")
                    |> Expect.equal (Err (Api.ServerError 500))
        , test "200 que não decodifica vira BadBody" <|
            \_ ->
                case Api.fromResponse decodeId (Http.GoodStatus_ (metadata 200) "{\"nope\": 1}") of
                    Err (Api.BadBody _) ->
                        Expect.pass

                    other ->
                        Expect.fail ("esperava BadBody, veio " ++ Debug.toString other)
        , test "200 válido vira Ok" <|
            \_ ->
                Api.fromResponse decodeId (Http.GoodStatus_ (metadata 200) "{\"id\": 1}")
                    |> Expect.equal (Ok 1)
        , test "Timeout_ vira Timeout" <|
            \_ ->
                Api.fromResponse decodeId Http.Timeout_
                    |> Expect.equal (Err Api.Timeout)
        , test "NetworkError_ vira NetworkError" <|
            \_ ->
                Api.fromResponse decodeId Http.NetworkError_
                    |> Expect.equal (Err Api.NetworkError)
        ]



-- FIXTURES (respostas reais da API para o puzzle 1)


fixturesTests : Test
fixturesTests =
    describe "fixtures geradas pelo Prolog"
        [ test "puzzleEntryJson: puzzle 1 com a partida inicial" <|
            \_ ->
                case decode Api.puzzleEntryDecoder Fixtures.puzzleEntryJson of
                    Ok entry ->
                        Expect.all
                            [ \e -> Expect.equal 1 e.id
                            , \e -> Expect.equal "O Empurrão Decisivo" e.name
                            , \e -> Expect.equal (at 2 1) e.game.state.knight
                            , \e -> Expect.equal (at 2 4) e.game.state.exit
                            , \e -> Expect.equal [ { position = at 2 3, direction = Up } ] e.game.state.walls
                            , \e -> Expect.equal [ { position = at 2 2, direction = Up } ] e.game.state.archers
                            , \e -> Expect.equal { wall = Block, push = Single } e.game.state.decrees
                            , \e -> Expect.equal ( 0, 4, Playing ) ( e.game.state.turn, e.game.state.limit, e.game.state.status )
                            , \e -> Expect.equal [ at 0 2, at 1 2 ] e.game.threats
                            , \e ->
                                Expect.equal
                                    [ Wait
                                    , Push Right
                                    , Rewrite (PushDecree Double)
                                    , Rewrite (WallDecree Reflect)
                                    , Step Down
                                    , Step Left
                                    , Step Up
                                    ]
                                    e.game.actions
                            ]
                            entry

                    Err message ->
                        Expect.fail message
        , test "moveResultJson: push right remove o arqueiro" <|
            \_ ->
                case decode Api.moveResultDecoder Fixtures.moveResultJson of
                    Ok result ->
                        Expect.all
                            [ \r -> Expect.equal (at 2 1) r.game.state.knight
                            , \r -> Expect.equal 1 r.game.state.turn
                            , \r -> Expect.equal [ { position = at 1 3, direction = Up } ] r.game.state.walls
                            , \r -> Expect.equal [] r.game.state.archers
                            , \r ->
                                Expect.equal
                                    [ ArcherRemoved (at 2 2)
                                    , WallMoved (at 2 3) (at 1 3)
                                    ]
                                    r.events
                            , \r -> Expect.equal True (Castle.isLegal r.game (Step Right))
                            ]
                            result

                    Err message ->
                        Expect.fail message
        , test "solutionJson: empurrar e andar até a saída" <|
            \_ ->
                decode Api.solutionDecoder Fixtures.solutionJson
                    |> Expect.equal (Ok [ Push Right, Step Right, Step Right, Step Right ])
        , test "hintJson: empurrar para a direita, com justificativa" <|
            \_ ->
                case decode Api.hintDecoder Fixtures.hintJson of
                    Ok hint ->
                        Expect.all
                            [ \h -> Expect.equal (Push Right) h.action
                            , \h -> Expect.equal True (String.contains "Caminho mais curto: 4" h.reason)
                            ]
                            hint

                    Err message ->
                        Expect.fail message
        , test "generatedPuzzleJson: semente 1, com arqueiros e casas ameaçadas" <|
            \_ ->
                case decode Api.generatedPuzzleDecoder Fixtures.generatedPuzzleJson of
                    Ok generated ->
                        Expect.all
                            [ \g -> Expect.equal 1 g.seed
                            , \g -> Expect.equal (at 5 4) g.game.state.knight
                            , \g -> Expect.equal (at 2 0) g.game.state.exit
                            , \g -> Expect.equal [ { position = at 2 3, direction = Down }, { position = at 3 3, direction = Down } ] g.game.state.archers
                            , \g -> Expect.equal Nothing g.game.state.shadow
                            , \g -> Expect.equal ( 0, 12, Playing ) ( g.game.state.turn, g.game.state.limit, g.game.state.status )
                            , \g -> Expect.equal [ at 4 3, at 5 3 ] g.game.threats
                            , \g -> Expect.equal False (Castle.isLegal g.game (Step Down))
                            ]
                            generated

                    Err message ->
                        Expect.fail message
        , test "generatedPuzzleDecoder recusa resposta sem seed" <|
            \_ ->
                decode Api.generatedPuzzleDecoder
                    (String.replace "\"seed\": 1" "\"semente\": 1" Fixtures.generatedPuzzleJson)
                    |> expectErrContaining "seed"
        , test "generatedPuzzleDecoder recusa seed que não é inteira" <|
            \_ ->
                decode Api.generatedPuzzleDecoder
                    (String.replace "\"seed\": 1" "\"seed\": \"1\"" Fixtures.generatedPuzzleJson)
                    |> expectErr
        ]



-- IDA E VOLTA (encoder -> decoder)


{-| Estado com muralhas, arqueiros e os dois decretos fora do padrão.
-}
richState : GameState
richState =
    { knight = at 0 0
    , exit = at 5 5
    , walls = [ { position = at 2 2, direction = Right }, { position = at 3 1, direction = Down } ]
    , archers = [ { position = at 3 4, direction = Up }, { position = at 0 5, direction = Left } ]
    , decrees = { wall = Reflect, push = Double }
    , turn = 3
    , limit = 10
    , status = Playing
    , shadow = Nothing
    }


allActions : List Action
allActions =
    List.concat
        [ List.map Step directions
        , [ Wait ]
        , List.map Push directions
        , [ Rewrite (WallDecree Block)
          , Rewrite (WallDecree Reflect)
          , Rewrite (PushDecree Single)
          , Rewrite (PushDecree Double)
          ]
        ]


directions : List Direction
directions =
    [ Up, Down, Left, Right ]


roundTripTests : Test
roundTripTests =
    describe "decode (encode x) == Ok x"
        [ test "GameState com muralhas, arqueiros e os dois decretos" <|
            \_ ->
                roundTrip Api.encodeGameState Api.gameStateDecoder richState
                    |> Expect.equal (Ok richState)
        , test "GameState vazio (sem muralhas nem arqueiros)" <|
            \_ ->
                let
                    bare =
                        { richState | walls = [], archers = [], decrees = { wall = Block, push = Single } }
                in
                roundTrip Api.encodeGameState Api.gameStateDecoder bare
                    |> Expect.equal (Ok bare)
        , describe "GameState em cada status"
            (List.map
                (\( name, status ) ->
                    test name <|
                        \_ ->
                            roundTrip Api.encodeGameState Api.gameStateDecoder { richState | status = status }
                                |> Expect.equal (Ok { richState | status = status })
                )
                [ ( "playing", Playing ), ( "won", Won ), ( "lost", Lost ) ]
            )
        , test "GameState com uma sombra" <|
            \_ ->
                let
                    withShadow =
                        { richState | shadow = Just (at 2 3) }
                in
                roundTrip Api.encodeGameState Api.gameStateDecoder withShadow
                    |> Expect.equal (Ok withShadow)
        , describe "cada forma de Action"
            (List.map
                (\action ->
                    test (Castle.actionLabel action) <|
                        \_ ->
                            roundTrip Api.encodeAction Api.actionDecoder action
                                |> Expect.equal (Ok action)
                )
                allActions
            )
        ]


{-| O texto que o encoder escreve é o que `action_dict/2` do Prolog aceita.
-}
encodedShapeTests : Test
encodedShapeTests =
    describe "forma do JSON enviado ao servidor"
        [ test "step" <|
            \_ ->
                Encode.encode 0 (Api.encodeAction (Step Up))
                    |> Expect.equal """{"type":"step","direction":"up"}"""
        , test "wait" <|
            \_ ->
                Encode.encode 0 (Api.encodeAction Wait)
                    |> Expect.equal """{"type":"wait"}"""
        , test "push" <|
            \_ ->
                Encode.encode 0 (Api.encodeAction (Push Left))
                    |> Expect.equal """{"type":"push","direction":"left"}"""
        , test "rewrite" <|
            \_ ->
                Encode.encode 0 (Api.encodeAction (Rewrite (WallDecree Reflect)))
                    |> Expect.equal """{"type":"rewrite","decree":{"type":"wall","effect":"reflect"}}"""
        , test "estado: posição e direção da muralha no mesmo objeto" <|
            \_ ->
                Encode.encode 0 (Api.encodeGameState { richState | archers = [], walls = [ { position = at 2 2, direction = Right } ] })
                    |> String.contains """"walls":[{"row":2,"col":2,"direction":"right"}]"""
                    |> Expect.equal True
        ]



-- EVENTOS (JSON escrito à mão, no formato de event_dict/2)


eventTests : Test
eventTests =
    describe "eventDecoder"
        [ eventCase "knight_moved"
            """{"type":"knight_moved","from":{"row":5,"col":0},"to":{"row":5,"col":1}}"""
            (KnightMoved (at 5 0) (at 5 1))
        , eventCase "knight_waited"
            """{"type":"knight_waited"}"""
            KnightWaited
        , eventCase "wall_moved"
            """{"type":"wall_moved","from":{"row":5,"col":3},"to":{"row":4,"col":3}}"""
            (WallMoved (at 5 3) (at 4 3))
        , eventCase "wall_bounced"
            """{"type":"wall_bounced","at":{"row":0,"col":3},"direction":"down"}"""
            (WallBounced (at 0 3) Down)
        , eventCase "arrow_fired"
            """{"type":"arrow_fired","from":{"row":2,"col":0},"path":[{"row":2,"col":1},{"row":2,"col":2}]}"""
            (ArrowFired (at 2 0) [ at 2 1, at 2 2 ])
        , eventCase "arrow_fired com trajetória vazia"
            """{"type":"arrow_fired","from":{"row":2,"col":0},"path":[]}"""
            (ArrowFired (at 2 0) [])
        , eventCase "archer_pushed"
            """{"type":"archer_pushed","from":{"row":3,"col":4},"to":{"row":3,"col":5}}"""
            (ArcherPushed (at 3 4) (at 3 5))
        , eventCase "archer_removed"
            """{"type":"archer_removed","at":{"row":3,"col":5}}"""
            (ArcherRemoved (at 3 5))
        , eventCase "shadow_moved"
            """{"type":"shadow_moved","from":{"row":2,"col":4},"to":{"row":2,"col":3}}"""
            (ShadowMoved (at 2 4) (at 2 3))
        , eventCase "decree_rewritten (muralha)"
            """{"type":"decree_rewritten","decree":{"type":"wall","effect":"reflect"}}"""
            (DecreeRewritten (WallDecree Reflect))
        , eventCase "decree_rewritten (empurrão)"
            """{"type":"decree_rewritten","decree":{"type":"push","effect":"double"}}"""
            (DecreeRewritten (PushDecree Double))
        , eventCase "game_won"
            """{"type":"game_won"}"""
            GameWon
        , eventCase "game_lost (threatened)"
            """{"type":"game_lost","reason":"threatened"}"""
            (GameLost Threatened)
        , eventCase "game_lost (turn_limit)"
            """{"type":"game_lost","reason":"turn_limit"}"""
            (GameLost TurnLimit)
        , eventCase "game_lost (caught)"
            """{"type":"game_lost","reason":"caught"}"""
            (GameLost Caught)
        ]


eventCase : String -> String -> Event -> Test
eventCase name json expected =
    test name <|
        \_ ->
            decode Api.eventDecoder json
                |> Expect.equal (Ok expected)



-- SOMBRA (campo opcional do estado)


shadowTests : Test
shadowTests =
    let
        base =
            """{"knight":{"row":2,"col":0},"exit":{"row":2,"col":2},"walls":[],"archers":[],"decrees":{"wall":"block","push":"single"},"turn":0,"limit":5,"status":"playing"}"""

        withShadow =
            """{"knight":{"row":2,"col":0},"exit":{"row":2,"col":2},"walls":[],"archers":[],"decrees":{"wall":"block","push":"single"},"turn":0,"limit":5,"status":"playing","shadow":{"row":2,"col":5}}"""
    in
    describe "sombra (campo opcional do estado)"
        [ test "sem a chave shadow, é Nothing" <|
            \_ ->
                decode Api.gameStateDecoder base
                    |> Result.map .shadow
                    |> Expect.equal (Ok Nothing)
        , test "com a chave shadow, é Just a posição" <|
            \_ ->
                decode Api.gameStateDecoder withShadow
                    |> Result.map .shadow
                    |> Expect.equal (Ok (Just (at 2 5)))
        , test "uma sombra fora do tabuleiro faz o decoder falhar" <|
            \_ ->
                decode Api.gameStateDecoder
                    (String.replace "{\"row\":2,\"col\":5}" "{\"row\":6,\"col\":0}" withShadow)
                    |> expectErrContaining "fora do tabuleiro"
        , test "sem sombra, o encoder não escreve a chave shadow" <|
            \_ ->
                Encode.encode 0 (Api.encodeGameState richState)
                    |> String.contains "shadow"
                    |> Expect.equal False
        ]



-- ENTRADAS INVÁLIDAS


failureTests : Test
failureTests =
    describe "entradas fora do contrato falham"
        [ test "linha 6 (fora do tabuleiro)" <|
            \_ ->
                decode Api.eventDecoder """{"type":"archer_removed","at":{"row":6,"col":0}}"""
                    |> expectErrContaining "fora do tabuleiro"
        , test "coluna -1 (fora do tabuleiro)" <|
            \_ ->
                decode Api.eventDecoder """{"type":"archer_removed","at":{"row":0,"col":-1}}"""
                    |> expectErrContaining "fora do tabuleiro"
        , test "direção \"north\"" <|
            \_ ->
                decode Api.actionDecoder """{"type":"step","direction":"north"}"""
                    |> expectErrContaining "north"
        , test "tipo de evento desconhecido" <|
            \_ ->
                decode Api.eventDecoder """{"type":"knight_flew"}"""
                    |> expectErrContaining "knight_flew"
        , test "estado sem o campo knight" <|
            \_ ->
                decode Api.gameStateDecoder
                    """{"exit":{"row":5,"col":5},"walls":[],"archers":[],"decrees":{"wall":"block","push":"single"},"turn":0,"limit":8,"status":"playing"}"""
                    |> expectErrContaining "knight"
        , test "estado com cavaleiro fora do tabuleiro" <|
            \_ ->
                decode Api.gameStateDecoder
                    """{"knight":{"row":6,"col":0},"exit":{"row":5,"col":5},"walls":[],"archers":[],"decrees":{"wall":"block","push":"single"},"turn":0,"limit":8,"status":"playing"}"""
                    |> expectErrContaining "fora do tabuleiro"
        , test "turno negativo" <|
            \_ ->
                decode Api.gameStateDecoder
                    """{"knight":{"row":0,"col":0},"exit":{"row":5,"col":5},"walls":[],"archers":[],"decrees":{"wall":"block","push":"single"},"turn":-1,"limit":8,"status":"playing"}"""
                    |> expectErrContaining "negativo"
        , test "limite negativo" <|
            \_ ->
                decode Api.gameStateDecoder
                    """{"knight":{"row":0,"col":0},"exit":{"row":5,"col":5},"walls":[],"archers":[],"decrees":{"wall":"block","push":"single"},"turn":0,"limit":-1,"status":"playing"}"""
                    |> expectErrContaining "negativo"
        , test "status desconhecido" <|
            \_ ->
                decode Api.gameStateDecoder
                    """{"knight":{"row":0,"col":0},"exit":{"row":5,"col":5},"walls":[],"archers":[],"decrees":{"wall":"block","push":"single"},"turn":0,"limit":8,"status":"paused"}"""
                    |> expectErrContaining "paused"
        , test "efeito de decreto desconhecido" <|
            \_ ->
                decode Api.gameStateDecoder
                    """{"knight":{"row":0,"col":0},"exit":{"row":5,"col":5},"walls":[],"archers":[],"decrees":{"wall":"melt","push":"single"},"turn":0,"limit":8,"status":"playing"}"""
                    |> expectErrContaining "melt"
        , test "tipo de ação desconhecido" <|
            \_ ->
                decode Api.actionDecoder """{"type":"jump"}"""
                    |> expectErrContaining "jump"
        , test "step sem direção" <|
            \_ ->
                decode Api.actionDecoder """{"type":"step"}"""
                    |> expectErr
        , test "rewrite sem decreto" <|
            \_ ->
                decode Api.actionDecoder """{"type":"rewrite"}"""
                    |> expectErr
        , test "tipo de decreto desconhecido" <|
            \_ ->
                decode Api.actionDecoder """{"type":"rewrite","decree":{"type":"moat","effect":"block"}}"""
                    |> expectErrContaining "moat"
        , test "motivo de derrota desconhecido" <|
            \_ ->
                decode Api.eventDecoder """{"type":"game_lost","reason":"boredom"}"""
                    |> expectErrContaining "boredom"
        , test "game_lost sem motivo" <|
            \_ ->
                decode Api.eventDecoder """{"type":"game_lost"}"""
                    |> expectErr
        , test "ameaça fora do tabuleiro dentro de um Game" <|
            \_ ->
                decode Api.gameDecoder
                    ("""{"state":""" ++ validStateJson ++ ""","threats":[{"row":9,"col":9}],"actions":[]}""")
                    |> expectErrContaining "fora do tabuleiro"
        , test "ação desconhecida dentro de um Game" <|
            \_ ->
                decode Api.gameDecoder
                    ("""{"state":""" ++ validStateJson ++ ""","threats":[],"actions":[{"type":"jump"}]}""")
                    |> expectErrContaining "jump"
        , test "resposta de jogada sem a lista de eventos" <|
            \_ ->
                decode Api.moveResultDecoder """{"game":{}}"""
                    |> expectErr
        ]


validStateJson : String
validStateJson =
    """{"knight":{"row":0,"col":0},"exit":{"row":5,"col":5},"walls":[],"archers":[],"decrees":{"wall":"block","push":"single"},"turn":0,"limit":8,"status":"playing"}"""



-- TEXTOS DOS ERROS


errorTextTests : Test
errorTextTests =
    describe "errorToString"
        [ test "Rejected devolve o detail do servidor" <|
            \_ ->
                Api.errorToString (Api.Rejected "Jogada ilegal.")
                    |> Expect.equal "Jogada ilegal."
        , test "ServerError diz que o servidor não respondeu e pode estar desligado" <|
            \_ ->
                Api.errorToString (Api.ServerError 502)
                    |> Expect.all
                        [ \text -> Expect.equal True (String.contains "502" text)
                        , \text -> Expect.equal True (String.contains "não respondeu" text)
                        , \text -> Expect.equal True (String.contains "desligado" text)
                        ]
        , test "BadBody carrega a mensagem do decoder" <|
            \_ ->
                Api.errorToString (Api.BadBody "faltou knight")
                    |> String.contains "faltou knight"
                    |> Expect.equal True
        , test "NetworkError e Timeout têm mensagens distintas" <|
            \_ ->
                Api.errorToString Api.NetworkError
                    |> Expect.notEqual (Api.errorToString Api.Timeout)
        ]
