module Main exposing (main)

{-| Interface mínima do Castelo Inquieto: prova de que Elm, FastAPI e Prolog
conversam. A tela lista os puzzles, mostra o tabuleiro 6x6 e oferece UM botão
para cada ação que o servidor disse ser legal.

Todo programa Elm interativo segue "A Arquitetura Elm" (The Elm Architecture):

  - `Model`: o estado completo da aplicação, num único valor imutável.
  - `Msg`: tudo o que pode acontecer (cliques, respostas HTTP...).
  - `update`: recebe uma `Msg` e o `Model`, devolve o novo `Model` (e os
    efeitos a executar).
  - `view`: recebe o `Model` e devolve o `Html`. A tela é uma função do estado.

O ciclo é sempre o mesmo: a `view` desenha o `Model`; o usuário interage e
gera uma `Msg`; o `update` produz um `Model` novo; a `view` desenha de novo.

REGRA CENTRAL: o Elm não conhece as regras do jogo. Quem decide quais jogadas
são legais, quais casas estão ameaçadas e qual é o próximo estado é o Prolog.
Aqui só desenhamos o que o servidor devolveu (veja `Castle.Game`) e reenviamos
sempre o último estado recebido, porque o servidor não guarda a partida.

-}

import Api
import Browser
import Browser.Events
import Castle
    exposing
        ( Action(..)
        , Decree(..)
        , Event(..)
        , Game
        , PushRange(..)
        , Status(..)
        , WallEffect(..)
        )
import Html exposing (Html, aside, button, div, footer, h1, header, input, label, main_, p, span, text)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, type_, value)
import Html.Events exposing (onCheck, onClick)
import Json.Decode as Decode
import Keys exposing (Command(..))
import Time
import View



-- MAIN


{-| `Browser.element` cria uma aplicação que controla um elemento da página
(veja src/main.js). O tipo `Program Flags Model Msg` diz: recebe dados de
inicialização do tipo `Flags`, o estado é `Model` e as mensagens são `Msg`.
-}
main : Program Flags Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , view = view
        , subscriptions = subscriptions
        }



-- MODEL


{-| FLAGS são dados que o JavaScript entrega ao Elm na inicialização:

    Elm.Main.init({ node: ..., flags: { darkTheme: true } })

O Elm não tem acesso direto a coisas como `localStorage` ou às preferências
do sistema operacional; quem lê isso é o main.js. O runtime do Elm confere
se o objeto JS tem o formato deste record. Se não tiver, a aplicação nem
inicia, e o console mostra o erro.

-}
type alias Flags =
    { darkTheme : Bool
    }


{-| Um dado que vem do servidor está sempre em um de três estados. Um tipo
próprio evita o "booleano de carregando + valor opcional + erro opcional",
que permite combinações sem sentido (carregando E falhou, por exemplo).
-}
type Remote a
    = Loading
    | Loaded a
    | Failed Api.Error


{-| De onde veio a partida: um dos puzzles feitos à mão (pelo número) ou o
gerador do Prolog (pela semente, que repete o mesmo puzzle).
-}
type Origin
    = Manual Int
    | Generated Int


{-| A partida em andamento. `initial` é a partida como veio da lista de
puzzles ou do gerador (para reiniciar sem pedir nada ao servidor); `game` é
a última partida que o servidor devolveu.
-}
type alias Current =
    { origin : Origin
    , initial : Game
    , game : Game
    , history : List Game
    }


type Phase
    = Stopped
    | PlayingPhase
    | ChoosingDecree
    | Animating
    | WonPhase
    | LostPhase


type alias Model =
    { puzzles : Remote (List Api.PuzzleEntry)
    , current : Maybe Current
    , phase : Phase
    , pending : Bool
    , hint : Maybe Api.Hint
    , solution : Maybe (List Action)
    , events : List Event
    , eventQueue : List Event
    , decreeChoice : Maybe Decree
    , error : Maybe Api.Error
    , darkTheme : Bool
    , padMode : View.PadMode
    }


