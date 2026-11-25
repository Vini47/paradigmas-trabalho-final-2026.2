# Castelo Inquieto

## 1. Identificação

| Nome completo                   | Matrícula | Turma (14h/16h) | Usuário GitHub    |
| ------------------------------- | --------- | --------------- | ----------------- |
| Vitor Valerio Hoffmann          | 222006211 | 14h             | @vitor-hoffmann   |
| Atyrson Souto da Silva          | 251005945 | 14h             | @Atyrson          |
| Limírio Correia Guimarães       | 200040201 | 14h             | @LimirioGuimaraes |
| Pedro Henrique Ferreira         | 200026151 | 14h             | @PedroHhenriq     |
| Vinicius Castelo Ferreira       | 200062883 | 14h             | @Vini47           |
| Pedro Henrique Braga de Morais  | 211062384 | 14h             | @Stain19          |
| Vinicius Angelo de Brito Vieira | 190118059 | 14h             | @viniciusvieira00 |

- **Nome do projeto:** Castelo Inquieto
- **Nome do grupo:** Cavaleiros Declarativos
- **Repositório:** https://github.com/Vini47/paradigmas-trabalho-final-2026.2
- **Commit ou tag entregue:** `v1.0`
- **Ponto de partida:** jogo inventado
- **Slides da apresentação oral:** `docs/apresentacao-paradigmas.pdf`

## 2. Resumo

O Castelo Inquieto é um jogo de puzzle por turnos num tabuleiro 6x6, para quem gosta de quebra-cabeças de raciocínio: o cavaleiro precisa chegar à saída desviando de muralhas móveis, arqueiros e de uma sombra (Eco) que espelha seus passos, podendo reescrever decretos e empurrar arqueiros. Todas as regras ficam em Prolog (SWI-Prolog): ele representa o estado do jogo, aplica o turno (jogada do cavaleiro, muralhas, arqueiros e sombra), calcula as casas ameaçadas, busca por backtracking a solução mais curta e a dica, e gera puzzles novos a partir de uma semente, garantindo que tenham solução. Uma ponte FastAPI/Python (janus) só repassa JSON, e o frontend em Elm desenha o tabuleiro e conversa com a API.

![Captura de tela do sistema](docs/captura.png)

## 3. Como executar

**Requisitos**:

- SWI-Prolog 9.2 ou mais novo, com o comando `swipl` no PATH (usamos 10.0.2)
- Node.js 20.19 ou mais novo na série 20, ou 22.12 ou mais novo, com `npm` (usamos Node 24.21 e npm 11.19)
- uv, que instala sozinho o Python 3.11 ou mais novo (usamos uv 0.9.17 e Python 3.12)
- `make`
- um compilador C: Xcode Command Line Tools no macOS (`xcode-select --install`)
  ou `build-essential` no Debian/Ubuntu. O `janus-swi` só tem pacote pronto
  para Windows; no macOS e no Linux, o `uv sync` compila a extensão na hora.

O Elm 0.19.2, o `elm-format` e o `elm-test` são instalados pelo `npm` em
`frontend/node_modules`. Nada precisa ser instalado globalmente.

**Instalação e execução:**

Na raiz do repositório:

```sh
make install    # uv sync no backend e npm install no frontend (só na primeira vez)
make dev        # sobe o backend na porta 8000 e o frontend na 5173
```

Depois, abra http://localhost:5173, escolha um puzzle e jogue. A
documentação da API fica em http://localhost:8000/docs.

Sem `make`, use dois terminais:

```sh
# terminal 1
cd backend
uv sync
uv run fastapi dev app/main.py

# terminal 2
cd frontend
npm install
npm run dev
```

Se o `uv sync` falhar ao instalar o `janus-swi`, confira se `swipl --version`
funciona e se há um compilador C. Se o SWI-Prolog foi atualizado depois da
primeira instalação, o `janus-swi` guardado no cache ainda aponta para a
versão antiga. Para compilá-lo de novo, rode na pasta `backend`:

```sh
uv sync --reinstall-package janus-swi --no-binary-package janus-swi --no-cache
```

**Testes:**

```sh
make test           # tudo: PLUnit, pytest e elm-test
make test-prolog    # só o Prolog
make test-backend   # só a API, com o Prolog de verdade por trás
make test-elm       # só o Elm
```

