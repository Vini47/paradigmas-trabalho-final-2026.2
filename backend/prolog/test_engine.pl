/*  test_engine.pl: Testes do motor de turnos (engine.pl).

    Para rodar:
        $ swipl -g run_tests -t halt backend/prolog/test_engine.pl

    Cada teste monta um tabuleiro pequeno com new_state/6, faz uma jogada
    com move/3 e confere o estado resultante. As regras táticas (flechas,
    empurrão, decretos) são testadas junto com o tactics.pl.
*/

:- use_module(state).
:- use_module(engine).
:- use_module(library(plunit)).
:- use_module(library(lists)).

%   empty_board(+Knight, -State): só o cavaleiro, saída longe, 20 turnos.
empty_board(Knight, State) :-
    new_state(Knight, 0-5, [], [], 20, State).

%   wait_turns(+N, +State0, -State): espera N turnos seguidos.
wait_turns(0, State, State) :- !.
wait_turns(N, State0, State) :-
    move(State0, wait, State1),
    N1 is N - 1,
    wait_turns(N1, State1, State).


:- begin_tests(step).

test(moves_one_cell_in_each_direction) :-
    empty_board(3-3, State0),
    forall(member(Dir-Expected, [up-(2-3), down-(4-3), left-(3-2), right-(3-4)]),
           ( move(State0, step(Dir), State),
             state_knight(State, Expected) )).

test(cannot_leave_the_board_upwards, fail) :-
    empty_board(0-0, State),
    move(State, step(up), _).

test(cannot_leave_the_board_sideways, fail) :-
    empty_board(0-0, State),
    move(State, step(left), _).

test(cannot_enter_a_wall, fail) :-
    new_state(3-3, 0-5, [wall(3-4, up)], [], 20, State),
    move(State, step(right), _).

%   Vale a posição da muralha no INÍCIO do turno: mesmo que ela vá sair da
%   casa, o cavaleiro não pode entrar nela.
test(cannot_enter_a_wall_that_is_leaving, fail) :-
    new_state(3-3, 0-5, [wall(3-4, right)], [], 20, State),
    move(State, step(right), _).

test(cannot_enter_an_archer, fail) :-
    new_state(3-3, 0-5, [], [archer(2-3, down)], 20, State),
    move(State, step(up), _).

test(step_advances_the_turn, true(Turn == 1)) :-
    empty_board(3-3, State0),
    move(State0, step(up), State),
    state_turn(State, Turn).

:- end_tests(step).


:- begin_tests(wait).

test(knight_stays_and_turn_advances) :-
    empty_board(3-3, State0),
    move(State0, wait, State),
    state_knight(State, 3-3),
    state_turn(State, 1),
    state_status(State, playing).

:- end_tests(wait).


:- begin_tests(walls).

test(moves_one_cell_per_turn, true(Walls == [wall(2-3, right)])) :-
    new_state(5-0, 0-5, [wall(2-2, right)], [], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls).

test(moves_vertically_too, true(Walls == [wall(1-2, up)])) :-
    new_state(5-0, 0-5, [wall(2-2, up)], [], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls).

%   Na borda, a muralha inverte a direção e fica parada naquele turno.
test(bounces_at_the_border, true(Walls == [wall(2-5, left)])) :-
    new_state(5-0, 0-0, [wall(2-5, right)], [], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls).

%   No turno seguinte ela volta a andar, já na direção nova.
test(walks_back_after_bouncing, true(Walls == [wall(2-4, left)])) :-
    new_state(5-0, 0-0, [wall(2-5, right)], [], 20, State0),
    wait_turns(2, State0, State),
    state_walls(State, Walls).

test(bounces_off_an_archer, true(Walls == [wall(2-2, left)])) :-
    new_state(5-0, 0-5, [wall(2-2, right)], [archer(2-3, down)], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls).

test(bounces_off_the_knight, true(Walls == [wall(3-2, left)])) :-
    new_state(3-3, 0-5, [wall(3-2, right)], [], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls).

test(bounces_off_the_exit, true(Walls == [wall(0-4, left)])) :-
    new_state(5-0, 0-5, [wall(0-4, right)], [], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls).

%   O cavaleiro anda ANTES das muralhas: se ele entra na casa para onde a
%   muralha ia, é ela quem bate nele e inverte.
test(knight_takes_the_cell_first) :-
    new_state(3-3, 0-5, [wall(2-2, right)], [], 20, State0),
    move(State0, step(up), State),
    state_knight(State, 2-3),
    state_walls(State, [wall(2-2, left)]).

%   Duas muralhas disputam a casa 2-2. A primeira da lista (2-1) entra; a
%   segunda encontra a casa ocupada e inverte.
test(first_in_order_wins_a_contested_cell,
     true(Walls == [wall(2-2, right), wall(2-3, right)])) :-
    new_state(5-0, 0-5, [wall(2-1, right), wall(2-3, left)], [], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls).

%   Duas muralhas em fila: a de trás é processada primeiro, ainda vê a da
%   frente no lugar antigo e inverte; a da frente anda normalmente.
test(follower_sees_the_old_position,
     true(Walls == [wall(2-1, left), wall(2-3, right)])) :-
    new_state(5-0, 0-5, [wall(2-1, right), wall(2-2, right)], [], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls).

%   Uma linha inteira de muralhas nunca sai do lugar: é uma barreira fixa.
test(full_row_never_moves, true(Cells == [2-0, 2-1, 2-2, 2-3, 2-4, 2-5])) :-
    findall(wall(2-Col, right), between(0, 5, Col), Row),
    new_state(5-0, 0-0, Row, [], 20, State0),
    wait_turns(5, State0, State),
    state_walls(State, Walls),
    findall(Pos, member(wall(Pos, _), Walls), Cells).

