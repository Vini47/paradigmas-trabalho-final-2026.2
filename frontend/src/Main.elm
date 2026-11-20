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
import Castle exposing (Action, Event, Game, Status(..))
import Html exposing (Html, aside, button, div, footer, h1, header, input, label, main_, span, text)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, type_, value)
import Html.Events exposing (onCheck, onClick)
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
        , subscriptions = \_ -> Sub.none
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


{-| A partida em andamento. `initial` é a partida como veio da lista de
puzzles (para reiniciar sem pedir nada ao servidor); `game` é a última
partida que o servidor devolveu.
-}
type alias Current =
    { id : Int
    , initial : Game
    , game : Game
    }


type alias Model =
    { puzzles : Remote (List Api.PuzzleEntry)
    , current : Maybe Current
    , pending : Bool
    , hint : Maybe Api.Hint
    , solution : Maybe (List Action)
    , events : List Event
    , error : Maybe Api.Error
    , darkTheme : Bool
    }


{-| Estado inicial. Além do Model, `init` devolve um comando: já começamos
pedindo a lista de puzzles ao backend.
-}
init : Flags -> ( Model, Cmd Msg )
init flags =
    ( { puzzles = Loading
      , current = Nothing
      , pending = False
      , hint = Nothing
      , solution = Nothing
      , events = []
      , error = Nothing
      , darkTheme = flags.darkTheme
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
    | ActionChosen Action
    | GotMove (Result Api.Error Api.MoveResult)
    | HintRequested
    | GotHint (Result Api.Error Api.Hint)
    | SolveRequested
    | GotSolution (Result Api.Error (List Action))
    | Restart
    | ErrorDismissed
    | ThemeToggled Bool


{-| Há no máximo UMA requisição de jogo em voo (`pending`). Enquanto ela não
volta, os pedidos do jogador (jogar, dica, solução, trocar de puzzle,
reiniciar) são IGNORADOS aqui no `update`, e não só desabilitados na `view`:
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
            whenIdle model (choosePuzzle id model)

        ActionChosen action ->
            -- Mesmo que o clique tenha escapado da `view`, só mandamos ao
            -- servidor uma ação que ele próprio listou como legal.
            case model.current of
                Just current ->
                    if Castle.isLegal current.game action then
                        whenIdle model (startRequest model (Api.move current.game.state action GotMove))

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        GotMove result ->
            whenPending model (receiveMove result model)

        HintRequested ->
            case playingGame model of
                Just game ->
                    whenIdle model (startRequest model (Api.hint game.state GotHint))

                Nothing ->
                    ( model, Cmd.none )

        GotHint (Ok hint) ->
            whenPending model ( { model | pending = False, hint = Just hint }, Cmd.none )

        GotHint (Err error) ->
            whenPending model ( failed error model, Cmd.none )

        SolveRequested ->
            case playingGame model of
                Just game ->
                    whenIdle model (startRequest model (Api.solve game.state GotSolution))

                Nothing ->
                    ( model, Cmd.none )

        GotSolution (Ok actions) ->
            whenPending model ( { model | pending = False, solution = Just actions }, Cmd.none )

        GotSolution (Err error) ->
            whenPending model ( failed error model, Cmd.none )

        Restart ->
            whenIdle model (restart model)

        ErrorDismissed ->
            ( { model | error = Nothing }, Cmd.none )

        ThemeToggled dark ->
            -- A troca de cores em si é feita pelo CSS do daisyUI. Aqui só
            -- guardamos o estado do checkbox para a `view` continuar
            -- desenhando-o marcado ou desmarcado corretamente.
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
    { model | pending = False, error = Just error }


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


{-| Escolher um puzzle não chama o servidor: a lista já trouxe a partida
inicial completa (com as ações legais e as casas ameaçadas).
-}
choosePuzzle : Int -> Model -> ( Model, Cmd Msg )
choosePuzzle id model =
    case model.puzzles of
        Loaded entries ->
            case List.filter (\entry -> entry.id == id) entries of
                entry :: _ ->
                    ( clearTurn { model | current = Just { id = id, initial = entry.game, game = entry.game } }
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
            ( clearTurn { model | current = Just { current | game = current.initial } }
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
                | current = Maybe.map (\current -> { current | game = game }) model.current
                , pending = False
                , hint = Nothing
                , solution = Nothing
                , events = events
                , error = Nothing
              }
            , Cmd.none
            )

        Err error ->
            ( failed error model, Cmd.none )


{-| Esquece o que pertencia ao turno anterior: dica, solução, eventos e erro.
-}
clearTurn : Model -> Model
clearTurn model =
    { model | hint = Nothing, solution = Nothing, events = [], error = Nothing }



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
                [ View.board (Maybe.map .game model.current) model.events
                , aside [ class "side-panel" ] (viewPanel model)
                ]
            ]
        , footer [ class "app-footer" ]
            [ text "As regras do jogo são calculadas pelo Prolog, no servidor." ]
        ]


{-| Botão sol/lua para trocar entre os temas claro e escuro.

É o componente `theme-controller` do daisyUI: um checkbox cujo `value` é o
nome do tema. Quando está marcado, o CSS aplica o tema `dark`. O `<label>`
envolve o checkbox, então clicar em qualquer parte dele (no ícone, por
exemplo) marca ou desmarca a caixa.

-}
viewThemeToggle : Model -> Html Msg
viewThemeToggle model =
    label [ class "theme-toggle", attribute "aria-label" "Alternar tema claro/escuro" ]
        [ input
            [ type_ "checkbox"
            , class "theme-controller"
            , value "dark"
            , checked model.darkTheme

            -- `onCheck` entrega o novo estado (True/False) do checkbox.
            , onCheck ThemeToggled
            ]
            []
        , span [ class "swap-off" ] [ text "☀" ]
        , span [ class "swap-on" ] [ text "☾" ]
        ]



-- VIEW: PAINEL LATERAL


viewPanel : Model -> List (Html Msg)
viewPanel model =
    [ span [ class "panel-label" ] [ text "Puzzles" ]
    , viewPuzzles model
    , div [ class "message-area" ] [ viewMessages model ]
    ]
        ++ (case model.current of
                Just current ->
                    viewGamePanel model current

                Nothing ->
                    []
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
            div [ class "puzzle-list" ] (List.map (viewPuzzleOption model) entries)


viewPuzzleOption : Model -> Api.PuzzleEntry -> Html Msg
viewPuzzleOption model entry =
    button
        [ class "puzzle-option"
        , classList [ ( "puzzle-option--active", Maybe.map .id model.current == Just entry.id ) ]
        , disabled model.pending
        , onClick (PuzzleChosen entry.id)
        ]
        [ text ("Puzzle " ++ String.fromInt entry.id) ]


{-| Erro dismissível ou, se não houver, o aviso de que o servidor está
trabalhando. Casamos padrões numa tupla para tratar duas condições de uma vez.
-}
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
            game.state.status == Playing
    in
    [ View.outcome game model.events
    , View.status game model.events
    , span [ class "panel-label" ] [ text "Jogadas" ]
    , View.actions { locked = model.pending || not playing, onAction = ActionChosen } game.actions
    , span [ class "panel-label" ] [ text "Ajuda" ]
    , viewHelp model playing
    ]
        ++ List.filterMap identity
            [ Maybe.map View.hint model.hint
            , Maybe.map View.solution model.solution
            , View.events model.events
            ]


{-| Dica e solução só valem com a partida em andamento. Reiniciar continua
disponível depois do fim da partida, para jogar de novo.
-}
viewHelp : Model -> Bool -> Html Msg
viewHelp model playing =
    div [ class "actions actions--help" ]
        [ button
            [ class "action-button action-button--hint"
            , disabled (model.pending || not playing)
            , onClick HintRequested
            ]
            [ text "Dica" ]
        , button
            [ class "action-button action-button--solve"
            , disabled (model.pending || not playing)
            , onClick SolveRequested
            ]
            [ text "Solução" ]
        , button
            [ class "action-button action-button--reset"
            , disabled model.pending
            , onClick Restart
            ]
            [ text "Reiniciar" ]
        ]