Rode o `elm-test` por `make test-elm` ou `npm test`, não por `npx elm-test`:
o `npx` pode baixar uma versão que não funciona com o Elm 0.19.2.

**Testado em:** macOS 27.2 (Apple Silicon), no Chromium 156

## 4. Arquitetura

```
[Elm] --HTTP/JSON--> [Python] --janus--> [Prolog]
```

| Parte  | Responsabilidade                                                                                                                                                                 | Arquivos principais                                                                                                          |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Prolog | Detém todas as regras do jogo: estado, motor de turnos, ameaças, busca de soluções, dica e geração de puzzles.                                                                   | `state.pl`, `engine.pl`, `tactics.pl`, `solver.pl`, `analysis.pl`, `generator.pl`, `hint.pl`, `api.pl`                       |
| Elm    | Apresenta o jogo e controla a interface (tabuleiro, botões, animações, atalhos de teclado); não decide regras — quem decide jogadas legais, ameaças e próximo estado é o Prolog. | `frontend/src/Main.elm`, `frontend/src/Castle.elm`, `frontend/src/Api.elm`, `frontend/src/View.elm`, `frontend/src/Keys.elm` |
| Python | Só integração: repassa JSON entre o Elm e o Prolog via janus; nenhuma regra de jogo.                                                                                             | `backend/app/main.py`, `backend/app/prolog.py`                                                                               |

## 5. Parte em Prolog

### 5.1 Predicados principais

| Predicado                                                                        | Local                                  | O que faz                                                                                                                                                                                                                                                       |
| -------------------------------------------------------------------------------- | -------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `move(+State, ?Action, -NewState)` e `move(+State, ?Action, -NewState, -Events)` | `engine.pl:49` e `engine.pl:59`        | Transição de turno. Exige partida em andamento e encadeia ação do jogador, sombra, muralhas, fogo cruzado e fim de turno. Com `Action` livre, enumera por backtracking todas as jogadas válidas. A versão `/4` também devolve os eventos do turno.              |
| `solve(+State, -Actions)`                                                        | `solver.pl:73`                         | Devolve a menor sequência de ações que vence. Aprofunda a busca com `between/3`, testa `winnable/1` e mantém a primeira profundidade que funciona com `!`.                                                                                                      |
| `threatened(+State, ?Pos)`                                                       | `tactics.pl:49`                        | `Pos` está na linha de tiro de algum arqueiro. Com `Pos` livre, enumera as casas ameaçadas (podem repetir).                                                                                                                                                     |
| `state_dict(?State, ?Dict)`                                                      | `state.pl:215` e `state.pl:234`        | Ponte com o JSON da API, nos dois sentidos. Com `State` conhecido, monta o dict. Caso contrário, lê o dict validando cada campo e falha se ele for malformado.                                                                                                  |
| `count_solutions(+State, +Max, -Count)`                                          | `backend/prolog/analysis.pl`           | Conta, até `Max`, as soluções de tamanho mínimo. `generate/2` usa para descartar tabuleiros com muitas soluções.                                                                                                                                                |
| `generate(+Seed, -State)`                                                        | `backend/prolog/generator.pl:70`       | Gera e testa: sorteia tabuleiros a partir da semente e fica com o primeiro que `solve/2` resolve, que não é trivial e que tem no máximo 100 soluções mínimas. Parte dos tabuleiros recebe uma sombra.                                                           |
| `puzzle(3, ?Name, -State)` e `puzzle(4, ?Name, -State)`                          | `backend/prolog/state.pl:417` e `:425` | O Espelho da Muralha: só se vence reescrevendo as muralhas para `reflect`. O Escudo Empurrado: só se vence empurrando um arqueiro. As duas têm solução mínima única, conferida por `audit.pl`.                                                                  |
| `move_shadow(+Action, +State0, -State, -Events)`                                 | `backend/prolog/tactics.pl:247`        | A sombra (Eco) espelha o passo do cavaleiro: anda na direção oposta e, nas outras ações, fica parada. `move/3` a chama no mesmo fluxo das demais mecânicas e `outcome/3` declara derrota (`game_lost(caught)`) quando ela termina o turno na casa do cavaleiro. |
| `puzzle(5, ?Name, -State)`                                                       | `backend/prolog/state.pl:434`          | A Sombra: ir reto encosta na sombra; a solução dá a volta e a prende na borda. Tem solução mínima única de 6 passos, conferida por `count_solutions/3`.                                                                                                         |

