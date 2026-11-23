module Keys exposing (Command(..), KeyPress, toCommand)

{-| Atalhos de teclado como função pura.

Este módulo não conhece o `Model` nem o `Msg` do `Main`: recebe a tecla
apertada e os decretos em vigor e devolve um `Command`. Quem decide o que
fazer com ele (e se a ação é legal naquele momento) é o `Main`, que já valida
tudo em `ActionChosen`. Assim os atalhos se testam sem navegador.

Teclas:

  - setas andam; Shift + seta empurra
  - Espaço espera
  - 1 alterna o decreto das muralhas; 2 alterna o alcance do empurrão
  - Z desfaz o último turno; R reinicia; H pede uma dica

Com Ctrl, Cmd ou Alt apertado nenhuma tecla é atalho: essas combinações são
do navegador (Alt + ← volta a página, por exemplo).

O `main.js` impede que setas e Espaço rolem a página e repete, para essas
teclas, os mesmos filtros de `toCommand`: mudando um, mude o outro.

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


{-| O que uma tecla pode pedir ao jogo.
-}
type Command
    = Play Action
    | AskHint
    | UndoTurn
    | RestartGame


{-| A tecla apertada: o nome dela (`event.key`), se Shift estava apertado, se
Ctrl, Cmd ou Alt estava apertado (`modifier`) e a tag do elemento em foco
(`event.target.tagName`), por exemplo `"BODY"`.
-}
type alias KeyPress =
    { key : String
    , shift : Bool
    , modifier : Bool
    , target : String
    }


{-| Traduz a tecla em comando, ou `Nothing` se ela não é um atalho.

Dentro de campos de formulário e com Ctrl, Cmd ou Alt nenhum atalho vale. O
Espaço também não vale com um botão em foco, porque nesse caso ele já
"clica" o botão.

-}
toCommand : Decrees -> KeyPress -> Maybe Command
toCommand decrees press =
    if press.modifier || List.member press.target [ "INPUT", "TEXTAREA", "SELECT" ] then
        Nothing

    else
        case press.key of
            "ArrowUp" ->
                Just (Play (walkOrPush press.shift Up))

            "ArrowDown" ->
                Just (Play (walkOrPush press.shift Down))

            "ArrowLeft" ->
                Just (Play (walkOrPush press.shift Left))

            "ArrowRight" ->
                Just (Play (walkOrPush press.shift Right))

            " " ->
                if press.target == "BUTTON" then
                    Nothing

                else
                    Just (Play Wait)

            "1" ->
                Just (Play (Rewrite (WallDecree (otherEffect decrees.wall))))

            "2" ->
                Just (Play (Rewrite (PushDecree (otherRange decrees.push))))

            "z" ->
                Just UndoTurn

            "Z" ->
                Just UndoTurn

            "r" ->
                Just RestartGame

            "R" ->
                Just RestartGame

            "h" ->
                Just AskHint

            "H" ->
                Just AskHint

            _ ->
                Nothing


walkOrPush : Bool -> Direction -> Action
walkOrPush shift direction =
    if shift then
        Push direction

    else
        Step direction


{-| Reescrever só vale para um decreto diferente do que está em vigor, então
a tecla sempre pede "o outro".
-}
otherEffect : WallEffect -> WallEffect
otherEffect effect =
    case effect of
        Block ->
            Reflect

        Reflect ->
            Block


otherRange : PushRange -> PushRange
otherRange range =
    case range of
        Single ->
            Double

        Double ->
            Single
