:- encoding(utf8).

/*  audit.pl: Relatório das fases de state.pl.

    Para cada fase de puzzle/3, mostra o tamanho da solução mínima, se essa
    solução é única e quais tipos de ação ela não pode dispensar (veja
    analysis.pl). Serve para conferir, ao criar ou mudar uma fase, que ela
    exige o que o nome promete.

    COMO RODAR
    ----------
        $ swipl -g "audit:audit" -t halt backend/prolog/audit.pl
*/
:- module(audit, [audit/0]).

:- use_module(state).
:- use_module(solver).
:- use_module(analysis).

%!  audit is det.
%
%   Escreve uma linha por fase, na ordem dos Ids.
audit :-
    forall(puzzle(Id, Name, State), audit_phase(Id, Name, State)).

audit_phase(Id, Name, State) :-
    (   solve(State, Actions)
    ->  length(Actions, Length),
        count_solutions(State, 2, Count),
        uniqueness(Count, Uniqueness),
        findall(Kind, requires(State, Kind), Required),
        format('~d. ~w: ~d turnos, ~w, exige ~w~n',
               [Id, Name, Length, Uniqueness, Required])
    ;   format('~d. ~w: sem solução~n', [Id, Name])
    ).

%   count_solutions/3 conta no máximo 2: basta para saber se é única.
uniqueness(1, 'solução mínima única').
uniqueness(2, 'mais de uma solução mínima').