{-| Estado inicial. Além do Model, `init` devolve um comando: já começamos
pedindo a lista de puzzles ao backend.
-}
init : Flags -> ( Model, Cmd Msg )
init flags =
    ( { puzzles = Loading
      , current = Nothing
      , phase = Stopped
      , pending = False
      , hint = Nothing
      , solution = Nothing
      , events = []
      , eventQueue = []
      , decreeChoice = Nothing
      , error = Nothing
      , darkTheme = flags.darkTheme
      , padMode = View.WalkMode
      }
    , Api.puzzles GotPuzzles
    )



-- UPDATE


{-| Tudo o que pode acontecer na aplicação.

Repare nas mensagens `Got...`: elas carregam um `Result`. Quem cria essas
mensagens é o runtime do Elm, quando uma resposta HTTP chega.

-}
type Msg
    = GotPuzzles (Result Api.Error (List Api.PuzzleEntry))
    | PuzzlesRetryRequested
    | PuzzleChosen Int
    | GenerateRequested
    | GotGenerated (Result Api.Error Api.GeneratedPuzzle)
    | ActionChosen Action
    | PadModeChanged View.PadMode
    | DecreeChosen Decree
    | DecreeSelectionRequested Decree
    | DecreeSelectionCancelled
    | AnimationTick Time.Posix
    | GotMove (Result Api.Error Api.MoveResult)
    | HintRequested
    | GotHint (Result Api.Error Api.Hint)
    | ApplyHint Action
    | SolveRequested
    | GotSolution (Result Api.Error (List Action))
    | UndoRequested
    | KeyboardShortcut Keys.KeyPress
    | Restart
    | ErrorDismissed
    | ThemeToggled Bool


