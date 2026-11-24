:- use_module(state).
:- use_module(engine).
:- use_module(solver).
:- use_module(analysis).

:- begin_tests(count_solutions).

test(one_minimal_solution, true(Count == 1)) :-
    new_state(0-4, 0-5, [], [], 5, State),
    count_solutions(State, 10, Count).

test(two_minimal_routes, true(Count == 2)) :-
    new_state(5-0, 4-1, [], [], 6, State),
    count_solutions(State, 10, Count).

test(count_is_capped, true(Count == 1)) :-
    new_state(5-0, 4-1, [], [], 6, State),
    count_solutions(State, 1, Count).

test(zero_cap, true(Count == 0)) :-
    new_state(0-4, 0-5, [], [], 5, State),
    count_solutions(State, 0, Count).

test(no_solution_counts_zero, true(Count == 0)) :-
    findall(wall(2-Col, right), between(0, 5, Col), Walls),
    new_state(5-0, 0-0, Walls, [], 12, State),
    count_solutions(State, 5, Count).

test(finished_game_counts_zero, true(Count == 0)) :-
    new_state(0-4, 0-5, [], [], 5, State0),
    move(State0, step(right), Won),
    count_solutions(Won, 5, Count).

test(negative_cap_is_rejected, [throws(error(type_error(nonneg, -1), _))]) :-
    new_state(0-4, 0-5, [], [], 5, State),
    count_solutions(State, -1, _).

:- end_tests(count_solutions).

:- begin_tests(requires).

shield_puzzle(State) :-
    new_state(0-4, 0-5, [wall(2-3, right)], [archer(5-5, up)], 5, State).

test(required_action_family, true(Kinds == [step])) :-
    shield_puzzle(State),
    findall(Kind, requires(State, Kind), Kinds).

test(required_family_has_witness_plan) :-
    shield_puzzle(State),
    once(requires(State, step, Actions)),
    member(Action, Actions),
    action_kind(Action, step).

test(one_witness_plan_per_kind, true(Length == 1)) :-
    puzzle(1, _Name, State),
    findall(Plan, requires(State, step, Plan), Plans),
    length(Plans, Length).

%   "Indispensável" é relativo aos turnos restantes: com folga, a fase 1
%   tem um caminho mais longo que dispensa o empurrão.
test(required_kinds_depend_on_turns_left, true(Kinds == [step])) :-
    puzzle(1, _Name, State0),
    set_limit(State0, 8, State),
    findall(Kind, requires(State, Kind), Kinds).

test(waiting_is_not_indispensable, fail) :-
    shield_puzzle(State),
    requires(State, wait).

test(rewriting_is_not_indispensable, fail) :-
    shield_puzzle(State),
    requires(State, rewrite).

test(no_required_family_without_a_solution, fail) :-
    findall(wall(2-Col, right), between(0, 5, Col), Walls),
    new_state(5-0, 0-0, Walls, [], 12, State),
    requires(State, _).

:- end_tests(requires).

:- begin_tests(phases).

test(six_named_phases,
     true(Names == ['O Empurrão Decisivo', 'O Decreto da Torre', 'O Corredor Espelhado',
               'O Espelho da Muralha', 'O Escudo Empurrado', 'A Sombra'])) :-
    findall(Name, puzzle(_, Name, _), Names).

test(each_phase_has_one_minimal_solution) :-
    forall(puzzle(_Id, _Name, State),
           ( solve(State, Actions),
             length(Actions, Length),
             count_solutions(State, 2, 1),
             state_limit(State, Length) )).

test(first_phase_requires_push) :-
    puzzle(1, _Name, State),
    once(requires(State, push, Actions)),
    once((member(Action, Actions), action_kind(Action, push))).

test(tower_phase_requires_rewrite_and_push) :-
    puzzle(2, _Name, State),
    once(requires(State, rewrite, RewritePlan)),
    once(requires(State, push, PushPlan)),
    once((member(Rewrite, RewritePlan), action_kind(Rewrite, rewrite))),
    once((member(Push, PushPlan), action_kind(Push, push))).

test(third_phase_requires_push) :-
    puzzle(3, _Name, State),
    once(requires(State, push, Actions)),
    once((member(Action, Actions), action_kind(Action, push))).

%   No espelho, a reflexão elimina um arqueiro; empurrar não é preciso.
test(mirror_phase_requires_rewrite_only, true(Kinds == [step, rewrite])) :-
    puzzle(4, _Name, State),
    findall(Kind, requires(State, Kind), Kinds),
    solve(State, Actions),
    memberchk(rewrite(wall-reflect), Actions).

test(shield_phase_requires_push, true(Kinds == [step, push])) :-
    puzzle(5, _Name, State),
    findall(Kind, requires(State, Kind), Kinds).

%   Na fase da sombra só se anda: o desafio é a ordem dos passos, que desvia
%   da sombra e a prende na borda. Nenhum outro tipo de ação é indispensável.
test(shadow_phase_requires_only_steps, true(Kinds == [step])) :-
    puzzle(6, _Name, State),
    findall(Kind, requires(State, Kind), Kinds).

:- end_tests(phases).