%   Depois de se moverem, as muralhas continuam em ordem canônica.
test(walls_stay_sorted) :-
    new_state(5-0, 0-0, [wall(1-3, down), wall(2-2, up)], [], 20, State0),
    move(State0, wait, State),
    state_walls(State, Walls),
    sort(Walls, Walls).

:- end_tests(walls).


%   shadow_game(+Knight, +ShadowPos, -State): cavaleiro e sombra num estado
%   limpo (saída longe, 20 turnos), para exercitar o move/3 completo.
shadow_game(Knight, ShadowPos, State) :-
    new_state(Knight, 0-5, [], [], 20, State0),
    set_shadow(State0, shadow(ShadowPos), State).

:- begin_tests(shadow).

%   Cavaleiro em 2-2 anda para a direita (2-3); a sombra em 2-4 espelha para
%   a esquerda (2-3). As duas terminam na mesma casa: derrota por contato.
test(contact_with_the_shadow_loses, true(Status == lost)) :-
    shadow_game(2-2, 2-4, State0),
    move(State0, step(right), State),
    state_status(State, Status).

%   O turno conta a ação, o espelho e a derrota, nessa ordem.
test(the_shadow_loss_is_reported,
     true(Events == [ knight_moved(2-2, 2-3),
                      shadow_moved(2-4, 2-3),
                      game_lost(caught) ])) :-
    shadow_game(2-2, 2-4, State),
    move(State, step(right), _, Events).

%   Andando na direção contrária, cavaleiro e sombra se afastam: a partida
%   continua.
test(mirroring_can_avoid_the_contact, true(Status == playing)) :-
    shadow_game(2-2, 2-4, State0),
    move(State0, step(up), State),
    state_status(State, Status).

%   A sombra segue no estado depois do turno, na nova casa.
test(the_shadow_keeps_moving, true(Shadow == shadow(3-4))) :-
    shadow_game(2-2, 2-4, State0),
    move(State0, step(up), State),
    state_shadow(State, Shadow).

:- end_tests(shadow).

:- begin_tests(outcome).

test(reaching_the_exit_wins, true(Status == won)) :-
    new_state(0-4, 0-5, [], [], 20, State0),
    move(State0, step(right), State),
    state_status(State, Status).

test(game_goes_on_otherwise, true(Status == playing)) :-
    new_state(5-0, 0-5, [], [], 20, State0),
    move(State0, step(up), State),
    state_status(State, Status).

test(turn_limit_loses, true(Status == lost)) :-
    new_state(5-0, 0-5, [], [], 2, State0),
    wait_turns(2, State0, State),
    state_status(State, Status).

%   Chegar à saída exatamente no último turno ainda é vitória.
test(exit_on_the_last_turn_wins, true(Status == won)) :-
    new_state(0-4, 0-5, [], [], 1, State0),
    move(State0, step(right), State),
    state_status(State, Status).

test(no_move_after_winning, fail) :-
    new_state(0-4, 0-5, [], [], 20, State0),
    move(State0, step(right), Won),
    move(Won, wait, _).

test(no_move_after_losing, fail) :-
    new_state(5-0, 0-5, [], [], 1, State0),
    move(State0, wait, Lost),
    move(Lost, wait, _).

:- end_tests(outcome).


:- begin_tests(legal_actions).

%   Com a ação livre, move/3 enumera exatamente as jogadas válidas.
test(open_board,
     true(Actions == [step(up), step(down), step(left), step(right), wait,
                      rewrite(wall-reflect), rewrite(push-double)])) :-
    empty_board(3-3, State),
    findall(Action, move(State, Action, _), Actions).

test(corner_with_a_wall,
     true(Actions == [step(down), wait,
                      rewrite(wall-reflect), rewrite(push-double)])) :-
    new_state(0-0, 5-5, [wall(0-1, down)], [], 20, State),
    findall(Action, move(State, Action, _), Actions).

test(no_actions_when_the_game_is_over, true(Actions == [])) :-
    new_state(0-4, 0-5, [], [], 20, State0),
    move(State0, step(right), Won),
    findall(Action, move(Won, Action, _), Actions).

:- end_tests(legal_actions).


:- begin_tests(events).

%   Os eventos saem na ordem das etapas: ação, muralhas, fim do turno.
test(action_then_walls,
     true(Events == [knight_moved(5-0, 4-0), wall_moved(2-2, 2-3)])) :-
    new_state(5-0, 0-5, [wall(2-2, right)], [], 20, State),
    move(State, step(up), _, Events).

test(wait_and_bounce,
     true(Events == [knight_waited, wall_bounced(2-5, left)])) :-
    new_state(5-0, 0-0, [wall(2-5, right)], [], 20, State),
    move(State, wait, _, Events).

%   Um evento por muralha, na ordem em que foram processadas.
test(one_event_per_wall,
     true(Events == [knight_waited, wall_moved(1-1, 1-2), wall_moved(4-4, 3-4)])) :-
    new_state(5-0, 0-5, [wall(4-4, up), wall(1-1, right)], [], 20, State),
    move(State, wait, _, Events).

test(winning_is_the_last_event,
     true(Events == [knight_moved(0-4, 0-5), game_won])) :-
    new_state(0-4, 0-5, [], [], 20, State),
    move(State, step(right), _, Events).

test(losing_by_turn_limit,
     true(Events == [knight_waited, game_lost(turn_limit)])) :-
    new_state(5-0, 0-5, [], [], 1, State),
    move(State, wait, _, Events).

:- end_tests(events).