### 5.2 Conceitos do paradigma lógico utilizados

- [x] Fatos e regras como base de conhecimento: `clockwise/2` em `tactics.pl:40-43`, as tabelas de `puzzle/3` em `state.pl` e as regras de `move/4` em `engine.pl:59`.
- [x] Unificação e casamento de padrões: `State = state(Knight, Exit, Walls, Archers, Shadow, Decrees, Turn, Limit, Status)` em `state.pl:218`, e as cláusulas de `apply_action/4` por tipo de ação (`step(Dir)`, `wait`, `push(Dir)`, `rewrite(...)`) em `engine.pl:83-95`.
- [x] Recursão (inclusive sobre listas): `step_walls/5` em `engine.pl:124-128` (lista de muralhas com acumulador), `winnable/1` em `solver.pl:90-95` e `winning_actions/2` em `solver.pl:105-113`.
- [x] Backtracking e múltiplas soluções: `move/3` enumera jogadas com `Action` livre (`engine.pl:49`), `threatened/2` enumera casas (`tactics.pl:49`) e `winnable/1` explora as jogadas em `solver.pl:90-95`. O gerador tenta de novo com `between/3` em `generator.pl:74`.
- [x] `findall/3`, `bagof/3`, `setof/3` ou similares: `findall/3` em `api.pl:89`, `api.pl:98` e `api.pl:106`, e em `tactics.pl:107` e `generator.pl:90`. Também `aggregate_all(count, ...)` em `analysis.pl:73`.
- [x] Corte (`!`) ou negação (`\+`), e por que foram necessários: o `!` em `solve/2` (`solver.pl:80`) para na menor solução, sem buscar as mais longas. O `!` em `state_dict/2` (`state.pl:217`) escolhe a direção estado para dict. O `!` em `generator.pl:77` aceita o primeiro puzzle válido. O `\+ occupied(...)` em `engine.pl:87` e o `\+ memberchk(...)` em `analysis.pl:57` descartam passos inválidos e ações desabilitadas.
- [ ] Programação por restrições (CLP(FD) ou outra): não utilizado.
- [x] Predicados de ordem superior (`maplist`, `foldl`, `include` e afins): `maplist/3` em `state.pl:221-222` e `api.pl:91`, e `include/3` em `generator.pl:93`.
- [x] Outro: tabling (`:- table winnable/1` em `solver.pl:61` e `:- table can_win/2` em `analysis.pl:48`) para não reexplorar estados repetidos. Também o se-então-senão `( -> ; )` em `step_wall/5` (`engine.pl:134-142`) e `limit/2` de `library(solution_sequences)` em `analysis.pl:73`.

### 5.3 Trecho em destaque

Trecho em destaque: `winnable/1`, em `solver.pl:90-95`.

```prolog
winnable(State) :-
    state_status(State, won).
winnable(State) :-
    move(State, _Action, Next),
    rebase(Next, Rebased),
    winnable(Rebased).
```

O código declara o que é "dar para vencer": um estado é `winnable` se já é uma vitória, ou se existe alguma jogada `move/3` que leve a um estado também `winnable`. Não há laço, pilha de busca, lista de visitados nem escolha explícita de jogada. O `_Action` livre faz o `move/3` oferecer cada jogada válida, e a ordem das cláusulas descreve os dois casos possíveis. Os estados de derrota somem sem teste explícito, porque não são vitória e `move/3` falha neles.

O Prolog chega à resposta por unificação e backtracking. Ele tenta a primeira cláusula e, se ela falha, tenta a segunda. Dentro dela, cada jogada unifica `Next`, a chamada recursiva desce, e uma falha volta à próxima jogada. O `:- table winnable/1` apenas memoriza os estados já resolvidos, sem mudar a definição lógica. Por isso o trecho é programação lógica: ele é a especificação da relação "estado vencível", e a busca em profundidade com poda vem do mecanismo de resolução da linguagem, não de um algoritmo imperativo traduzido.

## 6. Parte em Elm

### 6.1 Modelo e mensagens

```elm
type Remote a
    = Loading
    | Loaded a
    | Failed Api.Error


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
```

