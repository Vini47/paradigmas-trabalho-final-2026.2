module Castle exposing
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
    , actionLabel
    , allPositions
    , col
    , decreeLabel
    , decreesLabel
    , directionLabel
    , eventLabel
    , isLegal
    , isThreatened
    , lossReasonLabel
    , otherDecree
    , pieceAt
    , position
    , row
    , turnsLeft
    )

{-| Domínio puro do Castelo Inquieto: tipos e consultas, sem HTTP nem JSON.

Este módulo NÃO conhece as regras do jogo. Quem decide quais casas são
ameaçadas e quais jogadas são legais é o Prolog; o servidor devolve essas
respostas dentro de cada `Game` (campos `threats` e `actions`) e aqui só
fazemos perguntas de pertinência sobre essas listas. Assim o Elm nunca
diverge do Prolog.

A ideia central é tornar estados inválidos impossíveis de representar:

  - `Position` é um tipo opaco. A única forma de criar uma é `position`, que
    recusa casas fora do tabuleiro 6x6. Um decoder que usa `position` não
    consegue deixar passar a linha 6 ou a coluna -1.
  - Ações, decretos, status e eventos são tipos customizados, não strings.
    O compilador avisa se esquecermos de tratar um caso.

Direções e linhas seguem a convenção do Prolog: linha 0 no topo, coluna 0 à
esquerda.

-}


{-| Casa do tabuleiro (linha e coluna, de 0 a 5). O construtor não é
exportado: use `position`.
-}
type Position
    = Position Int Int


{-| Tamanho do lado do tabuleiro.
-}
boardSize : Int
boardSize =
    6


{-| Cria uma posição, ou `Nothing` se a casa estiver fora do tabuleiro.

    position 0 0 --> Just (...)

    position 6 0 --> Nothing

-}
position : Int -> Int -> Maybe Position
position r c =
    if r >= 0 && r < boardSize && c >= 0 && c < boardSize then
        Just (Position r c)

    else
        Nothing


{-| Linha da posição (0 = topo).
-}
row : Position -> Int
row (Position r _) =
    r


{-| Coluna da posição (0 = esquerda).
-}
col : Position -> Int
col (Position _ c) =
    c