{-| Há no máximo UMA requisição de jogo em voo (`pending`). Enquanto ela não
volta, os pedidos do jogador (jogar, dica, solução, trocar de puzzle, gerar
um puzzle, reiniciar) são IGNORADOS aqui no `update`, e não só desabilitados na `view`:
assim uma resposta atrasada nunca sobrescreve uma partida reiniciada ou
trocada, e a dica ou a solução sempre correspondem ao estado em que foram
pedidas. Só `ErrorDismissed` e `ThemeToggled` continuam valendo, e as
respostas (`Got...`) são, claro, tratadas.
-}
update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        GotPuzzles (Ok entries) ->
            ( { model | puzzles = Loaded entries }, Cmd.none )

        GotPuzzles (Err error) ->
            ( { model | puzzles = Failed error }, Cmd.none )

        PuzzlesRetryRequested ->
            case model.puzzles of
                Failed _ ->
                    ( { model | puzzles = Loading }, Api.puzzles GotPuzzles )

                _ ->
                    ( model, Cmd.none )

        PuzzleChosen id ->
            if model.pending || model.phase == Animating then
                ( model, Cmd.none )

            else
                choosePuzzle id model

        GenerateRequested ->
            if model.pending || model.phase == Animating then
                ( model, Cmd.none )

            else
                startRequest model (Api.generate Nothing GotGenerated)

        GotGenerated (Ok generated) ->
            if model.pending then
                ( clearTurn
                    { model
                        | current = Just { origin = Generated generated.seed, initial = generated.game, game = generated.game, history = [] }
                        , phase = phaseForGame generated.game
                        , pending = False
                        , padMode = View.WalkMode
                    }
                , Cmd.none
                )

            else
                ( model, Cmd.none )

        GotGenerated (Err error) ->
            if model.pending then
                ( failed error model, Cmd.none )

            else
                ( model, Cmd.none )

        ActionChosen action ->
            if model.phase /= PlayingPhase || model.pending then
                ( model, Cmd.none )

            else
                case model.current of
                    Just current ->
                        if Castle.isLegal current.game action then
                            startRequest model (Api.move current.game.state action GotMove)

                        else
                            ( model, Cmd.none )

                    Nothing ->
                        ( model, Cmd.none )

        PadModeChanged mode ->
            if
                model.phase
                    == PlayingPhase
                    && not model.pending
                    && (mode == View.WalkMode || hasPushAction model)
            then
                ( { model | padMode = mode }, Cmd.none )

            else
                ( model, Cmd.none )

        DecreeSelectionRequested decree ->
            if
                (model.phase == PlayingPhase || model.phase == ChoosingDecree)
                    && not model.pending
            then
                case model.current of
                    Just current ->
                        if Castle.isLegal current.game (Rewrite decree) then
                            ( { model | phase = ChoosingDecree, decreeChoice = Just decree }, Cmd.none )

                        else
                            ( model, Cmd.none )

                    Nothing ->
                        ( model, Cmd.none )

            else
                ( model, Cmd.none )

        DecreeSelectionCancelled ->
            if model.phase == ChoosingDecree then
                ( { model | phase = PlayingPhase, decreeChoice = Nothing }, Cmd.none )

            else
                ( model, Cmd.none )

        DecreeChosen decree ->
            if
                model.phase
                    /= ChoosingDecree
                    || model.pending
                    || model.decreeChoice
                    /= Just decree
            then
                ( model, Cmd.none )

            else
                case model.current of
                    Just current ->
                        if Castle.isLegal current.game (Rewrite decree) then
                            startRequest { model | phase = PlayingPhase, decreeChoice = Just decree }
                                (Api.move current.game.state (Rewrite decree) GotMove)

                        else
                            ( model, Cmd.none )

                    Nothing ->
                        ( model, Cmd.none )

        AnimationTick _ ->
            advanceEvent model

        GotMove result ->
            if model.pending then
                receiveMove result model

            else
                ( model, Cmd.none )

        HintRequested ->
            if model.phase /= PlayingPhase || model.pending then
                ( model, Cmd.none )

            else
                case playingGame model of
                    Just game ->
                        startRequest model (Api.hint game.state GotHint)

                    Nothing ->
                        ( model, Cmd.none )

        GotHint (Ok hint) ->
            if model.pending then
                ( { model | pending = False, hint = Just hint }, Cmd.none )

            else
                ( model, Cmd.none )

        GotHint (Err error) ->
            if model.pending then
                ( failed error model, Cmd.none )

            else
                ( model, Cmd.none )

        ApplyHint action ->
            update (ActionChosen action) model

        SolveRequested ->
            if model.phase /= PlayingPhase || model.pending then
                ( model, Cmd.none )

            else
                case playingGame model of
                    Just game ->
                        startRequest model (Api.solve game.state GotSolution)

                    Nothing ->
                        ( model, Cmd.none )

        GotSolution (Ok actions) ->
            if model.pending then
                ( { model | pending = False, solution = Just actions }, Cmd.none )

            else
                ( model, Cmd.none )

        GotSolution (Err error) ->
            if model.pending then
                ( failed error model, Cmd.none )

            else
                ( model, Cmd.none )

        UndoRequested ->
            if model.pending || model.phase == Animating then
                ( model, Cmd.none )

            else
                undo model

        KeyboardShortcut press ->
            runKeyboardShortcut press model

        Restart ->
            if model.pending || model.phase == Animating then
                ( model, Cmd.none )

            else
                restart model

        ErrorDismissed ->
            ( { model | error = Nothing }, Cmd.none )

        ThemeToggled dark ->
            ( { model | darkTheme = dark }, Cmd.none )


{-| Deixa passar o resultado de um pedido do jogador só se nenhuma requisição
estiver em voo. Como o Elm é puro, calcular o resultado e depois descartá-lo
não tem efeito colateral: o `Cmd` só roda se for devolvido pelo `update`.
-}
whenIdle : Model -> ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
whenIdle model result =
    if model.pending then
        ( model, Cmd.none )

    else
        result


{-| O inverso: uma resposta só é aceita se existe uma requisição em voo.
-}
whenPending : Model -> ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
whenPending model result =
    if model.pending then
        result

    else
        ( model, Cmd.none )


startRequest : Model -> Cmd Msg -> ( Model, Cmd Msg )
startRequest model cmd =
    ( { model | pending = True, error = Nothing }, cmd )


failed : Api.Error -> Model -> Model
failed error model =
    { model
        | pending = False
        , phase =
            case model.phase of
                Stopped ->
                    Stopped

                ChoosingDecree ->
                    PlayingPhase

                _ ->
                    model.phase
        , error = Just error
        , decreeChoice = Nothing
    }