O estado da interface é descrito por custom types, e não por `Bool` ou strings soltas. `Phase` diz em que momento a partida está (parada, jogando, escolhendo decreto, animando, vitória, derrota) e o `case` do `update` e da `view` precisa tratar todas as fases, senão o compilador recusa. Pelo mesmo motivo `Action` (`Step`, `Wait`, `Push`, `Rewrite`), `Decree`, `Status` e `Event` são tipos próprios em `Castle.elm`: uma jogada "andar para cima" é `Step Up`, nunca a string `"up"`, então um erro de digitação ou um caso esquecido vira erro de compilação. `Remote a` (`Loading | Loaded a | Failed Api.Error`) substitui o trio "booleano de carregando + valor opcional + erro opcional", que admitiria combinações sem sentido (carregando e falhou ao mesmo tempo). Ausência e falha são `Maybe` (`current`, `hint`, `error`) e `Result` (as mensagens `Got...` carregam `Result Api.Error a`), nunca `null` ou exceção: o tipo obriga a tratar o caso ruim.

O campo `pending` garante no máximo uma requisição de jogo em voo. Enquanto ela não volta, o `update` ignora jogar, pedir dica, resolver, reiniciar ou trocar de puzzle (e não apenas desabilita botões na `view`), de modo que uma resposta atrasada nunca sobrescreve uma partida já reiniciada ou trocada. A resposta de uma jogada traz a lista de eventos do turno (cavaleiro andou, muralha se moveu, flecha disparada, etc.). Ela vai para `eventQueue`, e uma subscription `Time.every 350 AnimationTick`, ativa só na fase `Animating`, move um evento por vez para `events` até a fila esvaziar; só então a fase volta a `PlayingPhase`, `WonPhase` ou `LostPhase`, conforme o `Status` devolvido pelo Prolog.

### 6.2 Conceitos do paradigma funcional utilizados

- [x] Arquitetura Elm (Model, update, view): `Main.elm:123` (`Model`), `Main.elm:171` (`Msg`), `Main.elm:204` (`update`), `view` (`Main.elm:704`), `subscriptions` em `Main.elm:1053`; `Browser.element` em `Main.elm:57`
- [x] Custom types e `case` exaustivo: `Phase` (`Main.elm:114`), `Remote` (`Main.elm:88`), `Action`/`Decree`/`Status`/`Event` (`Castle.elm:155-195`); `case` sobre `Status` em `phaseForGame` (`Main.elm:645`) e sobre `Event` em `eventLabel` (`Castle.elm:396`)
- [x] `Maybe` e `Result` no lugar de null e exceções: `Castle.position : Int -> Int -> Maybe Position` (`Castle.elm:77`); `Model.current : Maybe Current` (`Main.elm:125`); `Result Api.Error a` em `Api.puzzles`/`Api.move` (`Api.elm:160`, `Api.elm:172`) e em `fromResponse` (`Api.elm:273`)
- [x] Funções de ordem superior e aplicação parcial: `List.filter`/`List.map` com lambdas (`Castle.elm:271`, `Castle.elm:105`); `Api.puzzles GotPuzzles` e `Api.move ... GotMove` passam o construtor de `Msg` como função (`Main.elm:216`, `Main.elm:265`); `Decode.map2 Wall positionDecoder ...` aplica o construtor parcialmente (`Api.elm:448`)
- [x] Composição (`|>`, `>>`): `.game >> phaseForGame` e `.history >> List.isEmpty >> not` (`Main.elm:681`, `Main.elm:966`); pipelines `|> Decode.andThen` (`Api.elm:427`)
- [x] Decoders e encoders JSON: `positionDecoder` (`Api.elm:422`), `gameStateDecoder` (`Api.elm:362`), `nonNegativeIntDecoder` (`Api.elm:406`), `shadowDecoder` (`Api.elm:389`); encoders com `Encode.object` em `Api.move` (`Api.elm:179`) e `encodeGameState` (`Api.elm:613`); decoder de teclado `keyDecoder` (`Main.elm:1065`)
- [x] Comandos e subscriptions (efeitos controlados): `Cmd Msg` devolvido por `update` e `startRequest` (`Main.elm:447`), requisições em `Api.elm:250` (`Http.request`); `subscriptions` com `Time.every 350 AnimationTick` e `Browser.Events.onKeyDown` (`Main.elm:1053-1062`)
- [x] Imutabilidade e atualização de records: `{ model | puzzles = Loaded entries }` (`Main.elm:208`), `{ model | pending = True, error = Nothing }` (`Main.elm:449`); nenhum valor é modificado, `update` devolve um `Model` novo
- [x] Outro: tipo opaco `Position` (`Castle.elm:59`), cujo construtor não é exportado; a única forma de criar uma posição é `Castle.position` (`Castle.elm:77`), que recusa casas fora do tabuleiro 6x6, tornando estados inválidos impossíveis de representar

