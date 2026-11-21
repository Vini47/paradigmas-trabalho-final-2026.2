/*  analysis.pl: Analisa a dificuldade estrutural dos puzzles usando o motor.

    count_solutions/3 conta os planos vencedores de tamanho mínimo, até um
    limite. requires/2 identifica famílias de ações indispensáveis; a forma
    requires/3 também devolve um plano mínimo que serve de testemunho.

    As regras de transição continuam exclusivamente em engine.pl. Este
    módulo só restringe e enumera as relações existentes.
*/
:- module(analysis,
          [ count_solutions/3,      % +State, +Max, -Count
            requires/2,             % +State, ?Kind
            requires/3,             % +State, ?Kind, -WitnessPlan
            action_kind/2           % ?Action, ?Kind
          ]).

:- use_module(library(solution_sequences)).
:- use_module(state).
:- use_module(engine).
:- use_module(solver).

action_kind(step(_), step).
action_kind(wait, wait).
action_kind(push(_), push).
action_kind(rewrite(_), rewrite).

:- table can_win/2.

can_win(State, _Disabled) :-
    state_status(State, won).
can_win(State, Disabled) :-
    move(State, Action, Next),
    action_kind(Action, Kind),
    \+ memberchk(Kind, Disabled),
    rebase(Next, Rebased),
    can_win(Rebased, Disabled).

count_solutions(State, Max, Count) :-
    must_be(nonneg, Max),
    (   Max =:= 0
    ->  Count = 0
    ;   solve(State, Actions)
    ->  length(Actions, Length),
        with_turns_left(State, Length, ShortGame),
        aggregate_all(count, limit(Max, winning_plan(ShortGame)), Count)
    ;   Count = 0
    ).

winning_plan(State) :-
    state_status(State, won).
winning_plan(State) :-
    move(State, _Action, Next),
    rebase(Next, Rebased),
    can_win(Rebased, []),
    winning_plan(Rebased).

requires(State, Kind) :-
    member(Kind, [step, wait, push, rewrite]),
    solve(State, _),
    turns_left(State, Turns),
    with_turns_left(State, Turns, Game),
    \+ can_win(Game, [Kind]).

requires(State, Kind, WitnessPlan) :-
    requires(State, Kind),
    solve(State, WitnessPlan),
    member(Action, WitnessPlan),
    action_kind(Action, Kind).
