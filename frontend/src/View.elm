module View exposing
    ( actions
    , board
    , events
    , hint
    , outcome
    , solution
    , status
    )

{-| Apresentação da partida: o tabuleiro e as partes do painel que só
dependem do jogo.

Nenhuma função daqui conhece o `Model` nem o `Msg` do `Main`. Cada uma recebe
o que vai desenhar (o `Game`, a lista de eventos, a dica...) e, quando a peça
tem um botão, a função que transforma o clique em mensagem. Por isso o tipo
de retorno é `Html msg`, com `msg` minúsculo: quem chama decide qual é a
mensagem. Assim a tela muda sem mexer no controle da partida, e o controle
muda sem mexer na tela.

As classes são semânticas: dizem o que o elemento é ("board", "cell",
"action-button"), e não como ele aparece. A aparência fica em src/style.css.
Os modificadores (classes com `--`, como "cell--threatened") são ligados e
desligados com `classList`, que recebe pares (classe, condição).

-}

import Api
import Castle
    exposing
        ( Action
        , Direction(..)
        , Event(..)
        , Game
        , LossReason
        , Piece(..)
        , Position
        , Status(..)
        )
import Html exposing (Html, button, div, li, ol, p, span, text, ul)
import Html.Attributes exposing (attribute, class, classList, disabled)
import Html.Events exposing (onClick)



-- TABULEIRO


{-| O tabuleiro 6x6 da partida, ou o convite para escolher um puzzle quando
ainda não há partida.
-}
board : Maybe Game -> Html msg
board maybeGame =
    case maybeGame of
        Just game ->
            div [ class "board", attribute "role" "group", attribute "aria-label" "Tabuleiro" ]
                (List.map (viewCell game) Castle.allPositions)

        Nothing ->
            div [ class "board-placeholder" ] [ text "Escolha um puzzle para começar." ]


viewCell : Game -> Position -> Html msg
viewCell game position =
    let
        piece =
            Castle.pieceAt game.state position

        threatened =
            Castle.isThreatened game position
    in
    div
        [ class "cell"
        , class (Maybe.map pieceClass piece |> Maybe.withDefault "")
        , classList [ ( "cell--threatened", threatened ) ]
        , attribute "role" "img"
        , attribute "aria-label" (cellLabel position piece threatened)
        ]
        (Maybe.map viewPiece piece |> Maybe.withDefault [])


pieceClass : Piece -> String
pieceClass piece =
    case piece of
        KnightPiece ->
            "cell--knight"

        ExitPiece ->
            "cell--exit"

        WallPiece _ ->
            "cell--wall"

        ArcherPiece _ ->
            "cell--archer"


{-| Uma letra por peça (C, S, M, A); muralhas e arqueiros ganham uma seta
com a direção.
-}
viewPiece : Piece -> List (Html msg)
viewPiece piece =
    case piece of
        KnightPiece ->
            [ text "C" ]

        ExitPiece ->
            [ text "S" ]

        WallPiece direction ->
            [ text "M", viewDirection direction ]

        ArcherPiece direction ->
            [ text "A", viewDirection direction ]


viewDirection : Direction -> Html msg
viewDirection direction =
    span [ class "cell-direction" ] [ text (directionArrow direction) ]


directionArrow : Direction -> String
directionArrow direction =
    case direction of
        Up ->
            "↑"

        Down ->
            "↓"

        Left ->
            "←"

        Right ->
            "→"


{-| Texto para leitores de tela (acessibilidade). Linhas e colunas contam a
partir de 1, como nas mensagens de `Castle.eventLabel`.
-}
cellLabel : Position -> Maybe Piece -> Bool -> String
cellLabel position piece threatened =
    "Linha "
        ++ String.fromInt (Castle.row position + 1)
        ++ ", coluna "
        ++ String.fromInt (Castle.col position + 1)
        ++ ": "
        ++ (Maybe.map pieceName piece |> Maybe.withDefault "vazia")
        ++ (if threatened then
                ", ameaçada"

            else
                ""
           )


pieceName : Piece -> String
pieceName piece =
    case piece of
        KnightPiece ->
            "cavaleiro"

        ExitPiece ->
            "saída"

        WallPiece direction ->
            "muralha, direção " ++ String.toLower (Castle.directionLabel direction)

        ArcherPiece direction ->
            "arqueiro, direção " ++ String.toLower (Castle.directionLabel direction)



-- PAINEL DA PARTIDA


{-| Turno atual, turnos restantes e decretos em vigor.
-}
status : Game -> Html msg
status game =
    div [ class "status" ]
        [ span [ class "status-turn" ]
            [ text ("Turno " ++ String.fromInt game.state.turn ++ " de " ++ String.fromInt game.state.limit) ]
        , span [] [ text ("Turnos restantes: " ++ String.fromInt (Castle.turnsLeft game.state)) ]
        , span [] [ text ("Decretos em vigor: " ++ Castle.decreesLabel game.state.decrees ++ ".") ]
        ]


{-| Banner de vitória ou derrota. O estado só diz `Lost`; o motivo vem do
evento `GameLost` do último turno.
-}
outcome : Game -> List Event -> Html msg
outcome game turnEvents =
    case game.state.status of
        Playing ->
            text ""

        Won ->
            div [ class "message message--success" ] [ text "Vitória! O cavaleiro chegou à saída." ]

        Lost ->
            div [ class "message message--error" ]
                [ text
                    (case lossReason turnEvents of
                        Just reason ->
                            "Derrota. " ++ Castle.lossReasonLabel reason ++ "."

                        Nothing ->
                            "Derrota."
                    )
                ]


lossReason : List Event -> Maybe LossReason
lossReason turnEvents =
    turnEvents
        |> List.filterMap
            (\event ->
                case event of
                    GameLost reason ->
                        Just reason

                    _ ->
                        Nothing
            )
        |> List.head


{-| Um botão por ação que o servidor listou, na ordem em que chegaram.
`locked` desabilita todos de uma vez (requisição em voo ou partida encerrada);
`onAction` diz qual mensagem o clique gera.
-}
actions : { locked : Bool, onAction : Action -> msg } -> List Action -> Html msg
actions { locked, onAction } legal =
    div [ class "actions" ] (List.map (viewAction locked onAction) legal)


viewAction : Bool -> (Action -> msg) -> Action -> Html msg
viewAction locked onAction action =
    button
        [ class "action-button"
        , disabled locked
        , onClick (onAction action)
        ]
        [ text (Castle.actionLabel action) ]


hint : Api.Hint -> Html msg
hint given =
    div [ class "note" ]
        [ span [ class "panel-label" ] [ text "Dica" ]
        , p [] [ text (Castle.actionLabel given.action ++ ". " ++ given.reason) ]
        ]


solution : List Action -> Html msg
solution plan =
    div [ class "note" ]
        [ span [ class "panel-label" ]
            [ text ("Solução (" ++ String.fromInt (List.length plan) ++ " jogadas)") ]
        , ol [ class "solution-list" ]
            (List.map (\action -> li [] [ text (Castle.actionLabel action) ]) plan)
        ]


{-| O que aconteceu no último turno, na ordem em que aconteceu. Sem eventos
(partida recém-escolhida ou reiniciada), não há o que mostrar.
-}
events : List Event -> Maybe (Html msg)
events turnEvents =
    if List.isEmpty turnEvents then
        Nothing

    else
        Just
            (div [ class "note" ]
                [ span [ class "panel-label" ] [ text "Último turno" ]
                , ul [ class "event-log" ]
                    (List.map (\event -> li [] [ text (Castle.eventLabel event) ]) turnEvents)
                ]
            )
