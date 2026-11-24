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

:- begin_tests(crossfire).

test(reflected_arrow_kills_another_archer,
     true((Events == [archer_removed(3-2)],
           Archers == [archer(0-0, right)]))) :-
    board([wall(0-3, down)], [archer(0-0, right), archer(3-2, left)], State0),
    reflecting(State0, State1),
    resolve_crossfire(State1, State, Events),
    state_archers(State, Archers).

%   Com o decreto block, a mesma disposição não mata ninguém.
test(blocked_arrow_kills_nobody, true(Events == [])) :-
    board([wall(0-3, down)], [archer(0-0, right), archer(3-2, left)], State0),
    resolve_crossfire(State0, _State, Events).

%   Flecha direta (sem reflexão) só para no outro arqueiro.
test(direct_arrow_kills_nobody, true(Events == [])) :-
    board([], [archer(0-0, right), archer(0-3, down)], State),
    resolve_crossfire(State, _, Events).

%   A flecha refletida volta ao próprio arqueiro e não o elimina.
test(own_arrow_is_harmless,
     true((Events == [], Cells == [2-3, 3-2, 3-3]))) :-
    board([wall(2-4, up), wall(4-3, up), wall(3-1, up)],
          [archer(2-2, right)], State0),
    reflecting(State0, State),
    resolve_crossfire(State, _, Events),
    threatened_cells(State, Cells).

:- end_tests(crossfire).

:- begin_tests(arrow_event).

test(path_ends_at_the_target,
     true(Event == arrow_fired(0-0, [0-1, 0-2, 0-3]))) :-
    board([], [archer(0-0, right)], State),
    arrow_event(State, 0-3, Event).

test(safe_cell_has_no_event, fail) :-
    board([], [archer(0-0, right)], State),
    arrow_event(State, 1-1, _).

:- end_tests(arrow_event).

:- begin_tests(rewrite).

test(changes_only_that_decree) :-
    board([], [], State0),
    apply_rewrite(wall-reflect, State0, State, Events),
    state_decrees(State, [wall-reflect, push-single]),
    Events == [decree_rewritten(wall-reflect)].

test(rewrites_the_push_range, true(Decrees == [wall-block, push-double])) :-
    board([], [], State0),
    apply_rewrite(push-double, State0, State, _),
    state_decrees(State, Decrees).

test(same_decree_is_rejected, fail) :-
    board([], [], State),
    apply_rewrite(wall-block, State, _, _).

test(can_rewrite_back, true(Decrees == [wall-block, push-single])) :-
    board([], [], State0),
    apply_rewrite(wall-reflect, State0, State1, _),
    apply_rewrite(wall-block, State1, State, _),
    state_decrees(State, Decrees).

%   Reescrever muda a trajetória das flechas.
test(rewriting_changes_the_threats) :-
    board([wall(0-3, down)], [archer(0-0, right)], State0),
    threatened_cells(State0, Before),
    Before == [0-1, 0-2],
    apply_rewrite(wall-reflect, State0, State, _),
    threatened_cells(State, After),
    After == [0-1, 0-2, 1-2, 2-2, 3-2, 4-2, 5-2].

%   Reescrever gasta o turno: as muralhas andam depois.
test(rewriting_spends_the_turn) :-
    new_state(5-5, 5-0, [wall(2-2, right)], [], 20, State0),
    move(State0, rewrite(wall-reflect), State, Events),
    Events == [decree_rewritten(wall-reflect), wall_moved(2-2, 2-3)],
    state_turn(State, 1).

test(unknown_decree_is_rejected, fail) :-
    board([], [], State),
    move(State, rewrite(wall-explode), _).

:- end_tests(rewrite).

%   push_board(+Knight, +Exit, +Walls, +Archers, -State)
push_board(Knight, Exit, Walls, Archers, State) :-
    new_state(Knight, Exit, Walls, Archers, 20, State).

double_push(State0, State) :-
    apply_rewrite(push-double, State0, State, _).

:- begin_tests(push).

test(moves_one_cell_and_keeps_direction) :-
    push_board(3-3, 5-0, [], [archer(3-4, down)], State0),
    apply_push(right, State0, State, Events),
    Events == [archer_pushed(3-4, 3-5)],
    state_archers(State, [archer(3-5, down)]),
    state_knight(State, 3-3).

test(no_archer_to_push, fail) :-
    push_board(3-3, 5-0, [], [archer(3-4, down)], State),
    apply_push(up, State, _, _).

test(wall_behind_kills_the_archer) :-
    push_board(3-3, 5-0, [wall(3-5, up)], [archer(3-4, down)], State0),
    apply_push(right, State0, State, Events),
    Events == [archer_removed(3-4)],
    state_archers(State, []).

test(another_archer_behind_kills_it) :-
    push_board(3-3, 5-0, [], [archer(3-4, down), archer(3-5, left)], State0),
    apply_push(right, State0, State, Events),
    Events == [archer_removed(3-4)],
    state_archers(State, [archer(3-5, left)]).

test(border_stops_the_archer_but_push_is_useless, fail) :-
    push_board(3-4, 5-0, [], [archer(3-5, down)], State),
    apply_push(right, State, _, _).

test(exit_blocks_the_archer, fail) :-
    push_board(3-3, 3-5, [], [archer(3-4, down)], State),
    apply_push(right, State, _, _).

test(double_push_moves_two_cells) :-
    push_board(3-0, 5-5, [], [archer(3-1, down)], State0),
    double_push(State0, State1),
    apply_push(right, State1, State, Events),
    Events == [archer_pushed(3-1, 3-3)],
    state_archers(State, [archer(3-3, down)]).

