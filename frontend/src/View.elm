module View exposing
    ( PadMode(..)
    , board
    , events
    , hint
    , outcome
    , pad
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
        ( Action(..)
        , Decree(..)
        , Direction(..)
        , Event(..)
        , Game
        , LossReason
        , Piece(..)
        , Position
        , PushRange(..)
        , Status(..)
        , WallEffect(..)
        )
import Html exposing (Html, button, div, li, ol, p, span, text, ul)
import Html.Attributes exposing (attribute, class, classList, disabled)
import Html.Events exposing (onClick)
import Html.Keyed as Keyed



-- TABULEIRO


{-| O tabuleiro 6x6 da partida, com a legenda das peças embaixo, ou o convite
para escolher um puzzle quando ainda não há partida.

A tela SEMPRE desenha o estado final do turno (`game`). As peças que se moveram
aparecem, então, já no destino. Para animar sem "pulo", os eventos do turno
chegam em dois grupos:

  - `done` são os eventos já revelados. Cada movimento vira uma marca que o CSS
    anima UMA vez: a peça desliza da casa antiga até a atual.
  - `pending` são os eventos ainda na fila. Enquanto o movimento de uma peça não
    foi revelado, ela é SEGURADA na casa antiga (um `translate` estático, sem
    animação), em vez de ficar parada no destino. Quando o evento é revelado, a
    peça desliza a partir exatamente desse ponto — sem saltar para o destino e
    voltar.

O tabuleiro fica dentro de um `Html.Keyed`, com o número do turno como chave.
Quando o turno muda, a chave muda, e o Elm cria o tabuleiro de novo em vez de
reaproveitar os elementos. Elemento novo começa as animações do zero; sem
isso, uma peça que se move duas vezes seguidas para o mesmo lado animaria só
na primeira.

-}
board : Maybe Game -> List Event -> List Event -> Html msg
board maybeGame done pending =
    case maybeGame of
        Just game ->
            div [ class "board-area" ]
                [ Keyed.node "div"
                    [ class "board-frame" ]
                    [ ( String.fromInt game.state.turn, viewBoard game done pending ) ]
                , legend
                ]

        Nothing ->
            div [ class "board-placeholder" ] [ text "Escolha um puzzle para começar." ]


viewBoard : Game -> List Event -> List Event -> Html msg
viewBoard game done pending =
    div
        [ class "board"
        , classList [ ( "board--reflect", game.state.decrees.wall == Reflect ) ]
        , attribute "role" "group"
        , attribute "aria-label" "Tabuleiro"
        ]
        (List.map (\position -> viewCell game (cellMarks game done pending position) position) Castle.allPositions
            ++ [ viewBanner game.state.status ]
        )


{-| Selo de vitória ou derrota por cima do tabuleiro. O motivo da derrota
continua no painel (`outcome`); aqui é só o aviso visual.
-}
viewBanner : Status -> Html msg
viewBanner gameStatus =
    case gameStatus of
        Playing ->
            text ""

        Won ->
            div [ class "board-banner board-banner--won", attribute "aria-hidden" "true" ] [ text "Vitória!" ]

        Lost ->
            div [ class "board-banner board-banner--lost", attribute "aria-hidden" "true" ] [ text "Derrota" ]


{-| O que uma casa mostra sobre o último turno. Cada evento do Prolog vira
zero ou mais marcas, conforme a casa em que aconteceu.
-}
type Mark
    = Arrived Int Int
    | Holding Int Int
    | Departed
    | ShadowArrived Int Int
    | ShadowHolding Int Int
    | ShadowDeparted
    | Bounced
    | ArrowStep Int
    | Removed
    | Waited


{-| `Arrived dr dc`: uma peça chegou aqui vindo de `dr` linhas e `dc` colunas
de distância. O CSS usa essa diferença para a peça sair da casa antiga e
deslizar até esta.

`Holding dr dc` é o mesmo deslocamento, mas de um movimento AINDA na fila: a
peça fica segura na casa antiga (sem animação) até o evento ser revelado.

-}
cellMarks : Game -> List Event -> List Event -> Position -> List Mark
cellMarks game done pending here =
    List.concatMap (eventMarks game here) done
        ++ List.concatMap (holdingMarks here) pending


eventMarks : Game -> Position -> Event -> List Mark
eventMarks game here event =
    case event of
        KnightMoved from to ->
            movedMarks here from to

        WallMoved from to ->
            movedMarks here from to

        ArcherPushed from to ->
            movedMarks here from to

        WallBounced at _ ->
            when (at == here) Bounced

        ArrowFired _ path ->
            List.indexedMap Tuple.pair path
                |> List.filter (\( _, cell ) -> cell == here)
                |> List.map (\( step, _ ) -> ArrowStep step)

        ArcherRemoved at ->
            when (at == here) Removed

        ShadowMoved from to ->
            shadowMovedMarks here from to

        KnightWaited ->
            when (game.state.knight == here) Waited

        DecreeRewritten _ ->
            []

        GameWon ->
            []

        GameLost _ ->
            []


movedMarks : Position -> Position -> Position -> List Mark
movedMarks here from to =
    if here == to then
        [ Arrived (Castle.row from - Castle.row to) (Castle.col from - Castle.col to) ]

    else if here == from then
        [ Departed ]

    else
        []


{-| Como `movedMarks`, mas para a sombra. A sombra é desenhada por cima da peça
da casa (pode ser o próprio cavaleiro, no turno do contato), então ela tem
marcas PRÓPRIAS: assim o deslizamento dela usa a origem da sombra, e não a do
cavaleiro que terminou na mesma casa.
-}
shadowMovedMarks : Position -> Position -> Position -> List Mark
shadowMovedMarks here from to =
    if here == to then
        [ ShadowArrived (Castle.row from - Castle.row to) (Castle.col from - Castle.col to) ]

    else if here == from then
        [ ShadowDeparted ]

    else
        []


{-| As marcas de um evento AINDA na fila. Só os movimentos importam: a peça já
está desenhada no destino (estado final), e `Holding` a segura na casa de
origem até o evento ser revelado. Os demais eventos (flecha, eliminação...) não
geram marca enquanto pendentes; eles só aparecem quando revelados.
-}
holdingMarks : Position -> Event -> List Mark
holdingMarks here event =
    case event of
        KnightMoved from to ->
            heldAt here from to

        WallMoved from to ->
            heldAt here from to

        ArcherPushed from to ->
            heldAt here from to

        ShadowMoved from to ->
            shadowHeldAt here from to

        _ ->
            []


heldAt : Position -> Position -> Position -> List Mark
heldAt here from to =
    if here == to then
        [ Holding (Castle.row from - Castle.row to) (Castle.col from - Castle.col to) ]

    else
        []


shadowHeldAt : Position -> Position -> Position -> List Mark
shadowHeldAt here from to =
    if here == to then
        [ ShadowHolding (Castle.row from - Castle.row to) (Castle.col from - Castle.col to) ]

    else
        []


when : Bool -> Mark -> List Mark
when condition mark =
    if condition then
        [ mark ]

    else
        []


{-| O que cada desenho do tabuleiro quer dizer. Usa as mesmas peças das
casas, então a legenda muda junto se o visual mudar.
-}
legend : Html msg
legend =
    let
        item extraClass content label =
            li [ class "legend-item" ]
                [ span [ class ("legend-swatch " ++ extraClass) ] content
                , text label
                ]
    in
    ul [ class "legend", attribute "aria-label" "Legenda" ]
        [ item "cell--knight" (viewPiece [] KnightPiece) "Cavaleiro"
        , item "cell--exit" (viewPiece [] ExitPiece) "Saída"
        , item "cell--wall" (viewPiece [] (WallPiece Right)) "Muralha (anda na direção da seta)"
        , item "cell--archer" (viewPiece [] (ArcherPiece Right)) "Arqueiro (atira na direção da seta)"
        , item "cell--shadow" (viewPiece [] ShadowPiece) "Sombra (espelha o passo do cavaleiro)"
        , item "cell--threatened" [] "Casa ameaçada por flecha"
        ]


viewCell : Game -> List Mark -> Position -> Html msg
viewCell game marks position =
    let
        piece =
            Castle.pieceAt game.state position

        threatened =
            Castle.isThreatened game position

        shadowHere =
            game.state.shadow == Just position

        pieceAttributes =
            slideAttributes
                (List.filterMap arrivedFrom marks |> List.head)
                (List.filterMap heldFrom marks |> List.head)

        shadowAttributes =
            slideAttributes
                (List.filterMap shadowArrivedFrom marks |> List.head)
                (List.filterMap shadowHeldFrom marks |> List.head)
    in
    div
        ([ class "cell"
         , class (Maybe.map pieceClass piece |> Maybe.withDefault "")
         , classList
            [ ( "cell--threatened", threatened )
            , ( "cell--shadow", shadowHere )
            , ( "cell--departed", List.member Departed marks || List.member ShadowDeparted marks )
            , ( "cell--bounced", List.member Bounced marks )
            , ( "cell--waited", List.member Waited marks )
            ]
         , attribute "role" "img"
         , attribute "aria-label" (cellLabel position piece threatened shadowHere)
         ]
            ++ arrowAttributes marks
        )
        ((Maybe.map (viewPiece pieceAttributes) piece |> Maybe.withDefault [])
            ++ (if List.member Removed marks then
                    [ viewRemovedArcher ]

                else
                    []
               )
            ++ (if shadowHere then
                    viewPiece shadowAttributes ShadowPiece

                else
                    []
               )
        )


{-| Os atributos que fazem uma peça deslizar da casa antiga até esta: a classe
de chegada (anima) ou de "segurar" (fica parada na origem até o evento ser
revelado), com o deslocamento em variáveis CSS. Cavaleiro e sombra chamam isto
com os SEUS próprios deslocamentos.
-}
slideAttributes : Maybe ( Int, Int ) -> Maybe ( Int, Int ) -> List (Html.Attribute msg)
slideAttributes arrival holding =
    case arrival of
        Just ( dr, dc ) ->
            [ class "piece--arrived"
            , cssVariables [ ( "--dr", dr ), ( "--dc", dc ) ]
            ]

        Nothing ->
            case holding of
                Just ( dr, dc ) ->
                    [ class "piece--holding"
                    , cssVariables [ ( "--dr", dr ), ( "--dc", dc ) ]
                    ]

                Nothing ->
                    []


arrivedFrom : Mark -> Maybe ( Int, Int )
arrivedFrom mark =
    case mark of
        Arrived dr dc ->
            Just ( dr, dc )

        _ ->
            Nothing


heldFrom : Mark -> Maybe ( Int, Int )
heldFrom mark =
    case mark of
        Holding dr dc ->
            Just ( dr, dc )

        _ ->
            Nothing


shadowArrivedFrom : Mark -> Maybe ( Int, Int )
shadowArrivedFrom mark =
    case mark of
        ShadowArrived dr dc ->
            Just ( dr, dc )

        _ ->
            Nothing


shadowHeldFrom : Mark -> Maybe ( Int, Int )
shadowHeldFrom mark =
    case mark of
        ShadowHolding dr dc ->
            Just ( dr, dc )

        _ ->
            Nothing


{-| Casa no caminho da flecha: `--step` é a posição dela no caminho, e o CSS
atrasa o brilho de cada casa conforme esse número, para a flecha "andar".
-}
arrowAttributes : List Mark -> List (Html.Attribute msg)
arrowAttributes marks =
    case List.filterMap arrowStep marks of
        step :: _ ->
            [ class "cell--arrow", cssVariables [ ( "--step", step ) ] ]

        [] ->
            []


{-| Variáveis CSS (`--nome`) no atributo `style`. O `Html.Attributes.style`
do Elm não grava nomes que começam com `--`, então escrevemos o atributo
inteiro como texto: `style="--dr: 1; --dc: 0"`. Só serve para elementos que
não têm outro estilo inline.
-}
cssVariables : List ( String, Int ) -> Html.Attribute msg
cssVariables pairs =
    attribute "style"
        (pairs
            |> List.map (\( name, number ) -> name ++ ": " ++ String.fromInt number)
            |> String.join "; "
        )


arrowStep : Mark -> Maybe Int
arrowStep mark =
    case mark of
        ArrowStep step ->
            Just step

        _ ->
            Nothing


{-| O arqueiro eliminado já não está no estado; desenhamos uma cópia dele
que some, com um X por cima.
-}
viewRemovedArcher : Html msg
viewRemovedArcher =
    span [ class "piece piece--archer piece--removed", attribute "aria-hidden" "true" ] [ text "✕" ]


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

        ShadowPiece ->
            "cell--shadow"


{-| O desenho de cada peça. O cavaleiro é o símbolo ♞; a saída é um portal
desenhado em CSS; a muralha é um bloco de tijolos com um selo que mostra para
onde ela anda; o arqueiro é uma ficha com uma seta grande, que aponta para
onde ele atira. Os desenhos são enfeite (`aria-hidden`): quem usa leitor de
tela ouve o `aria-label` da casa.

`extra` acrescenta atributos à peça; o tabuleiro usa isso para marcar a peça
que acabou de chegar.

-}
viewPiece : List (Html.Attribute msg) -> Piece -> List (Html msg)
viewPiece extra piece =
    let
        pieceSpan modifier content =
            span (class ("piece " ++ modifier) :: attribute "aria-hidden" "true" :: extra) content
    in
    case piece of
        KnightPiece ->
            [ pieceSpan "piece--knight" [ text "♞" ] ]

        ExitPiece ->
            [ pieceSpan "piece--exit" [] ]

        WallPiece direction ->
            [ pieceSpan "piece--wall" [ viewArrow "wall-arrow" direction ] ]

        ArcherPiece direction ->
            [ pieceSpan "piece--archer" [ viewArrow "archer-arrow" direction ] ]

        ShadowPiece ->
            [ pieceSpan "piece--shadow" [ text "♞" ] ]


{-| A seta ➤ aponta para a direita; o CSS gira o símbolo conforme a direção
(`arrow--up`, `arrow--down`...).
-}
viewArrow : String -> Direction -> Html msg
viewArrow extraClass direction =
    span [ class ("arrow " ++ extraClass ++ " " ++ arrowClass direction) ] [ text "➤" ]


arrowClass : Direction -> String
arrowClass direction =
    case direction of
        Up ->
            "arrow--up"

        Down ->
            "arrow--down"

        Left ->
            "arrow--left"

        Right ->
            "arrow--right"


{-| Texto para leitores de tela (acessibilidade). Linhas e colunas contam a
partir de 1, como nas mensagens de `Castle.eventLabel`.
-}
cellLabel : Position -> Maybe Piece -> Bool -> Bool -> String
cellLabel position piece threatened shadowHere =
    "Linha "
        ++ String.fromInt (Castle.row position + 1)
        ++ ", coluna "
        ++ String.fromInt (Castle.col position + 1)
        ++ ": "
        ++ (Maybe.map pieceName piece |> Maybe.withDefault "vazia")
        ++ (if shadowHere then
                ", com a sombra"

            else
                ""
           )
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

        ShadowPiece ->
            "sombra"



-- PAINEL DA PARTIDA


{-| Turno atual, uma barra com os turnos já usados e os decretos em vigor.
O decreto reescrito no último turno pisca uma vez.
-}
status :
    { locked : Bool
    , legal : List Action
    , selected : Maybe Decree
    , hinted : Maybe Action
    , onSelect : Decree -> msg
    , onConfirm : Decree -> msg
    , onCancel : msg
    }
    -> Game
    -> List Event
    -> Html msg
status options game turnEvents =
    let
        rewritten =
            List.filterMap
                (\event ->
                    case event of
                        DecreeRewritten decree ->
                            Just decree

                        _ ->
                            Nothing
                )
                turnEvents

        wallDecree =
            WallDecree game.state.decrees.wall

        pushDecree =
            PushDecree game.state.decrees.push
    in
    div [ class "turn-status" ]
        [ span [ class "turn-status-title" ]
            [ text ("Turno " ++ String.fromInt game.state.turn ++ " de " ++ String.fromInt game.state.limit) ]
        , turnPips game
        , span [] [ text ("Turnos restantes: " ++ String.fromInt (Castle.turnsLeft game.state)) ]
        , span [ class "panel-label" ] [ text "Runas de decreto · trocar custa 1 turno" ]
        , div [ class "decrees" ]
            [ viewDecree options "Muralhas" (List.member wallDecree rewritten) wallDecree
            , viewDecree options "Empurrão" (List.member pushDecree rewritten) pushDecree
            ]
        , case options.selected of
            Just decree ->
                div [ class "decree-confirmation", attribute "role" "group" ]
                    [ span [ class "decree-confirmation-text" ]
                        [ text ("Trocar para “" ++ Castle.decreeLabel decree ++ "”? Isso consome seu turno.") ]
                    , div [ class "decree-confirmation-actions" ]
                        [ button
                            [ class "action-button action-button--confirm"
                            , disabled options.locked
                            , onClick (options.onConfirm decree)
                            ]
                            [ text "Confirmar troca" ]
                        , button
                            [ class "action-button action-button--cancel"
                            , disabled options.locked
                            , onClick options.onCancel
                            ]
                            [ text "Cancelar" ]
                        ]
                    ]

            Nothing ->
                text ""
        ]


turnPips : Game -> Html msg
turnPips game =
    div
        [ class "pips"
        , attribute "role" "list"
        , attribute "aria-label"
            ("Turnos usados: " ++ String.fromInt game.state.turn ++ " de " ++ String.fromInt game.state.limit)
        ]
        (List.map
            (\turn ->
                span
                    [ class "pip"
                    , classList [ ( "pip--on", turn <= game.state.turn ) ]
                    , attribute "role" "listitem"
                    , attribute "aria-label"
                        ("Turno "
                            ++ String.fromInt turn
                            ++ (if turn <= game.state.turn then
                                    ", usado"

                                else
                                    ", disponível"
                               )
                        )
                    ]
                    []
            )
            (List.range 1 game.state.limit)
        )


viewDecree :
    { options
        | locked : Bool
        , legal : List Action
        , selected : Maybe Decree
        , hinted : Maybe Action
        , onSelect : Decree -> msg
    }
    -> String
    -> Bool
    -> Decree
    -> Html msg
viewDecree options title changed decree =
    let
        next =
            Castle.otherDecree decree

        rewrite =
            Rewrite next

        isLegal =
            List.member rewrite options.legal

        chosen =
            options.selected == Just next
    in
    button
        [ class "decree"
        , classList
            [ ( "decree--changed", changed )
            , ( "decree--selected", chosen )
            , ( "decree--hinted", options.hinted == Just rewrite )
            ]
        , disabled (options.locked || not isLegal)
        , onClick (options.onSelect next)
        , attribute "aria-label"
            ("Decreto de "
                ++ title
                ++ ": "
                ++ Castle.decreeLabel decree
                ++ ". "
                ++ (if chosen then
                        "Troca selecionada."

                    else
                        "Ativar "
                            ++ Castle.decreeLabel next
                            ++ "."
                   )
            )
        ]
        [ span [ class "decree-icon", attribute "aria-hidden" "true" ] [ text (decreeIcon decree) ]
        , span [ class "decree-copy" ]
            [ span [ class "decree-title" ] [ text title ]
            , span [ class "decree-value" ] [ text (Castle.decreeLabel decree) ]
            ]
        , span [ class "decree-change", attribute "aria-hidden" "true" ] [ text "↻" ]
        ]


decreeIcon : Decree -> String
decreeIcon decree =
    case decree of
        WallDecree Block ->
            "🧱"

        WallDecree Reflect ->
            "🪞"

        PushDecree Single ->
            "👊"

        PushDecree Double ->
            "👊👊"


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


type PadMode
    = WalkMode
    | PushMode


pad :
    { mode : PadMode
    , locked : Bool
    , legal : List Action
    , hinted : Maybe Action
    , onMode : PadMode -> msg
    , onAction : Action -> msg
    }
    -> Html msg
pad options =
    let
        padAction extraClass action symbol ariaLabel =
            button
                [ class "pad-key"
                , class extraClass
                , classList [ ( "pad-key--hinted", options.hinted == Just action ) ]
                , disabled (options.locked || not (List.member action options.legal))
                , onClick (options.onAction action)
                , attribute "aria-label" ariaLabel
                ]
                [ text symbol ]

        directional direction symbol label =
            padAction ""
                (case options.mode of
                    WalkMode ->
                        Step direction

                    PushMode ->
                        Push direction
                )
                symbol
                (label
                    ++ (case options.mode of
                            WalkMode ->
                                " (andar)"

                            PushMode ->
                                " (empurrar)"
                       )
                )

        pushAvailable =
            List.any isPush options.legal

        nextMode =
            case options.mode of
                WalkMode ->
                    PushMode

                PushMode ->
                    WalkMode

        modeHinted =
            case options.hinted of
                Just (Push _) ->
                    options.mode == WalkMode

                Just (Step _) ->
                    options.mode == PushMode

                _ ->
                    False
    in
    div [ class "pad-area", attribute "aria-label" "Console de comandos" ]
        [ div [ class "pad", attribute "role" "group", attribute "aria-label" "Movimentar o cavaleiro" ]
            [ span [] []
            , directional Up "↑" "Cima"
            , span [] []
            , directional Left "←" "Esquerda"
            , span [ class "pad-center", attribute "aria-hidden" "true" ] [ text "♞" ]
            , directional Right "→" "Direita"
            , span [] []
            , directional Down "↓" "Baixo"
            , span [] []
            ]
        , div [ class "pad-actions" ]
            [ button
                [ class "pad-key pad-key--push"
                , classList
                    [ ( "pad-mode--active", options.mode == PushMode )
                    , ( "pad-key--hinted", modeHinted )
                    ]
                , disabled (options.locked || not pushAvailable)
                , onClick (options.onMode nextMode)
                , attribute "aria-pressed"
                    (if options.mode == PushMode then
                        "true"

                     else
                        "false"
                    )
                ]
                [ text
                    (if options.mode == PushMode then
                        "✊ Empurrar ativo"

                     else
                        "✊ Empurrar"
                    )
                ]
            , padAction "pad-key--wait" Wait "⏳ Esperar" "Esperar um turno"
            ]
        ]


isPush : Action -> Bool
isPush action =
    case action of
        Push _ ->
            True

        _ ->
            False


hint : { locked : Bool, onApply : Action -> msg } -> Api.Hint -> Html msg
hint options given =
    div [ class "note" ]
        [ span [ class "panel-label" ] [ text "💡 Dica" ]
        , p [] [ text (Castle.actionLabel given.action ++ ". " ++ given.reason) ]
        , button
            [ class "action-button action-button--hint"
            , disabled options.locked
            , onClick (options.onApply given.action)
            ]
            [ text "✨ Aplicar dica" ]
        ]


solution : List Action -> Html msg
solution plan =
    div [ class "note" ]
        [ span [ class "panel-label" ]
            [ text ("🧭 Solução · " ++ String.fromInt (List.length plan) ++ " jogadas") ]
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
                [ span [ class "panel-label" ] [ text "📜 Último turno" ]
                , ul [ class "event-log" ]
                    (List.map
                        (\event ->
                            li [ class "event-item" ]
                                [ span [ class "event-icon", attribute "aria-hidden" "true" ] [ text (eventIcon event) ]
                                , span [] [ text (Castle.eventLabel event) ]
                                ]
                        )
                        turnEvents
                    )
                ]
            )


eventIcon : Event -> String
eventIcon event =
    case event of
        KnightMoved _ _ ->
            "♞"

        KnightWaited ->
            "⏳"

        WallMoved _ _ ->
            "🧱"

        WallBounced _ _ ->
            "↩"

        ArcherPushed _ _ ->
            "💥"

        ArrowFired _ _ ->
            "➶"

        ArcherRemoved _ ->
            "🏹"

        ShadowMoved _ _ ->
            "👻"

        DecreeRewritten _ ->
            "📜"

        GameWon ->
            "🏆"

        GameLost _ ->
            "💥"
