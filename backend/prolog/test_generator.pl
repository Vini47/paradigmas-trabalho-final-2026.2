/*  test_generator.pl: Testes da geração de puzzles (generator.pl).

    Para rodar:
        $ swipl -g run_tests -t halt backend/prolog/test_generator.pl

    Nenhum teste fixa o tabuleiro que sai de uma semente: isso depende do
    gerador de números aleatórios do SWI-Prolog. O que se confere é o que
    TODO puzzle gerado precisa cumprir, para algumas sementes.
*/

:- use_module(state).
:- use_module(engine).
:- use_module(solver).
:- use_module(analysis).
:- use_module(generator).
:- use_module(library(plunit)).
:- use_module(library(lists)).

%   Sementes usadas nos testes. Cada geração leva por volta de um segundo.
seed(Seed) :-
    member(Seed, [1, 2, 3, 7]).

replay(State, [], State).
replay(State0, [Action | Actions], State) :-
    move(State0, Action, State1),
    replay(State1, Actions, State).

distance(Row0-Col0, Row-Col, Distance) :-
    Distance is abs(Row - Row0) + abs(Col - Col0).


:- begin_tests(generate).

%   O principal: todo puzzle gerado tem solução dentro do próprio limite.
test(generated_puzzles_are_solvable) :-
    forall(seed(Seed),
           ( generate(Seed, State),
             solve(State, Actions),
             replay(State, Actions, Final),
             state_status(Final, won) )).

test(same_seed_same_puzzle) :-
    generate(7, First),
    generate(7, Second),
    First == Second.

test(different_seeds_vary) :-
    findall(State, ( seed(Seed), generate(Seed, State) ), States),
    sort(States, Distinct),
    length(Distinct, Count),
    Count > 1.

%   Começa como um puzzle feito à mão: turno 0, em andamento, decretos
%   iniciais e peças em casas distintas do tabuleiro.
test(generated_puzzles_are_well_formed) :-
    forall(seed(Seed),
           ( generate(Seed, State),
             state_turn(State, 0),
             state_status(State, playing),
             state_decrees(State, [wall-block, push-single]),
             well_formed(State) )).

%   As peças obrigam a desviar ou esperar: a menor solução é mais longa
%   que o caminho num tabuleiro vazio.
test(generated_puzzles_are_not_trivial) :-
    forall(seed(Seed),
           ( generate(Seed, State),
             solve(State, Actions),
             length(Actions, Length),
             state_knight(State, Knight),
             state_exit(State, Exit),
             distance(Knight, Exit, Distance),
             Length > Distance )).

%   O limite é a menor solução mais 3 turnos de folga, e há poucas
%   soluções mínimas.
test(limit_and_shortest_solutions) :-
    forall(seed(Seed),
           ( generate(Seed, State),
             solve(State, Actions),
             length(Actions, Length),
             state_limit(State, Limit),
             Limit =:= Length + 3,
             count_solutions(State, 101, Count),
             between(1, 100, Count) )).

%   O puzzle gerado passa pela conversão JSON da API, ida e volta.
test(generated_puzzle_round_trips_as_json) :-
    generate(1, State),
    state_dict(State, Dict),
    state_dict(Back, Dict),
    Back == State.

test(seed_must_be_an_integer, error(type_error(integer, abc))) :-
    generate(abc, _).

:- end_tests(generate).

well_formed(State) :-
    state_knight(State, Knight),
    state_exit(State, Exit),
    state_walls(State, Walls),
    state_archers(State, Archers),
    findall(Pos, ( member(wall(Pos, _), Walls) ; member(archer(Pos, _), Archers) ), Pieces),
    Cells = [Knight, Exit | Pieces],
    forall(member(Pos, Cells), in_bounds(Pos)),
    sort(Cells, Distinct),
    same_length(Cells, Distinct).