test(double_push_against_a_wall_on_the_second_cell) :-
    push_board(3-0, 5-5, [wall(3-3, up)], [archer(3-1, down)], State0),
    double_push(State0, State1),
    apply_push(right, State1, State, Events),
    Events == [archer_pushed(3-1, 3-2), archer_removed(3-2)],
    state_archers(State, []).

test(double_push_stops_at_the_border_after_one_cell) :-
    push_board(3-3, 5-0, [], [archer(3-4, down)], State0),
    double_push(State0, State1),
    apply_push(right, State1, _State, Events),
    Events == [archer_pushed(3-4, 3-5)].

test(push_spends_the_turn_and_walls_move) :-
    push_board(3-3, 5-0, [wall(0-1, right)], [archer(3-4, down)], State0),
    move(State0, push(right), State, Events),
    Events == [archer_pushed(3-4, 3-5), wall_moved(0-1, 0-2)],
    state_turn(State, 1).

%   O empurrão salva o cavaleiro: sem ele, o arqueiro acima o acerta.
test(push_can_remove_the_threat) :-
    push_board(4-4, 5-0, [wall(2-4, left)], [archer(3-4, down)], State0),
    move(State0, wait, Waited),
    state_status(Waited, lost),
    move(State0, push(up), State, Events),
    Events == [archer_removed(3-4), wall_moved(2-4, 2-3)],
    state_status(State, playing).

:- end_tests(push).

%   shadow_board(+ShadowPos, +Walls, +Archers, -State): um estado com a
%   sombra em ShadowPos. O cavaleiro e a saída ficam em cantos que não
%   atrapalham o espelho (move_shadow só olha a sombra, as peças e a ação).
shadow_board(ShadowPos, Walls, Archers, State) :-
    new_state(0-0, 5-5, Walls, Archers, 20, State0),
    set_shadow(State0, shadow(ShadowPos), State).

:- begin_tests(shadow).

%   Andar para cima faz a sombra ir para baixo (direção oposta).
test(mirrors_the_step_in_the_opposite_direction) :-
    shadow_board(2-2, [], [], State0),
    move_shadow(step(up), State0, State, Events),
    state_shadow(State, shadow(3-2)),
    Events == [shadow_moved(2-2, 3-2)].

test(mirror_works_sideways_too, true(Shadow == shadow(2-1))) :-
    shadow_board(2-2, [], [], State0),
    move_shadow(step(right), State0, State, _),
    state_shadow(State, Shadow).

%   A borda prende o espelho: a sombra na última linha, indo para baixo,
%   fica parada.
test(the_border_blocks_the_mirror, true(Events == [])) :-
    shadow_board(5-2, [], [], State0),
    move_shadow(step(up), State0, State, Events),
    state_shadow(State, shadow(5-2)).

%   Uma muralha na casa do espelho também para a sombra.
test(a_wall_blocks_the_mirror, true(Events == [])) :-
    shadow_board(2-2, [wall(3-2, up)], [], State0),
    move_shadow(step(up), State0, State, Events),
    state_shadow(State, shadow(2-2)).

%   Um arqueiro na casa do espelho para a sombra do mesmo jeito.
test(an_archer_blocks_the_mirror, true(Events == [])) :-
    shadow_board(2-2, [], [archer(3-2, up)], State0),
    move_shadow(step(up), State0, State, Events),
    state_shadow(State, shadow(2-2)).

%   Esperar, empurrar e reescrever não movem a sombra.
test(stays_put_on_non_step_actions) :-
    forall(member(Action, [wait, push(right), rewrite(wall-reflect)]),
           ( shadow_board(2-2, [], [], State0),
             move_shadow(Action, State0, State, Events),
             state_shadow(State, shadow(2-2)),
             Events == [] )).

%   Sem sombra, o passo não muda nada.
test(no_shadow_means_no_change, true((State == State0, Events == []))) :-
    new_state(0-0, 5-5, [], [], 20, State0),
    move_shadow(step(up), State0, State, Events).

:- end_tests(shadow).

:- begin_tests(integration).

test(loss_reports_the_arrow,
     true(Events == [ knight_moved(1-4, 0-4),
                      arrow_fired(0-0, [0-1, 0-2, 0-3, 0-4]),
                      game_lost(threatened) ])) :-
    new_state(1-4, 5-0, [], [archer(0-0, right)], 20, State),
    move(State, step(up), _, Events).

%   A muralha bate na borda e fica no lugar, refletindo a flecha para o
%   outro arqueiro, que é eliminado no mesmo turno.
test(crossfire_happens_in_the_turn,
     true((Events == [ knight_waited,
                       wall_bounced(0-3, down),
                       archer_removed(3-2) ],
           Archers == [archer(0-0, right)]))) :-
    board([wall(0-3, up)], [archer(0-0, right), archer(3-2, left)], State0),
    reflecting(State0, State1),
    move(State1, wait, State, Events),
    state_archers(State, Archers).

test(all_tactical_actions_are_enumerated) :-
    new_state(3-3, 0-5, [], [archer(3-4, down)], 20, State),
    findall(Action, move(State, Action, _), Actions),
    sort(Actions, Sorted),
    sort([ wait, step(up), step(down), step(left), push(right),
           rewrite(wall-reflect), rewrite(push-double) ], Expected),
    Sorted == Expected.

:- end_tests(integration).