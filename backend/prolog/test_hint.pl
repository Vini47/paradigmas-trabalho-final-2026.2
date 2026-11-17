:- encoding(utf8).
/*  test_hint.pl: Testes das dicas (hint.pl).

    Para rodar:
        $ swipl -g run_tests -t halt backend/prolog/test_hint.pl
*/
:- use_module(state).
:- use_module(engine).
:- use_module(solver).
:- use_module(hint).
:- use_module(library(plunit)).
:- use_module(library(lists)).

%   O arqueiro atira pela coluna 5. A muralha só chega lá no turno 2:
%   andar já para a saída é derrota, então é preciso esperar.
shield_puzzle(State) :-
    new_state(0-4, 0-5, [wall(2-3, right)], [archer(5-5, up)], 5, State).

%   follow_hints(+State0, -Final): segue as dicas até a partida acabar.
follow_hints(State, State) :-
    state_status(State, Status),
    Status \== playing,
    !.
follow_hints(State0, Final) :-
    hint(State0, Action-_),
    move(State0, Action, State1),
    follow_hints(State1, Final).

:- begin_tests(hint).

test(hint_is_the_first_step_of_the_solution) :-
    shield_puzzle(State),
    solve(State, [Action | _]),
    hint(State, Action-_).

test(waiting_is_explained_by_the_threat, true(Action == wait)) :-
    shield_puzzle(State),
    hint(State, Action-Reason),
    once(sub_string(Reason, _, _, _, "ameaçada")),
    once(sub_string(Reason, _, _, _, "a direita")).

test(following_the_hints_wins, true(Status == won)) :-
    shield_puzzle(State0),
    follow_hints(State0, State),
    state_status(State, Status).

test(simple_step_hint, true(Action == step(right))) :-
    new_state(0-4, 0-5, [], [], 5, State),
    hint(State, Action-Reason),
    string(Reason),
    once(sub_string(Reason, _, _, _, "a direita")).

test(hint_dict_is_ready_for_json) :-
    shield_puzzle(State),
    hint_dict(State, Dict),
    get_dict(action, Dict, ActionDict),
    action_dict(Back, ActionDict),
    Back == wait,
    get_dict(reason, Dict, Reason),
    string(Reason).

test(no_hint_when_the_game_is_over, fail) :-
    new_state(0-4, 0-5, [], [], 5, State0),
    move(State0, step(right), Won),
    hint(Won, _).

test(no_hint_without_a_solution, fail) :-
    findall(wall(2-Col, right), between(0, 5, Col), Row),
    new_state(5-0, 0-0, Row, [], 12, State),
    hint(State, _).

:- end_tests(hint).
