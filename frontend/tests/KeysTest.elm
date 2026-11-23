module KeysTest exposing (suite)

{-| Testes dos atalhos de teclado (módulo puro `Keys`).
-}

import Castle
    exposing
        ( Action(..)
        , Decree(..)
        , Decrees
        , Direction(..)
        , PushRange(..)
        , WallEffect(..)
        )
import Expect
import Keys exposing (Command(..))
import Test exposing (Test, describe, test)


decrees : Decrees
decrees =
    { wall = Block, push = Single }


press : String -> Bool -> String -> Keys.KeyPress
press key shift target =
    { key = key, shift = shift, modifier = False, target = target }


withModifier : String -> Keys.KeyPress
withModifier key =
    { key = key, shift = False, modifier = True, target = "BODY" }


suite : Test
suite =
    describe "Keys"
        [ describe "setas"
            [ test "andam" <|
                \_ ->
                    [ "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight" ]
                        |> List.map (\key -> Keys.toCommand decrees (press key False "BODY"))
                        |> Expect.equal
                            [ Just (Play (Step Up))
                            , Just (Play (Step Down))
                            , Just (Play (Step Left))
                            , Just (Play (Step Right))
                            ]
            , test "com Shift empurram" <|
                \_ ->
                    [ "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight" ]
                        |> List.map (\key -> Keys.toCommand decrees (press key True "BODY"))
                        |> Expect.equal
                            [ Just (Play (Push Up))
                            , Just (Play (Push Down))
                            , Just (Play (Push Left))
                            , Just (Play (Push Right))
                            ]
            ]
        , describe "espaço"
            [ test "espera" <|
                \_ ->
                    Keys.toCommand decrees (press " " False "BODY")
                        |> Expect.equal (Just (Play Wait))
            , test "é ignorado com um botão em foco (o botão já é clicado)" <|
                \_ ->
                    Keys.toCommand decrees (press " " False "BUTTON")
                        |> Expect.equal Nothing
            ]
        , describe "decretos"
            [ test "1 pede o outro efeito da muralha" <|
                \_ ->
                    [ Keys.toCommand { wall = Block, push = Single } (press "1" False "BODY")
                    , Keys.toCommand { wall = Reflect, push = Single } (press "1" False "BODY")
                    ]
                        |> Expect.equal
                            [ Just (Play (Rewrite (WallDecree Reflect)))
                            , Just (Play (Rewrite (WallDecree Block)))
                            ]
            , test "2 pede o outro alcance do empurrão" <|
                \_ ->
                    [ Keys.toCommand { wall = Block, push = Single } (press "2" False "BODY")
                    , Keys.toCommand { wall = Block, push = Double } (press "2" False "BODY")
                    ]
                        |> Expect.equal
                            [ Just (Play (Rewrite (PushDecree Double)))
                            , Just (Play (Rewrite (PushDecree Single)))
                            ]
            ]
        , describe "comandos"
            [ test "z, r e h, em minúscula e maiúscula" <|
                \_ ->
                    [ "z", "Z", "r", "R", "h", "H" ]
                        |> List.map (\key -> Keys.toCommand decrees (press key False "BODY"))
                        |> Expect.equal
                            [ Just UndoTurn
                            , Just UndoTurn
                            , Just RestartGame
                            , Just RestartGame
                            , Just AskHint
                            , Just AskHint
                            ]
            , test "outras teclas não são atalhos" <|
                \_ ->
                    [ "a", "Enter", "Tab", "Escape" ]
                        |> List.map (\key -> Keys.toCommand decrees (press key False "BODY"))
                        |> Expect.equal [ Nothing, Nothing, Nothing, Nothing ]
            ]
        , describe "campos de formulário"
            [ test "nenhum atalho vale dentro de INPUT, TEXTAREA ou SELECT" <|
                \_ ->
                    [ "INPUT", "TEXTAREA", "SELECT" ]
                        |> List.map (\tag -> Keys.toCommand decrees (press "ArrowUp" False tag))
                        |> Expect.equal [ Nothing, Nothing, Nothing ]
            ]
        , describe "Ctrl, Cmd e Alt"
            [ test "nenhum atalho vale com uma tecla modificadora (são do navegador)" <|
                \_ ->
                    [ "ArrowLeft", " ", "1", "z", "r", "h" ]
                        |> List.map (\key -> Keys.toCommand decrees (withModifier key))
                        |> Expect.equal [ Nothing, Nothing, Nothing, Nothing, Nothing, Nothing ]
            ]
        ]