{-| A partida atual, se ela ainda está em andamento (dica e solução só fazem
sentido nesse caso).
-}
playingGame : Model -> Maybe Game
playingGame model =
    case model.current of
        Just { game } ->
            if game.state.status == Playing then
                Just game

            else
                Nothing

        Nothing ->
            Nothing


hasPushAction : Model -> Bool
hasPushAction model =
    model.current
        |> Maybe.map (.game >> .actions >> List.any isPushAction)
        |> Maybe.withDefault False


isPushAction : Action -> Bool
isPushAction action =
    case action of
        Push _ ->
            True

        _ ->
            False


{-| Escolher um puzzle não chama o servidor: a lista já trouxe a partida
inicial completa (com as ações legais e as casas ameaçadas).
-}
choosePuzzle : Int -> Model -> ( Model, Cmd Msg )
choosePuzzle id model =
    case model.puzzles of
        Loaded entries ->
            case List.filter (\entry -> entry.id == id) entries of
                entry :: _ ->
                    ( clearTurn
                        { model
                            | current = Just { origin = Manual id, initial = entry.game, game = entry.game, history = [] }
                            , phase = phaseForGame entry.game
                            , padMode = View.WalkMode
                        }
                    , Cmd.none
                    )

                [] ->
                    ( model, Cmd.none )

        _ ->
            ( model, Cmd.none )


{-| Volta à partida inicial, também sem chamar o servidor.
-}
restart : Model -> ( Model, Cmd Msg )
restart model =
    case model.current of
        Just current ->
            ( clearTurn
                { model
                    | current = Just { current | game = current.initial, history = [] }
                    , phase = phaseForGame current.initial
                    , padMode = View.WalkMode
                }
            , Cmd.none
            )

        Nothing ->
            ( model, Cmd.none )


{-| Resposta de uma jogada. Em caso de sucesso, mostramos EXATAMENTE a partida
que o servidor devolveu e trocamos os eventos pelos do novo turno; a dica e a
solução antigas valiam para o estado anterior, então saem.
-}
receiveMove : Result Api.Error Api.MoveResult -> Model -> ( Model, Cmd Msg )
receiveMove result model =
    case result of
        Ok { game, events } ->
            ( { model
                | current =
                    Maybe.map
                        (\current -> { current | game = game, history = current.game :: current.history })
                        model.current
                , pending = False
                , hint = Nothing
                , solution = Nothing
                , events = []
                , eventQueue = events
                , decreeChoice = Nothing
                , phase =
                    if List.isEmpty events then
                        phaseForGame game

                    else
                        Animating
                , padMode =
                    if List.any isPushAction game.actions then
                        model.padMode

                    else
                        View.WalkMode
                , error = Nothing
              }
            , Cmd.none
            )

        Err error ->
            ( failed error model, Cmd.none )


undo : Model -> ( Model, Cmd Msg )
undo model =
    case model.current of
        Just current ->
            case current.history of
                previous :: history ->
                    ( clearTurn
                        { model
                            | current = Just { current | game = previous, history = history }
                            , phase = phaseForGame previous
                            , padMode =
                                if List.any isPushAction previous.actions then
                                    model.padMode

                                else
                                    View.WalkMode
                        }
                    , Cmd.none
                    )

                [] ->
                    ( model, Cmd.none )

        Nothing ->
            ( model, Cmd.none )


runKeyboardShortcut : Keys.KeyPress -> Model -> ( Model, Cmd Msg )
runKeyboardShortcut press model =
    case model.current of
        Just current ->
            case Keys.toCommand current.game.state.decrees press of
                Just (Play action) ->
                    case action of
                        Rewrite decree ->
                            update (DecreeSelectionRequested decree) model

                        _ ->
                            update (ActionChosen action) model

                Just AskHint ->
                    update HintRequested model

                Just UndoTurn ->
                    update UndoRequested model

                Just RestartGame ->
                    update Restart model

                Nothing ->
                    ( model, Cmd.none )

        Nothing ->
            ( model, Cmd.none )


