/*  test_solver.pl: Testes da busca (solver.pl).

    Para rodar:
        $ swipl -g run_tests -t halt backend/prolog/test_solver.pl

    Nenhum teste compara a solução com uma lista fixa de ações: pode haver
    mais de uma solução mínima. O que se confere é o que TODA solução
    correta precisa ter: reaplicada com move/3, termina em vitória, e tem
    o tamanho mínimo conhecido.
*/

:- use_module(state).
:- use_module(engine).
:- use_module(solver).
:- use_module(library(plunit)).
:- use_module(library(lists)).

%   replay(+State0, +Actions, -State): aplica as ações em sequência. Falha
%   se alguma delas for inválida.
replay(State, [], State).
replay(State0, [Action | Actions], State) :-
    move(State0, Action, State1),
    replay(State1, Actions, State).

%   Uma linha inteira de muralhas é uma barreira fixa: o cavaleiro, na
%   linha 5, nunca alcança a saída, na linha 0.
walled_off(Limit, State) :-
    findall(wall(2-Col, right), between(0, 5, Col), Row),
    new_state(5-0, 0-0, Row, [], Limit, State).

%   Copiados de bench_solver.pl: os puzzles do jogo têm soluções curtas, e
%   estes dois exercitam o que elas não alcançam. Em guards_state a menor
%   solução tem 13 jogadas (a busca iterativa e o tabling mais fundos); em
%   gate_state é preciso esperar a brecha da muralha chegar.
guards_state(State) :-
    new_state(5-0, 0-5,
              [wall(4-0, up), wall(5-1, right), wall(1-5, down), wall(0-4, left)],
              [], 16, State).

gate_state(State) :-
    new_state(5-0, 0-0,
              [wall(2-0, right), wall(2-1, right), wall(2-2, right),
               wall(2-3, right), wall(2-4, right)],
              [], 14, State).

:- begin_tests(solve).

%   A solução de cada puzzle básico, reaplicada, vence a partida.
test(solutions_win) :-
    forall(puzzle(_, State),
           ( solve(State, Actions),
             replay(State, Actions, Final),
             state_status(Final, won) )).

%   A busca iterativa devolve a solução MAIS CURTA.
test(push_phase_takes_4, true(Length == 4)) :-
    puzzle(1, State),
    solve(State, Actions),
    length(Actions, Length).

test(tower_phase_takes_6, true(Length == 6)) :-
    puzzle(2, State),
    solve(State, Actions),
    length(Actions, Length).

test(mirrored_phase_takes_4, true(Length == 4)) :-
    puzzle(3, State),
    solve(State, Actions),
    length(Actions, Length).

%   O caminho direto teria 10 passos; as muralhas obrigam a gastar 13.
test(guards_take_13, true(Length == 13)) :-
    guards_state(State),
    solve(State, Actions),
    length(Actions, Length).

test(gate_takes_10, true(Length == 10)) :-
    gate_state(State),
    solve(State, Actions),
    length(Actions, Length).

%   No portão, é preciso esperar a brecha chegar.
test(gate_needs_waiting) :-
    gate_state(State),
    solve(State, Actions),
    memberchk(wait, Actions).

test(deep_solutions_win) :-
    forall(member(Make, [guards_state, gate_state]),
           ( call(Make, State),
             solve(State, Actions),
             replay(State, Actions, Final),
             state_status(Final, won) )).

test(solution_fits_the_turn_limit) :-
    forall(puzzle(_, State),
           ( solve(State, Actions),
             length(Actions, Length),
             state_limit(State, Limit),
             Length =< Limit )).

test(exit_next_door, true(Actions == [step(right)])) :-
    new_state(0-4, 0-5, [], [], 5, State),
    solve(State, Actions).

%   A busca parte de qualquer estado em andamento, não só do inicial.
test(solves_from_the_middle_of_a_game, true(Length == 3)) :-
    puzzle(1, State0),
    move(State0, push(right), State),
    solve(State, Actions),
    length(Actions, Length).

%   A sombra entra na busca sozinha, por fazer parte do estado: aqui o
%   caminho direto até a saída (dois passos à direita) afasta a sombra, e a
%   solução vence sem contato.
test(solves_a_game_with_a_shadow) :-
    new_state(2-0, 2-2, [], [], 5, State0),
    set_shadow(State0, shadow(2-5), State),
    solve(State, Actions),
    length(Actions, 2),
    replay(State, Actions, Final),
    state_status(Final, won).

:- end_tests(solve).


:- begin_tests(no_solution).

%   Sem solução, a busca FALHA em tempo finito (não entra em ciclo).
test(walled_off, fail) :-
    walled_off(12, State),
    solve(State, _).

test(walled_off_with_many_turns, fail) :-
    walled_off(40, State),
    solve(State, _).

%   A saída está a 10 passos: 9 turnos não bastam, 10 bastam.
test(not_enough_turns, fail) :-
    new_state(5-0, 0-5, [], [], 9, State),
    solve(State, _).

test(just_enough_turns, true(Length == 10)) :-
    new_state(5-0, 0-5, [], [], 10, State),
    solve(State, Actions),
    length(Actions, Length).

%   Partida encerrada não tem solução a procurar.
test(game_already_won, fail) :-
    new_state(0-4, 0-5, [], [], 5, State0),
    move(State0, step(right), Won),
    solve(Won, _).

test(game_already_lost, fail) :-
    new_state(5-0, 0-5, [], [], 1, State0),
    move(State0, wait, Lost),
    solve(Lost, _).

:- end_tests(no_solution).