### 6.3 Trecho em destaque

`frontend/src/Castle.elm:77` e `frontend/src/Api.elm:422`:

```elm
position : Int -> Int -> Maybe Position
position r c =
    if r >= 0 && r < boardSize && c >= 0 && c < boardSize then
        Just (Position r c)

    else
        Nothing
```

```elm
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
```

`Position` é um tipo opaco: o módulo `Castle` exporta o tipo mas não o construtor, então o único caminho para obter uma `Position` é a função `position`, que devolve `Maybe` e só aceita linhas e colunas de 0 a 5. Assim, em qualquer ponto do programa, uma `Position` em mãos é necessariamente uma casa válida do tabuleiro; não existe valor "linha 6" ou "coluna -1" para tratar depois, e o compilador impede que alguém o fabrique.

O `positionDecoder` leva essa garantia até a fronteira com o servidor. Ele lê `row` e `col`, passa o par por `Castle.position` dentro de `Decode.andThen` e, se a casa é inválida, falha explicitamente com uma mensagem (`Decode.fail`), sem valor padrão que esconda uma mudança no contrato da API. A falha sobe como `Err (BadBody ...)` em `fromResponse` e vira um erro mostrado na tela, em vez de um estado corrompido. Tudo é puro: decodificar é uma função de JSON para `Result`, sem efeitos, o que a torna fácil de testar (`frontend/tests/ApiTest.elm`, `frontend/tests/CastleTest.elm`).

## 7. Integração

| Rota / chamada      | Entrada             | Saída                                                                  | Predicado Prolog                                                                                           |
| ------------------- | ------------------- | ---------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------- |
| `GET /api/puzzles`  | nenhuma             | lista de `{id, name, game}`, uma por fase                              | `api_puzzles/1`                                                                                            |
| `POST /api/move`    | `{state, action}`   | `{game, events}`: estado depois da jogada e eventos do turno, em ordem | `api_move/3`                                                                                               |
| `POST /api/solve`   | `{state}`           | `{actions}`: plano mais curto a partir do estado                       | `api_solve/2` (e `api_solve/3`, com limite em segundos)                                                    |
| `POST /api/hint`    | `{state}`           | `{action, reason}`: próxima jogada e o motivo em português             | `api_hint/2` (e `api_hint/3`)                                                                              |
| `GET /api/generate` | `?seed=N`, opcional | `{seed, game}`: puzzle com solução; mesma semente, mesmo puzzle        | `api_generate/1` (sem semente) e `api_generate/2` (com semente); `api_generate/3` aceita o limite de tempo |

Quando o Prolog recusa o pedido (`invalid_state`, `invalid_action`, `illegal_move`, `game_over`, `unsolvable`, `search_timeout`, `invalid_seed`, `generation_failed`), `main.py` responde HTTP 422 com `{"detail": "<mensagem em português>"}`. Corpo malformado também vira 422 com `detail` em texto.

## 8. Testes e validação