phaseForGame : Game -> Phase
phaseForGame game =
    case game.state.status of
        Playing ->
            PlayingPhase

        Won ->
            WonPhase

        Lost ->
            LostPhase


advanceEvent : Model -> ( Model, Cmd Msg )
advanceEvent model =
    case model.eventQueue of
        event :: remaining ->
            let
                events =
                    model.events ++ [ event ]

                phase =
                    if List.isEmpty remaining then
                        case model.current of
                            Just current ->
                                phaseForGame current.game

                            Nothing ->
                                Stopped

                    else
                        Animating
            in
            ( { model | events = events, eventQueue = remaining, phase = phase }, Cmd.none )

        [] ->
            ( { model | phase = Maybe.map (.game >> phaseForGame) model.current |> Maybe.withDefault Stopped }, Cmd.none )


clearTurn : Model -> Model
clearTurn model =
    { model
        | hint = Nothing
        , solution = Nothing
        , events = []
        , eventQueue = []
        , decreeChoice = Nothing
        , error = Nothing
    }



-- VIEW
--
-- O tabuleiro e as partes do painel que só dependem do jogo ficam em
-- View.elm. Aqui fica o que depende do Model: a lista de puzzles, os
-- avisos, os botões de ajuda e a montagem da página.


view : Model -> Html Msg
view model =
    div [ class "app" ]
        [ header [ class "app-header" ]
            [ div [ class "app-container app-header-content" ]
                [ h1 [ class "app-title" ] [ text "Castelo Inquieto" ]
                , span [ class "app-subtitle" ] [ text "Prolog + Elm" ]
                , viewThemeToggle model
                ]
            ]
        , main_ [ class "app-main" ]
            [ div [ class "app-container game" ]
                [ aside
                    [ class "side-panel puzzle-panel", attribute "aria-label" "Escolha de puzzle" ]
                    (viewPuzzlePanel model)
                , viewBoardArea model
                , aside
                    [ class "side-panel control-panel", attribute "aria-label" "Comandos" ]
                    (viewControlPanel model)
                ]
            ]
        , footer [ class "app-footer" ]
            [ text "As regras do jogo são calculadas pelo Prolog, no servidor." ]
        ]


viewThemeToggle : Model -> Html Msg
viewThemeToggle model =
    label [ class "theme-toggle", attribute "aria-label" "Alternar tema claro/escuro" ]
        [ input
            [ type_ "checkbox"
            , class "theme-controller"
            , value "dark"
            , checked model.darkTheme
            , onCheck ThemeToggled
            ]
            []
        , span [ class "swap-off" ] [ text "☀" ]
        , span [ class "swap-on" ] [ text "☾" ]
        ]


viewBoardArea : Model -> Html Msg
viewBoardArea model =
    View.board (Maybe.map .game model.current) model.events model.eventQueue



-- VIEW: PAINÉIS LATERAIS


{-| Painel da ESQUERDA: a escolha do puzzle e as ações de suporte (dica,
solução, desfazer, reiniciar).
-}
viewPuzzlePanel : Model -> List (Html Msg)
viewPuzzlePanel model =
    [ span [ class "panel-label" ] [ text "Puzzles" ]
    , viewPuzzles model
    , viewGeneratedSeed model
    ]
        ++ (case model.current of
                Just _ ->
                    [ controlGroup "Ações de suporte"
                        [ viewHelp model (model.phase == PlayingPhase && not model.pending) ]
                    ]

                Nothing ->
                    []
           )


{-| Painel da DIREITA: avisos, estado do turno e todos os comandos.
-}
viewControlPanel : Model -> List (Html Msg)
viewControlPanel model =
    viewMessageArea model
        ++ (case model.current of
                Just current ->
                    viewGamePanel model current

                Nothing ->
                    [ span [ class "panel-label" ] [ text "Comandos" ]
                    , p [] [ text "Escolha um puzzle para liberar os comandos." ]
                    ]
           )


