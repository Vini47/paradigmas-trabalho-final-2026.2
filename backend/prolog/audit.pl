:- module(audit, [audit/0]).

:- use_module(state).
:- use_module(solver).
:- use_module(analysis).

audit :-
    forall(puzzle(Id, Name, State), audit_phase(Id, Name, State)).

audit_phase(Id, Name, State) :-
    (   solve(State, Actions)
    ->  length(Actions, Length),
        count_solutions(State, 2, Count),
        findall(Kind, requires(State, Kind), Required),
        format('~d. ~w: ~d turnos, ~d solucao(oes) minimas, exige ~w~n',
               [Id, Name, Length, Count, Required])
    ;   format('~d. ~w: sem solucao~n', [Id, Name])
    ).