- **PLUnit no Prolog (216 testes, todos passando em `make test-prolog`):** `test_state.pl` (38), `test_engine.pl` (38), `test_solver.pl` (17), `test_tactics.pl` (47), `test_hint.pl` (7), `test_api.pl` (37), `test_analysis.pl` (21) e `test_generator.pl` (11). Cobrem conversão estado/JSON, turno, busca, ameaças, dicas, fachada e geração.
- **pytest no backend (23 testes passando, contando as parametrizações):** `backend/tests/test_api.py` e `backend/tests/test_integration.py` rodam com o Prolog real por trás do FastAPI, sem mocks. A integração joga as fases até vencer seguindo as dicas, confere que toda ação oferecida é aceita e vence puzzles gerados por semente. Também confere que as mensagens de erro cobrem todos os códigos de `api.pl` e que o contrato bate com as fixtures do Elm.
- **elm-test no frontend (134 testes passando):** `frontend/tests/ApiTest.elm`, `CastleTest.elm` e `KeysTest.elm` testam decoders, regras puras do domínio e teclado.
- **Validador `scripts/validar_entrega.py`:** confere a forma do `RELATORIO.md` (campos preenchidos, tabelas, seções, arquivos referenciados existentes) antes da entrega.
- **Casos de borda cobertos:** estado ou ação inválidos, jogada ilegal e partida já encerrada (`game_over`) na fachada; derrota por esperar até o limite de turnos; fase sem solução (`unsolvable`); timeout de busca em solve, hint e geração (`search_timeout`), com teste de que a busca volta a funcionar depois do timeout; semente não inteira (`invalid_seed`); flecha refletida pelo decreto `reflect` e ameaças que seguem o alvo; arqueiro empurrado contra a muralha; contato com a sombra (derrota por `caught`) e espelhamento que evita o contato.

## 9. Limitações e problemas conhecidos

- **A geração é variável e tem teto de tempo.** Cada tabuleiro sorteado passa pelo solver (até 40 tentativas por semente), então o tempo muda bastante de semente para semente. Há um limite de 10 s; se estourar, a API devolve `search_timeout`. O mesmo limite vale para `solve` e `hint`, e uma fase mais difícil do que as cadastradas pode estourar a busca.
- **A reprodutibilidade da semente depende do SWI-Prolog.** A mesma semente só devolve o mesmo puzzle na mesma versão do SWI-Prolog, pois o gerador usa `set_random/1` e `random_between/3` do sistema. Não garantimos o mesmo resultado entre versões.
- **A busca pela solução é por força bruta com profundidade limitada.** O `solve/2` usa o limite de turnos da própria partida como profundidade máxima e o gerador limita a busca a 10 turnos por tabuleiro (`max_search_turns/1`, `generator.pl:54`); não há heurística. Por isso a dica e a solução podem falhar ou demorar em estados mais complexos, e o conjunto de fases é pequeno.
- **Com mais tempo, faríamos** uma busca mais eficiente (por exemplo, com heurística de distância), calibraríamos a dificuldade dos puzzles gerados e adicionaríamos testes de interface ponta a ponta no navegador (hoje o Elm só é testado em funções puras e decoders).

## 10. Contribuição de cada integrante