viewPuzzles : Model -> Html Msg
viewPuzzles model =
    case model.puzzles of
        Loading ->
            div [ class "message message--loading" ]
                [ span [ class "spinner" ] []
                , span [] [ text "Carregando os puzzles..." ]
                ]

        Failed error ->
            div [ class "message message--error" ]
                [ span [] [ text (Api.errorToString error) ]
                , button [ class "action-button", onClick PuzzlesRetryRequested ] [ text "Tentar de novo" ]
                ]

        Loaded [] ->
            div [ class "message" ] [ text "O servidor não tem nenhum puzzle." ]

        Loaded entries ->
            div [ class "puzzle-list" ]
                (List.map (viewPuzzleOption model) entries ++ [ viewGenerateOption model ])


viewPuzzleOption : Model -> Api.PuzzleEntry -> Html Msg
viewPuzzleOption model entry =
    button
        [ class "puzzle-option"
        , classList [ ( "puzzle-option--active", Maybe.map .origin model.current == Just (Manual entry.id) ) ]
        , disabled (model.pending || model.phase == Animating)
        , onClick (PuzzleChosen entry.id)
        ]
        [ text entry.name ]


{-| Pede um puzzle novo ao gerador do Prolog. Fica ativo enquanto a partida
for de um puzzle gerado; clicar de novo sorteia outro.
-}
viewGenerateOption : Model -> Html Msg
viewGenerateOption model =
    button
        [ class "puzzle-option"
        , classList [ ( "puzzle-option--active", generatedSeed model /= Nothing ) ]
        , disabled (model.pending || model.phase == Animating)
        , onClick GenerateRequested
        ]
        [ text "Puzzle aleatório" ]


generatedSeed : Model -> Maybe Int
generatedSeed model =
    case Maybe.map .origin model.current of
        Just (Generated seed) ->
            Just seed

        _ ->
            Nothing


viewGeneratedSeed : Model -> Html Msg
viewGeneratedSeed model =
    case generatedSeed model of
        Just seed ->
            p [] [ text ("Puzzle gerado pelo Prolog com a semente " ++ String.fromInt seed ++ ".") ]

        Nothing ->
            text ""


{-| A área de avisos só existe enquanto há um aviso; vazia, não ocupa espaço
e o painel começa logo no topo.
-}
viewMessageArea : Model -> List (Html Msg)
viewMessageArea model =
    case ( model.error, model.pending ) of
        ( Nothing, False ) ->
            []

        _ ->
            [ div [ class "message-area" ] [ viewMessages model ] ]


viewMessages : Model -> Html Msg
viewMessages model =
    case ( model.error, model.pending ) of
        ( Just error, _ ) ->
            div [ class "message message--error" ]
                [ span [] [ text (Api.errorToString error) ]
                , button [ class "message-close", attribute "aria-label" "Fechar o aviso", onClick ErrorDismissed ] [ text "✕" ]
                ]

        ( Nothing, True ) ->
            div [ class "message message--loading" ]
                [ span [ class "spinner" ] []
                , span [] [ text "O Prolog está pensando..." ]
                ]

        ( Nothing, False ) ->
            text ""


viewGamePanel : Model -> Current -> List (Html Msg)
viewGamePanel model { game } =
    let
        playing =
            model.phase == PlayingPhase && not model.pending
    in
    [ View.outcome game model.events
    , viewEndButtons model
    , viewStatus model game
    , viewControls model game playing
    ]
        ++ List.filterMap identity
            [ Maybe.map (View.hint { locked = not playing, onApply = ApplyHint }) model.hint
            , Maybe.map View.solution model.solution
            , View.events model.events
            ]


{-| Turno atual e decretos em vigor (e a confirmação da troca de decreto).
-}
viewStatus : Model -> Game -> Html Msg
viewStatus model game =
    let
        decreeLocked =
            model.pending
                || (model.phase /= PlayingPhase && model.phase /= ChoosingDecree)
    in
    View.status
        { locked = decreeLocked
        , legal = game.actions
        , selected = model.decreeChoice
        , hinted = Maybe.map .action model.hint
        , onSelect = DecreeSelectionRequested
        , onConfirm = DecreeChosen
        , onCancel = DecreeSelectionCancelled
        }
        game
        model.events