{-| As 36 casas do tabuleiro, linha a linha (da esquerda para a direita).
-}
allPositions : List Position
allPositions =
    List.range 0 (boardSize * boardSize - 1)
        |> List.map (\i -> Position (i // boardSize) (modBy boardSize i))


type Direction
    = Up
    | Down
    | Left
    | Right


{-| Muralha móvel; `direction` é o sentido em que ela se desloca.
-}
type alias Wall =
    { position : Position
    , direction : Direction
    }


{-| Arqueiro; `direction` é o sentido em que ele atira.
-}
type alias Archer =
    { position : Position
    , direction : Direction
    }


{-| O que uma muralha faz com uma flecha: bloqueia ou reflete.
-}
type WallEffect
    = Block
    | Reflect


{-| Alcance do empurrão: uma ou duas casas.
-}
type PushRange
    = Single
    | Double


{-| Decretos em vigor: um para as muralhas e outro para o empurrão.
-}
type alias Decrees =
    { wall : WallEffect
    , push : PushRange
    }


{-| Um decreto que pode ser reescrito pelo jogador.
-}
type Decree
    = WallDecree WallEffect
    | PushDecree PushRange


{-| Jogada do cavaleiro em um turno.
-}
type Action
    = Step Direction
    | Wait
    | Push Direction
    | Rewrite Decree


type Status
    = Playing
    | Won
    | Lost


{-| Por que a partida foi perdida.
-}
type LossReason
    = Threatened
    | TurnLimit
    | Caught


{-| O que aconteceu durante um turno, na ordem em que aconteceu.
-}
type Event
    = KnightMoved Position Position
    | KnightWaited
    | WallMoved Position Position
    | WallBounced Position Direction
    | ArrowFired Position (List Position)
    | ArcherPushed Position Position
    | ArcherRemoved Position
    | ShadowMoved Position Position
    | DecreeRewritten Decree
    | GameWon
    | GameLost LossReason


{-| Estado de uma partida, espelho do termo `state/_` do Prolog.

`shadow` é a casa da sombra, quando o puzzle usa a mecânica do Eco; `Nothing`
quando não há sombra (a maioria dos puzzles). No JSON, a chave `shadow` só
aparece quando há sombra, então estados sem sombra têm o mesmo formato de
sempre.

-}
type alias GameState =
    { knight : Position
    , exit : Position
    , walls : List Wall
    , archers : List Archer
    , decrees : Decrees
    , turn : Int
    , limit : Int
    , status : Status
    , shadow : Maybe Position
    }


{-| Estado mais o que o servidor calculou sobre ele: as casas ameaçadas e as
ações legais (vazia quando a partida terminou).
-}
type alias Game =
    { state : GameState
    , threats : List Position
    , actions : List Action
    }


{-| Peça a desenhar numa casa. Os nomes levam o sufixo `Piece` porque `Wall` e
`Archer` já são construtores dos registros acima.
-}
type Piece
    = KnightPiece
    | ExitPiece
    | WallPiece Direction
    | ArcherPiece Direction
    | ShadowPiece



-- CONSULTAS


{-| A casa está ameaçada? Apenas consulta a lista calculada pelo Prolog.
-}
isThreatened : Game -> Position -> Bool
isThreatened game pos =
    List.member pos game.threats


{-| A ação é legal? Apenas consulta a lista calculada pelo Prolog.
-}
isLegal : Game -> Action -> Bool
isLegal game action =
    List.member action game.actions


{-| Peça a desenhar na casa, se houver. O cavaleiro prevalece sobre a saída
quando os dois ocupam a mesma casa.
-}
pieceAt : GameState -> Position -> Maybe Piece
pieceAt state pos =
    if pos == state.knight then
        Just KnightPiece

    else if pos == state.exit then
        Just ExitPiece

    else
        case List.filter (\wall -> wall.position == pos) state.walls of
            wall :: _ ->
                Just (WallPiece wall.direction)

            [] ->
                List.filter (\archer -> archer.position == pos) state.archers
                    |> List.head
                    |> Maybe.map (\archer -> ArcherPiece archer.direction)


{-| Turnos restantes até o limite (nunca negativo).
-}
turnsLeft : GameState -> Int
turnsLeft state =
    max 0 (state.limit - state.turn)



-- RÓTULOS EM PORTUGUÊS


directionLabel : Direction -> String
directionLabel direction =
    case direction of
        Up ->
            "Cima"

        Down ->
            "Baixo"

        Left ->
            "Esquerda"

        Right ->
            "Direita"


{-| Direção com preposição, para compor frases.
-}
directionPhrase : Direction -> String
directionPhrase direction =
    case direction of
        Up ->
            "para cima"

        Down ->
            "para baixo"

        Left ->
            "para a esquerda"

        Right ->
            "para a direita"


actionLabel : Action -> String
actionLabel action =
    case action of
        Step direction ->
            "Andar " ++ directionPhrase direction

        Wait ->
            "Esperar"

        Push direction ->
            "Empurrar " ++ directionPhrase direction

        Rewrite decree ->
            "Decretar: " ++ decreeLabel decree


decreeLabel : Decree -> String
decreeLabel decree =
    case decree of
        WallDecree Block ->
            "muralhas bloqueiam flechas"

        WallDecree Reflect ->
            "muralhas refletem flechas"

        PushDecree Single ->
            "empurrão de 1 casa"

        PushDecree Double ->
            "empurrão de 2 casas"


{-| Os decretos em vigor, para o painel da partida.
-}
decreesLabel : Decrees -> String
decreesLabel decrees =
    decreeLabel (WallDecree decrees.wall) ++ "; " ++ decreeLabel (PushDecree decrees.push)


lossReasonLabel : LossReason -> String
lossReasonLabel reason =
    case reason of
        Threatened ->
            "O cavaleiro foi atingido"

        TurnLimit ->
            "O limite de turnos acabou"

        Caught ->
            "A sombra alcançou o cavaleiro"


{-| O decreto alternativo da mesma família.
-}
otherDecree : Decree -> Decree
otherDecree decree =
    case decree of
        WallDecree Block ->
            WallDecree Reflect

        WallDecree Reflect ->
            WallDecree Block

        PushDecree Single ->
            PushDecree Double

        PushDecree Double ->
            PushDecree Single


eventLabel : Event -> String
eventLabel event =
    case event of
        KnightMoved from to ->
            "O cavaleiro foi de " ++ positionLabel from ++ " para " ++ positionLabel to

        KnightWaited ->
            "O cavaleiro esperou"

        WallMoved from to ->
            "Uma muralha foi de " ++ positionLabel from ++ " para " ++ positionLabel to

        WallBounced pos direction ->
            "Uma muralha em " ++ positionLabel pos ++ " bateu e passou a ir " ++ directionPhrase direction

        ArrowFired from path ->
            "O arqueiro em " ++ positionLabel from ++ " atirou: " ++ String.join ", " (List.map positionLabel path)

        ArcherPushed from to ->
            "Um arqueiro foi empurrado de " ++ positionLabel from ++ " para " ++ positionLabel to

        ArcherRemoved pos ->
            -- No Prolog, archer_removed é eliminação: esmagado por um empurrão
            -- ou atingido por uma flecha refletida. Ele nunca sai do tabuleiro.
            "O arqueiro em " ++ positionLabel pos ++ " foi eliminado"

        ShadowMoved from to ->
            "A sombra foi de " ++ positionLabel from ++ " para " ++ positionLabel to

        DecreeRewritten decree ->
            "Decreto reescrito: " ++ decreeLabel decree

        GameWon ->
            "Vitória!"

        GameLost reason ->
            "Derrota: " ++ lossReasonLabel reason


{-| Casa em linguagem natural, contando linhas e colunas a partir de 1.
-}
positionLabel : Position -> String
positionLabel (Position r c) =
    "(linha " ++ String.fromInt (r + 1) ++ ", coluna " ++ String.fromInt (c + 1) ++ ")"