| Integrante                      | Principais contribuições                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Vitor Valerio Hoffmann          | Interface: reorganizou os controles da partida em blocos — Movimento, Ações especiais, Ajuda (`8518a13`) — e corrigiu a animação do turno, em que as peças pulavam ao destino antes de deslizar (`fdd6432`). Mecânica Sombra/Eco de ponta a ponta: o campo `Shadow` no estado (`78b4882`), `move_shadow/4` com derrota por contato no Prolog (`f4efd5f`), o modelo, o decoder e o desenho da sombra no Elm (`37cd548`), a fase "A Sombra" (originalmente fase 6, agora fase 5) (`e2cef41`) e a sincronia do README e do RELATORIO com as fases (`173400e`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| Atyrson Souto da Silva          | Fases manuais extras "O Espelho da Muralha" e "O Escudo Empurrado" (atualmente fases 3 e 4), com arqueiros (`7f3690c`), jogadas pela API nos testes (`0c1f1ed`). Extras de análise e geração: `count_solutions/3` no solver (`5953d60`) e `generate/2`, que gera e testa puzzles solucionáveis a partir de uma semente (`f720cdd`), exposto como `GET /api/generate` (`730fd50`). No Elm: `Api.generate` e o decoder do puzzle gerado (`1c8121b`) e o botão de puzzle aleatório (`7c88453`). Documentou a rota no README (`04a8099`) e as extensões no relatório (`fb88399`), e ajustou a leitura UTF-8 em `test_api.py` (`0be5666`).                                                                                                                                                                                                                                                                                                                                                                                                                       |
| Vinicius Angelo de Brito Vieira | Apresentação no Elm: desenho das peças, legenda, barra de turno e etiquetas de decreto (`e361c24`) e os eventos do último turno no tabuleiro (`ce04f25`); extração da renderização para `View.elm` (`33591cb`). Rejeição de turno e limite negativos no decoder (`d297ab8`), teste jogando partidas inteiras pela API (`e126230`) e a documentação de execução, testes e do contrato JSON (`533f104`, `740d9e4`, `887817c`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| Vinicius Castelo Ferreira       | Arquitetura Elm e controle da partida: o fluxo de fases e a ordem dos eventos no Main (`6067022`), o commit inicial do frontend (`81a88c8`) e um ajuste no JSON (`b9f7bf7`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| Pedro Henrique Ferreira         | Mecânicas táticas em Prolog: trajetória das flechas e ameaças (`224a60e`), fogo amigo de flechas refletidas (`682c217`), reescrita de decretos (`aee8b48`), empurrão de arqueiros (`a4cb040`), integração do fogo amigo no turno com `arrow_fired` (`fd57ad5`) e `hint/2` com justificativa (`a2107e0`). Fases nomeadas auditadas (`fad819a`) e seus títulos na API (`409412f`), com os helpers de turno no solver (`edf7d85`). Frontend: tabuleiro com pips, modo reflect e d-pad (`f439082`), tema medieval e sprites (`8ecb070`, `9cb4fde`), módulo de atalhos (`2f280d3`) e a ligação de teclas, desfazer e aplicar-dica no Main (`7a2970c`). Ajustes de interface no PR de melhorias: sombra (Eco) com a aparência do cavaleiro, usando `knight.svg` como máscara e a cor própria `--c-shadow`; botões reorganizados em três colunas (puzzles, tabuleiro e comandos), com console de cruz direcional e runas de decreto com confirmação da troca; correção do modo escuro; e remoção da fase redundante "O Corredor Espelhado" (`4438482`, `da53663`). |
| Pedro Henrique Braga de Morais  | Domínio e comunicação no Elm: o módulo `Castle` com elm-test (`54a2f36`), o `Api` com decoders e encoders estritos e as fixtures (`49fc4ca`, `6454f96`) e a tela mínima do Castelo no lugar do Sudoku (`acec54f`). Backend: a fachada Prolog com testes de costura PLUnit (`c7da0ee`) e a exposição via FastAPI (`96d11d4`). Testes da API — fixtures do Elm, ameaças e derrota por flecha, eventos (`2721d89`, `16541e5`, `dd1285b`) — e correções em `requires/3` e nos atalhos (`427202a`, `b3e3950`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| Limírio Correia Guimarães       | Base do núcleo em Prolog: a representação do estado, o motor de turnos e o solver (`d1aaeae`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |

## 11. Fontes, código de terceiros e uso de IA

**Código reaproveitado.** O grupo partiu do projeto-modelo "Sudoku em Prolog + Elm", fornecido pelo professor Fábio Macêdo Mendes (commits de outubro de 2026 no histórico do repositório). Dele mantivemos a estrutura de integração: a ponte `janus-swi` entre Python e SWI-Prolog, a API FastAPI (`backend/app/main.py` e `backend/app/prolog.py`, que adaptamos às nossas rotas), o setup do frontend com Vite, Tailwind e daisyUI e o `Makefile` (ampliado). O conteúdo do jogo, porém, foi reescrito: o módulo `sudoku.pl` e seus testes foram removidos e substituídos por `state.pl`, `engine.pl`, `tactics.pl`, `solver.pl`, `analysis.pl`, `generator.pl`, `hint.pl` e `api.pl`, todos escritos pelo grupo para o Castelo Inquieto (com testes `test_*.pl`). No frontend, `Sudoku.elm` deu lugar a `Castle.elm` (domínio), `Api.elm` (decoders e chamadas HTTP), `Main.elm` (modelo, `update` e fases do jogo), `View.elm` (renderização) e `Keys.elm` (teclado), além dos estilos e sprites do jogo e dos testes em Elm.

**Referências.**

- SWI-Prolog, manual de referência: <https://www.swi-prolog.org/pldoc/doc_for?object=manual>
- SWI-Prolog, tabling (seção "Tabling" do manual): <https://www.swi-prolog.org/pldoc/man?section=tabling>
- Janus, ponte entre Python e SWI-Prolog: <https://www.swi-prolog.org/pldoc/man?section=janus>
- Elm, guia oficial: <https://guide.elm-lang.org/>
- Elm, documentação dos pacotes (`elm/json`, `elm/http`, `elm/browser`): <https://package.elm-lang.org/>
- FastAPI, documentação: <https://fastapi.tiangolo.com/>
- Tailwind CSS, documentação: <https://tailwindcss.com/docs>
- daisyUI, documentação: <https://daisyui.com/docs/>
- Vite, guia: <https://vite.dev/guide/>

**Uso de ferramentas de IA.**

- **Faixa de uso no código:** intensivo

| Ferramenta                              | Para que foi usada                                                                                                           | Como o grupo verificou o resultado                                                                                             |
| --------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| Claude (Anthropic)                      | Gerar e revisar código Prolog, Elm e Python, os testes e esta documentação, a partir das decisões de design do grupo.        | Rodando toda a suíte de testes (PLUnit, pytest e elm-test), revisando cada trecho e conferindo as referências `arquivo:linha`. |
| GitHub Copilot (Copilot SDK no VS Code) | Reorganizar controles e ícones da interface, corrigir o tema escuro, aplicar o sprite da sombra e remover a fase redundante. | Rodando `make test` e `make build`, revisando as alterações e comparando os IDs e regras das fases.                            |

## 12. Apresentação oral

- **Slides:** A Preencher
- **Roteiro:**

| Parte                     | Duração | Quem apresenta                                           |
| ------------------------- | :-----: | -------------------------------------------------------- |
| Contexto e objetivo       |  2 min  | Vitor Valerio Hoffmann                                   |
| Demonstração              |  5 min  | Atyrson Souto da Silva e Vinicius Angelo de Brito Vieira |
| Código Prolog             |  3 min  | Pedro Henrique Ferreira e Limírio Correia Guimarães      |
| Código Elm                |  3 min  | Pedro Henrique Braga de Morais                           |
| Limitações e aprendizados |  2 min  | Vinicius Castelo Ferreira                                |

## 13. Reflexão sobre os paradigmas

Em Prolog, o que mais simplificou o trabalho foi a busca. Em `solver.pl`, `winnable/1` diz apenas que um estado é vencível se já está vencido ou se existe um `move/3` para um próximo estado vencível; a exploração das alternativas, a volta atrás e a falha dos caminhos de derrota vêm do backtracking, sem laço nem pilha explícita. O mesmo vale para `solve/2`: `between/3` testa profundidades crescentes e o corte guarda a primeira solução, que é a mais curta. Como o estado é um termo imutável, desfazer uma jogada é só voltar ao termo anterior, e descrevemos o que é vencer em vez de programar passo a passo como vencer. Em uma linguagem imperativa, teríamos de escrever a pilha de busca, copiar ou restaurar o tabuleiro e tratar cada caso de falha.

Em compensação, o controle fino ficou mais difícil. Precisamos decidir onde o corte é seguro, cuidar da ordem das cláusulas e perceber que a mesma posição era revisitada por caminhos diferentes: foi isso que levou ao `:- table winnable/1` (e a `can_win/2` em `analysis.pl`), com `abolish_all_tables` entre buscas. Desempenho e terminação passam a depender de propriedades da busca que o código, lido de forma declarativa, não mostra, e erros de tabling ou de corte são mais difíceis de depurar do que um laço errado.

Em Elm, o compilador funcionou como parceiro de revisão. O tipo `Phase` (`Stopped`, `PlayingPhase`, `ChoosingDecree`, `Animating`, `WonPhase`, `LostPhase`) e o `case` exaustivo nos obrigam a tratar todas as fases, de modo que estados incoerentes, como "venceu e está escolhendo decreto", não são representáveis. Em `Castle.elm`, `Position` é um tipo opaco que só se cria por `position : Int -> Int -> Maybe Position`, então uma casa fora do tabuleiro 6x6 não passa pelo compilador. Os decoders de `Api.elm` são estritos: se o JSON vindo do Prolog não tiver o formato esperado, o erro aparece na fronteira e não como um valor `undefined` adiante. Com a pureza da linguagem, todo efeito passa por `Cmd` e `update`, e isso deixou o comportamento mais previsível. A diferença de mentalidade é que, em Prolog, descrevemos relações e deixamos o motor procurar, e o esforço vai para conter a busca. Em Elm, modelamos os dados para que o erro não seja expressável, e o esforço vai para os tipos. Em ambos, pensar nas regras antes do procedimento acabou sendo mais útil do que pensar em laços e variáveis mutáveis.