{-| A cruz direcional é o comando principal. O empurrão é um modo contextual,
e a espera é uma ação própria ao lado do controle.
-}
viewControls : Model -> Game -> Bool -> Html Msg
viewControls model game playing =
    div [ class "controls" ]
        [ controlGroup "Console"
            [ View.pad
                { mode = model.padMode
                , locked = not playing
                , legal = game.actions
                , hinted = Maybe.map .action model.hint
                , onMode = PadModeChanged
                , onAction = ActionChosen
                }
            ]
        ]


{-| Um bloco de controles: um rótulo em cima e os botões embaixo.
-}
controlGroup : String -> List (Html Msg) -> Html Msg
controlGroup title children =
    div [ class "control-group" ]
        (span [ class "panel-label" ] [ text title ] :: children)


{-| Dica e solução só valem com a partida em andamento. Reiniciar continua
disponível depois do fim da partida, para jogar de novo.
-}
viewHelp : Model -> Bool -> Html Msg
viewHelp model playing =
    let
        hasHistory =
            model.current
                |> Maybe.map (.history >> List.isEmpty >> not)
                |> Maybe.withDefault False
    in
    div [ class "actions actions--help" ]
        [ button
            [ class "action-button action-button--hint"
            , disabled (model.pending || not playing)
            , onClick HintRequested
            ]
            [ text "💡 Dica (H)" ]
        , button
            [ class "action-button action-button--solve"
            , disabled (model.pending || not playing)
            , onClick SolveRequested
            ]
            [ text "🧭 Solução" ]
        , button
            [ class "action-button"
            , disabled (model.pending || model.phase == Animating || not hasHistory)
            , onClick UndoRequested
            ]
            [ text "↶ Desfazer (Z)" ]
        , button
            [ class "action-button action-button--reset"
            , disabled (model.pending || model.phase == Animating)
            , onClick Restart
            ]
            [ text "↻ Reiniciar (R)" ]
        ]


viewEndButtons : Model -> Html Msg
viewEndButtons model =
    case model.current of
        Just current ->
            case current.game.state.status of
                Won ->
                    button
                        [ class "action-button action-button--next"
                        , disabled (model.pending || model.phase == Animating)
                        , onClick (nextPuzzleAction model current)
                        ]
                        [ text "▶ Próximo puzzle" ]

                Lost ->
                    if List.isEmpty current.history then
                        text ""

                    else
                        button
                            [ class "action-button action-button--undo"
                            , disabled (model.pending || model.phase == Animating)
                            , onClick UndoRequested
                            ]
                            [ text "↶ Desfazer último turno" ]

                Playing ->
                    text ""

        Nothing ->
            text ""


nextPuzzleAction : Model -> Current -> Msg
nextPuzzleAction model current =
    case current.origin of
        Generated _ ->
            GenerateRequested

        Manual id ->
            case model.puzzles of
                Loaded entries ->
                    let
                        next =
                            entries
                                |> List.filter (\entry -> entry.id > id)
                                |> List.head
                                |> Maybe.map .id
                                |> Maybe.withDefault
                                    (entries |> List.head |> Maybe.map .id |> Maybe.withDefault id)
                    in
                    PuzzleChosen next

                _ ->
                    Restart


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ if model.phase == Animating then
            Time.every 350 AnimationTick

          else
            Sub.none
        , Browser.Events.onKeyDown keyDecoder
        ]


keyDecoder : Decode.Decoder Msg
keyDecoder =
    Decode.map4
        (\key shift modifier target ->
            KeyboardShortcut { key = key, shift = shift, modifier = modifier, target = target }
        )
        (Decode.field "key" Decode.string)
        (Decode.field "shiftKey" Decode.bool)
        modifierDecoder
        (Decode.at [ "target", "tagName" ] Decode.string)


{-| Ctrl, Cmd (`metaKey`) ou Alt apertado.
-}
modifierDecoder : Decode.Decoder Bool
modifierDecoder =
    Decode.map3 (\ctrl meta alt -> ctrl || meta || alt)
        (Decode.field "ctrlKey" Decode.bool)
        (Decode.field "metaKey" Decode.bool)
        (Decode.field "altKey" Decode.bool)
