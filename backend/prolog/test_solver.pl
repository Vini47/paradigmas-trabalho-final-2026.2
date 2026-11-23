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
:- use_module(tactics).
:- use_module(solver).
:- use_module(library(plunit)).
:- use_module(library(lists)).

%   replay(+State0, +Actions, -State): aplica as ações em sequência. Falha
%   se alguma delas for inválida.
replay(State, [], State).
replay(State0, [Action | Actions], State) :-
    move(State0, Action, State1),
    replay(State1, Actions, State).

%   replay_events(+State0, +Actions, -Events): como replay/3, mas devolve
%   todos os eventos da partida, em ordem.
replay_events(_, [], []).
replay_events(State0, [Action | Actions], Events) :-
    move(State0, Action, State1, Events1),
    replay_events(State1, Actions, Events2),
    append(Events1, Events2, Events).

%   wins_without(+Kind, +State): dá para vencer State sem nunca usar uma
%   ação do tipo Kind (rewrite, push...). É o winnable/1 do solver.pl com
%   um filtro, usado só para provar que um puzzle EXIGE uma mecânica. O
%   tabling evita refazer estados repetidos, como no solver.
:- table wins_without/2.
wins_without(_Kind, State) :-
    state_status(State, won).
wins_without(Kind, State) :-
    move(State, Action, Next),
    \+ functor(Action, Kind, _),
    wins_without(Kind, Next).

%   Uma linha inteira de muralhas é uma barreira fixa: o cavaleiro, na
%   linha 5, nunca alcança a saída, na linha 0.
walled_off(Limit, State) :-
    findall(wall(2-Col, right), between(0, 5, Col), Row),
    new_state(5-0, 0-0, Row, [], Limit, State).


:- begin_tests(solve).

%   A solução de cada puzzle, reaplicada, vence a partida.
test(solutions_win) :-
    forall(puzzle(_, State),
           ( solve(State, Actions),
             replay(State, Actions, Final),
             state_status(Final, won) )).

%   A busca iterativa devolve a solução MAIS CURTA.
test(courtyard_takes_5, true(Length == 5)) :-
    puzzle(1, State),
    solve(State, Actions),
    length(Actions, Length).

%   O caminho direto teria 10 passos; as muralhas obrigam a gastar 13.
test(guards_take_13, true(Length == 13)) :-
    puzzle(2, State),
    solve(State, Actions),
    length(Actions, Length).

test(gate_takes_10, true(Length == 10)) :-
    puzzle(3, State),
    solve(State, Actions),
    length(Actions, Length).

%   No portão, é preciso esperar a brecha chegar.
test(gate_needs_waiting) :-
    puzzle(3, State),
    solve(State, Actions),
    memberchk(wait, Actions).

test(mirror_takes_11, true(Length == 11)) :-
    puzzle(4, State),
    solve(State, Actions),
    length(Actions, Length).

%   No espelho, a flecha refletida elimina o arqueiro que guarda a saída.
test(mirror_reflects_an_arrow_onto_the_guard) :-
    puzzle(4, State),
    once(threatened(State, 0-5)),
    solve(State, Actions),
    memberchk(rewrite(wall-reflect), Actions),
    replay_events(State, Actions, Events),
    memberchk(archer_removed(0-1), Events).

test(mirror_needs_a_rewrite, fail) :-
    puzzle(4, State),
    wins_without(rewrite, State).

test(shield_takes_12, true(Length == 12)) :-
    puzzle(5, State),
    solve(State, Actions),
    length(Actions, Length).

%   No escudo, o arqueiro empurrado para a linha 0 protege a saída.
test(shield_pushes_the_archer_in_front_of_the_exit) :-
    puzzle(5, State),
    once(threatened(State, 0-5)),
    solve(State, Actions),
    memberchk(push(up), Actions),
    replay(State, Actions, Final),
    state_archers(Final, Archers),
    memberchk(archer(0-2, up), Archers).

test(shield_needs_a_push, fail) :-
    puzzle(5, State),
    wins_without(push, State).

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
test(solves_from_the_middle_of_a_game, true(Length == 4)) :-
    puzzle(1, State0),
    move(State0, step(right), State),
    solve(State, Actions),
    length(Actions, Length).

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


:- begin_tests(count_solutions).

test(exit_next_door, true(Count == 1)) :-
    new_state(0-4, 0-5, [], [], 5, State),
    count_solutions(State, 1, Count).

test(zero_moves_count_nothing, true(Count == 0)) :-
    new_state(0-4, 0-5, [], [], 5, State),
    count_solutions(State, 0, Count).

%   Duas casas em linha reta: só "direita, direita" chega em 2 jogadas.
test(straight_line_is_unique, true(Count == 1)) :-
    new_state(0-3, 0-5, [], [], 5, State),
    count_solutions(State, 2, Count).

%   Na diagonal, a ordem dos passos muda a sequência: duas soluções.
test(diagonal_has_two_orders, true(Count == 2)) :-
    new_state(1-4, 0-5, [], [], 5, State),
    count_solutions(State, 2, Count).

%   Toda sequência termina na vitória: nada é contado depois dela. Com 3
%   jogadas, valem "direita" e as 15 sequências de 2 ou 3 jogadas que só
%   entram na saída na última (o tabuleiro está vazio, então esperar e
%   reescrever um decreto também são jogadas).
test(sequences_stop_at_the_win, true(Count == 16)) :-
    new_state(0-4, 0-5, [], [], 5, State),
    count_solutions(State, 3, Count).

%   A contagem concorda com solve/2: nenhuma solução abaixo do tamanho
%   mínimo, pelo menos uma no tamanho mínimo.
test(agrees_with_solve) :-
    forall(puzzle(_, State),
           ( solve(State, Actions),
             length(Actions, Length),
             Shorter is Length - 1,
             count_solutions(State, Shorter, 0),
             count_solutions(State, Length, Count),
             Count > 0 )).

%   O pátio tem um único caminho de 5 jogadas.
test(courtyard_has_one_shortest_solution, true(Count == 1)) :-
    puzzle(1, State),
    count_solutions(State, 5, Count).

%   Pedir mais jogadas do que restam não muda nada: o limite da partida vale.
test(turn_limit_caps_the_length) :-
    new_state(1-4, 0-5, [], [], 3, State),
    count_solutions(State, 3, Count),
    count_solutions(State, 50, Count).

test(walled_off_has_none, true(Count == 0)) :-
    walled_off(12, State),
    count_solutions(State, 12, Count).

test(finished_game_has_none, true(Count == 0)) :-
    new_state(0-4, 0-5, [], [], 5, State0),
    move(State0, step(right), Won),
    count_solutions(Won, 5, Count).

test(negative_length_is_an_error, error(type_error(nonneg, -1))) :-
    puzzle(1, State),
    count_solutions(State, -1, _).

:- end_tests(count_solutions).
