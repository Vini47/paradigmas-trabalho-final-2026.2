/*  generator.pl: Geração automática de puzzles.

    A IDEIA: GERAR E TESTAR
    -----------------------
    O gerador não sabe montar um puzzle bom. Ele sorteia um tabuleiro e
    pergunta ao solver.pl se o tabuleiro presta; se não presta, sorteia
    outro. Em Prolog isso é uma conjunção com backtracking:

        between(1, Max, _), sorteia(T), aceita(T, Puzzle), !

    Cada volta do between/3 é uma tentativa. Se aceita/2 falha, o Prolog
    volta ao between/3 e sorteia de novo; o corte para na primeira aceita.

    QUANDO UM TABULEIRO É ACEITO
    ----------------------------
      1. tem solução: solve/2 encontra uma sequência dentro do limite de
         busca (max_search_turns/1);
      2. não é trivial: a menor solução é MAIOR que a distância entre o
         cavaleiro e a saída, ou seja, as peças obrigam a desviar ou a
         esperar;
      3. exige precisão: há poucas soluções mínimas (count_solutions/3,
         de analysis.pl).

    O limite de turnos do puzzle gerado é o tamanho da menor solução mais
    uma folga, como nos puzzles feitos à mão.

    SEMENTE
    -------
    O sorteio usa uma semente: a mesma semente gera sempre o mesmo puzzle
    (na mesma versão do SWI-Prolog). Assim um puzzle gerado pode ser
    repetido e um teste que falha pode ser reproduzido.

    COMO TESTAR NO TERMINAL
    -----------------------
        $ swipl backend/prolog/generator.pl
        ?- generate(42, S), solver:solve(S, Actions).
        $ swipl -g run_tests -t halt backend/prolog/test_generator.pl
*/

:- module(generator,
          [ generate/2      % +Seed, -State
          ]).

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(random)).
:- use_module(state).
:- use_module(solver).
:- use_module(analysis).

%   Parâmetros do sorteio. Ficam em fatos para serem lidos e ajustados num
%   lugar só.
max_attempts(40).           % tabuleiros sorteados antes de desistir
max_search_turns(10).       % profundidade máxima da busca em cada um
min_exit_distance(5).       % distância mínima entre cavaleiro e saída
wall_count(2, 4).           % mínimo e máximo de muralhas
archer_count(0, 2).         % mínimo e máximo de arqueiros
shadow_chance(30).          % % dos sorteios que ganham uma sombra (Eco)
max_shortest_solutions(100).
turn_slack(3).              % turnos de folga além da menor solução

%!  generate(+Seed, -State) is semidet.
%
%   State é um puzzle no turno 0 que tem solução, sorteado a partir da
%   semente inteira Seed. Falha se nenhuma das max_attempts/1 tentativas
%   for aceita.
%
%   set_random/1 troca a semente do gerador de números aleatórios do
%   Prolog; os sorteios seguintes dependem só dela.
generate(Seed, State) :-
    must_be(integer, Seed),
    set_random(seed(Seed)),
    max_attempts(Max),
    between(1, Max, _Attempt),
    random_board(Board),
    accept(Board, State),
    !.

/* =========================================================================
   1. SORTEIO
   ========================================================================= */

%!  random_board(-Board) is det.
%
%   Board é board(Knight, Exit, Walls, Archers, Shadow): peças em casas
%   distintas, com a saída longe o bastante do cavaleiro. Cada sorteio tira a
%   casa escolhida da lista de casas livres, então duas peças nunca coincidem.
%   A sombra entra numa das casas que sobraram, em parte dos sorteios.
random_board(board(Knight, Exit, Walls, Archers, Shadow)) :-
    findall(Pos, in_bounds(Pos), Cells),
    pick_cell(Cells, Knight, Free1),
    min_exit_distance(MinDistance),
    include(far_from(Knight, MinDistance), Free1, FarCells),
    random_member(Exit, FarCells),
    selectchk(Exit, Free1, Free2),
    wall_count(MinWalls, MaxWalls),
    random_between(MinWalls, MaxWalls, WallCount),
    pick_pieces(WallCount, wall, Free2, Free3, Walls),
    archer_count(MinArchers, MaxArchers),
    random_between(MinArchers, MaxArchers, ArcherCount),
    pick_pieces(ArcherCount, archer, Free3, Free4, Archers),
    maybe_shadow(Free4, Shadow).

%!  maybe_shadow(+Free, -Shadow) is det.
%
%   Em cerca de shadow_chance/1 por cento dos sorteios, a sombra (Eco) entra
%   numa casa livre; nos demais, Shadow é none. Assim parte dos puzzles
%   gerados usa a mecânica e os outros seguem iguais aos de antes.
maybe_shadow(Free, Shadow) :-
    shadow_chance(Chance),
    random_between(1, 100, Roll),
    (   Roll =< Chance,
        Free \== []
    ->  random_member(Pos, Free),
        Shadow = shadow(Pos)
    ;   Shadow = none
    ).

%!  pick_cell(+Free0, -Cell, -Free) is det.
pick_cell(Free0, Cell, Free) :-
    random_member(Cell, Free0),
    selectchk(Cell, Free0, Free).

%!  pick_pieces(+N, +Kind, +Free0, -Free, -Pieces) is det.
%
%   Pieces são N peças do tipo Kind (wall ou archer), cada uma numa casa
%   de Free0 e com uma direção sorteada.
pick_pieces(0, _Kind, Free, Free, []) :- !.
pick_pieces(N, Kind, Free0, Free, [Piece | Pieces]) :-
    pick_cell(Free0, Pos, Free1),
    findall(Dir, direction(Dir), Dirs),
    random_member(Dir, Dirs),
    Piece =.. [Kind, Pos, Dir],
    N1 is N - 1,
    pick_pieces(N1, Kind, Free1, Free, Pieces).

far_from(From, MinDistance, Pos) :-
    distance(From, Pos, Distance),
    Distance >= MinDistance.

%!  distance(+From, +To, -Distance) is det.
%
%   Número de passos entre duas casas num tabuleiro vazio.
distance(Row0-Col0, Row-Col, Distance) :-
    Distance is abs(Row - Row0) + abs(Col - Col0).

/* =========================================================================
   2. TESTE
   ========================================================================= */

%!  accept(+Board, -State) is semidet.
%
%   State é o puzzle de Board, se Board passa nos três critérios do
%   cabeçalho.
accept(board(Knight, Exit, Walls, Archers, Shadow), State) :-
    max_search_turns(SearchTurns),
    new_state(Knight, Exit, Walls, Archers, SearchTurns, Trial0),
    set_shadow(Trial0, Shadow, Trial),
    solve(Trial, Actions),
    length(Actions, Length),
    distance(Knight, Exit, Distance),
    Length > Distance,
    max_shortest_solutions(MaxCount),
    Cap is MaxCount + 1,                % contar além do teto não muda nada
    count_solutions(Trial, Cap, Count),
    Count =< MaxCount,
    turn_slack(Slack),
    Limit is Length + Slack,
    set_limit(Trial, Limit, State).
