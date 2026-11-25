module CastleTest exposing (suite)

{-| Testes do domínio puro: a fronteira entre `Castle` e quem o consome
(`Api` decodifica posições e `Main` desenha o tabuleiro).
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
        , Piece(..)
        , Position
        , PushRange(..)
        , Status(..)
        , Wall
        , WallEffect(..)
        )
import Expect
import Set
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


decrees : Decrees
decrees =
    { wall = Block, push = Single }


state : GameState
state =
    { knight = at 0 0
    , exit = at 5 5
    , walls = [ { position = at 2 2, direction = Right } ]
    , archers = [ { position = at 3 4, direction = Up } ]
    , decrees = decrees
    , turn = 3
    , limit = 10
    , status = Playing
    , shadow = Nothing
    }


game : Game
game =
    { state = state
    , threats = [ at 1 1 ]
    , actions = [ Wait, Step Down, Step Right ]
    }


suite : Test
suite =
    describe "Castle"
        [ describe "position"
            [ test "aceita os cantos do tabuleiro" <|
                \_ ->
                    Expect.equal
                        [ True, True ]
                        [ Castle.position 0 0 /= Nothing
                        , Castle.position 5 5 /= Nothing
                        ]
            , test "rejeita linha ou coluna fora de 0 a 5" <|
                \_ ->
                    Expect.equal
                        [ Nothing, Nothing, Nothing, Nothing ]
                        [ Castle.position -1 0
                        , Castle.position 6 0
                        , Castle.position 0 -1
                        , Castle.position 0 6
                        ]
            , test "row e col devolvem as coordenadas originais" <|
                \_ ->
                    Expect.equal ( 2, 4 ) ( Castle.row (at 2 4), Castle.col (at 2 4) )
            ]
        , describe "allPositions"
            [ test "tem 36 casas distintas" <|
                \_ ->
                    Castle.allPositions
                        |> List.map (\p -> ( Castle.row p, Castle.col p ))
                        |> Set.fromList
                        |> Set.size
                        |> Expect.equal 36
            , test "vai de (0,0) a (5,5) em ordem de linha" <|
                \_ ->
                    let
                        coords =
                            List.map (\p -> ( Castle.row p, Castle.col p )) Castle.allPositions
                    in
                    Expect.equal
                        ( List.head coords, List.drop 6 coords |> List.head, List.reverse coords |> List.head )
                        ( Just ( 0, 0 ), Just ( 1, 0 ), Just ( 5, 5 ) )
            ]
        , describe "otherDecree"
            [ test "troca cada decreto pelo outro valor da mesma família" <|
                \_ ->
                    [ WallDecree Block, WallDecree Reflect, PushDecree Single, PushDecree Double ]
                        |> List.map Castle.otherDecree
                        |> Expect.equal
                            [ WallDecree Reflect, WallDecree Block, PushDecree Double, PushDecree Single ]
            , test "duas trocas restauram o decreto original" <|
                \_ ->
                    [ WallDecree Block, WallDecree Reflect, PushDecree Single, PushDecree Double ]
                        |> List.map (Castle.otherDecree >> Castle.otherDecree)
                        |> Expect.equal
                            [ WallDecree Block, WallDecree Reflect, PushDecree Single, PushDecree Double ]
            ]
        , describe "isLegal"
            [ test "verdadeiro para ação em game.actions" <|
                \_ -> Castle.isLegal game (Step Down) |> Expect.equal True
            , test "falso para ação fora de game.actions" <|
                \_ -> Castle.isLegal game (Step Up) |> Expect.equal False
            ]
        , describe "isThreatened"
            [ test "verdadeiro para casa em game.threats" <|
                \_ -> Castle.isThreatened game (at 1 1) |> Expect.equal True
            , test "falso para casa fora de game.threats" <|
                \_ -> Castle.isThreatened game (at 0 1) |> Expect.equal False
            ]
        , describe "pieceAt"
            [ test "cavaleiro" <|
                \_ -> Castle.pieceAt state (at 0 0) |> Expect.equal (Just KnightPiece)
            , test "saída" <|
                \_ -> Castle.pieceAt state (at 5 5) |> Expect.equal (Just ExitPiece)
            , test "muralha com direção" <|
                \_ -> Castle.pieceAt state (at 2 2) |> Expect.equal (Just (WallPiece Right))
            , test "arqueiro com direção" <|
                \_ -> Castle.pieceAt state (at 3 4) |> Expect.equal (Just (ArcherPiece Up))
            , test "casa vazia" <|
                \_ -> Castle.pieceAt state (at 4 1) |> Expect.equal Nothing
            , test "cavaleiro prevalece sobre a saída" <|
                \_ ->
                    Castle.pieceAt { state | exit = at 0 0 } (at 0 0)
                        |> Expect.equal (Just KnightPiece)
            ]
        , describe "turnsLeft"
            [ test "limite menos turno" <|
                \_ -> Castle.turnsLeft state |> Expect.equal 7
            , test "nunca negativo" <|
                \_ -> Castle.turnsLeft { state | turn = 12 } |> Expect.equal 0
            ]
        , describe "rótulos"
            [ test "directionLabel" <|
                \_ ->
                    List.map Castle.directionLabel [ Up, Down, Left, Right ]
                        |> Expect.equal [ "Cima", "Baixo", "Esquerda", "Direita" ]
            , test "actionLabel" <|
                \_ ->
                    List.map Castle.actionLabel
                        [ Step Up
                        , Wait
                        , Push Left
                        , Rewrite (WallDecree Reflect)
                        , Rewrite (PushDecree Double)
                        ]
                        |> Expect.equal
                            [ "Andar para cima"
                            , "Esperar"
                            , "Empurrar para a esquerda"
                            , "Decretar: muralhas refletem flechas"
                            , "Decretar: empurrão de 2 casas"
                            ]
            , test "decreesLabel descreve os dois decretos em vigor" <|
                \_ ->
                    [ Castle.decreesLabel { wall = Block, push = Single }
                    , Castle.decreesLabel { wall = Reflect, push = Double }
                    ]
                        |> Expect.equal
                            [ "muralhas bloqueiam flechas; empurrão de 1 casa"
                            , "muralhas refletem flechas; empurrão de 2 casas"
                            ]
            , test "lossReasonLabel" <|
                \_ ->
                    List.map Castle.lossReasonLabel [ Threatened, TurnLimit, Caught ]
                        |> Expect.equal
                            [ "O cavaleiro foi atingido"
                            , "O limite de turnos acabou"
                            , "A sombra alcançou o cavaleiro"
                            ]
            , test "eventLabel nunca é vazio" <|
                \_ ->
                    [ KnightMoved (at 0 0) (at 0 1)
                    , KnightWaited
                    , WallMoved (at 1 1) (at 1 2)
                    , WallBounced (at 1 1) Left
                    , ArrowFired (at 2 2) [ at 2 3 ]
                    , ArcherPushed (at 2 2) (at 2 3)
                    , ArcherRemoved (at 2 2)
                    , ShadowMoved (at 2 2) (at 2 3)
                    , DecreeRewritten (WallDecree Block)
                    , GameWon
                    , GameLost Caught
                    ]
                        |> List.map Castle.eventLabel
                        |> List.filter String.isEmpty
                        |> Expect.equal []
            , test "ArcherRemoved diz que o arqueiro foi eliminado" <|
                \_ ->
                    Castle.eventLabel (ArcherRemoved (at 2 2))
                        |> Expect.equal "O arqueiro em (linha 3, coluna 3) foi eliminado"
            ]
        ]
