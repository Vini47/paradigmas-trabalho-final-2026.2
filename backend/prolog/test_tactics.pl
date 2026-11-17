/*  test_tactics.pl: Testes das mecânicas táticas (tactics.pl).

    Para rodar:
        $ swipl -g run_tests -t halt backend/prolog/test_tactics.pl
*/
:- use_module(state).
:- use_module(engine).
:- use_module(tactics).
:- use_module(library(plunit)).
:- use_module(library(lists)).

%   board(+Walls, +Archers, -State): cavaleiro em 5-5, saída em 5-0.
board(Walls, Archers, State) :-
    new_state(5-5, 5-0, Walls, Archers, 20, State).

%   reflecting(+State0, -State): o mesmo estado com muralhas que refletem.
reflecting(State0, State) :-
    set_decrees(State0, [wall-reflect, push-single], State).

%   threatened_cells(+State, -Cells): casas ameaçadas, sem repetição.
threatened_cells(State, Cells) :-
    findall(Pos, threatened(State, Pos), Positions),
    sort(Positions, Cells).

:- begin_tests(arrows).

test(no_archers_no_threat, true(Cells == [])) :-
    board([], [], State),
    threatened_cells(State, Cells).

test(arrow_flies_to_the_border,
     true(Cells == [0-1, 0-2, 0-3, 0-4, 0-5])) :-
    board([], [archer(0-0, right)], State),
    threatened_cells(State, Cells).

test(archer_cell_is_not_threatened, fail) :-
    board([], [archer(0-0, right)], State),
    threatened(State, 0-0).

test(arrow_flies_down, true(Cells == [1-2, 2-2, 3-2, 4-2, 5-2])) :-
    board([], [archer(0-2, down)], State),
    threatened_cells(State, Cells).

test(wall_blocks_the_arrow, true(Cells == [0-1, 0-2])) :-
    board([wall(0-3, down)], [archer(0-0, right)], State),
    threatened_cells(State, Cells).

test(adjacent_wall_blocks_everything, true(Cells == [])) :-
    board([wall(0-1, down)], [archer(0-0, right)], State),
    threatened_cells(State, Cells).

test(archer_stops_the_arrow,
     true(Cells == [0-1, 0-2, 1-3, 2-3, 3-3, 4-3, 5-3])) :-
    board([], [archer(0-0, right), archer(0-3, down)], State),
    threatened_cells(State, Cells).

%   A flecha vira à direita (sentido horário) na casa antes da muralha.
test(reflect_turns_clockwise,
     true(Cells == [0-1, 0-2, 1-2, 2-2, 3-2, 4-2, 5-2])) :-
    board([wall(0-3, down)], [archer(0-0, right)], State0),
    reflecting(State0, State),
    threatened_cells(State, Cells).

%   Quatro muralhas ao redor do arqueiro: a flecha giraria para sempre.
test(reflect_cycle_terminates, true(Cells == [])) :-
    board([wall(2-3, up), wall(3-2, up), wall(2-1, up), wall(1-2, up)],
          [archer(2-2, right)], State0),
    reflecting(State0, State),
    threatened_cells(State, Cells).

:- end_tests(arrows).

:- begin_tests(outcome_with_arrows).

test(stepping_into_the_line_loses, true(Status == lost)) :-
    new_state(1-4, 5-0, [], [archer(0-0, right)], 20, State0),
    move(State0, step(up), State),
    state_status(State, Status).

test(waiting_out_of_line_is_safe, true(Status == playing)) :-
    new_state(3-3, 5-0, [], [archer(0-0, right)], 20, State0),
    move(State0, wait, State),
    state_status(State, Status).

%   Casa ameaçada vence a saída: a derrota é checada antes da vitória.
test(threatened_exit_loses, true(Status == lost)) :-
    new_state(0-4, 0-5, [], [archer(0-0, right)], 20, State0),
    move(State0, step(right), State),
    state_status(State, Status).

%   A muralha se move antes das ameaças: ela já está no escudo quando o
%   cavaleiro termina o turno na linha.
test(moving_wall_becomes_a_shield, true(Status == playing)) :-
    new_state(1-4, 5-0, [wall(0-2, right)], [archer(0-0, right)], 20, State0),
    move(State0, step(up), State),
    state_status(State, Status).

:- end_tests(outcome_with_arrows).