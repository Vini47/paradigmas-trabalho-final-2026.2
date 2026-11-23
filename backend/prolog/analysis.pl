/*  analysis.pl: Analisa a dificuldade dos puzzles usando o motor.

    A IDEIA
    -------
    count_solutions/3 conta os planos vencedores de tamanho mínimo, até um
    limite. requires/2 identifica os tipos de ação sem os quais não dá para
    vencer com os turnos que restam; a forma requires/3 também devolve um
    plano mínimo que serve de testemunho.

    "Indispensável" é sempre relativo aos turnos restantes. As fases têm
    limite igual à solução mínima, então ali requires/2 diz o que a solução
    mínima não pode dispensar. Com turnos sobrando, um caminho mais longo
    pode evitar o mesmo tipo de ação.

    As regras de transição continuam exclusivamente em engine.pl. Este
    módulo só restringe e enumera as jogadas que move/3 propõe.

    COMO TESTAR NO TERMINAL
    -----------------------
        $ swipl backend/prolog/analysis.pl
        ?- state:puzzle(1, S), count_solutions(S, 10, N).
        ?- state:puzzle(2, S), findall(K, requires(S, K), Ks).
        ?- state:puzzle(1, S), requires(S, push, Plan).
        $ swipl -g "audit:audit" -t halt backend/prolog/audit.pl  % as 3 fases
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

%!  action_kind(?Action, ?Kind) is nondet.
%
%   Kind é o tipo da ação (step, wait, push ou rewrite), sem o argumento.
action_kind(step(_), step).
action_kind(wait, wait).
action_kind(push(_), push).
action_kind(rewrite(_), rewrite).

%   Tabling pelo mesmo motivo de winnable/1 em solver.pl: caminhos
%   diferentes chegam ao mesmo estado (já renumerado por rebase/2).
:- table can_win/2.

%   can_win(+State, +Disabled): dá para vencer State com os turnos que
%   restam sem usar nenhuma ação cujo tipo esteja na lista Disabled.
can_win(State, _Disabled) :-
    state_status(State, won).
can_win(State, Disabled) :-
    move(State, Action, Next),
    action_kind(Action, Kind),
    \+ memberchk(Kind, Disabled),
    rebase(Next, Rebased),
    can_win(Rebased, Disabled).

%!  count_solutions(+State, +Max, -Count) is det.
%
%   Count é o número de planos vencedores de tamanho mínimo a partir de
%   State, contando no máximo Max. Planos que diferem em qualquer ação
%   contam separadamente. Count é 0 se não há solução ou se Max é 0.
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

%   winning_plan(+State): tem uma resposta para cada plano que vence State
%   com os turnos que restam. can_win/2 poda as jogadas que já não levam à
%   vitória.
winning_plan(State) :-
    state_status(State, won).
winning_plan(State) :-
    move(State, _Action, Next),
    rebase(Next, Rebased),
    can_win(Rebased, []),
    winning_plan(Rebased).

%!  requires(+State, ?Kind) is nondet.
%
%   State tem solução, mas nenhuma que dispense as ações do tipo Kind
%   dentro dos turnos que restam. Falha se State não tem solução.
%
%   solve/2 roda uma vez só, antes de enumerar os tipos: ele começa com
%   abolish_all_tables, e chamá-lo a cada tipo apagaria as tabelas de
%   can_win/2 já calculadas para os tipos anteriores.
requires(State, Kind) :-
    solve(State, _),
    rebase(State, Game),
    member(Kind, [step, wait, push, rewrite]),
    \+ can_win(Game, [Kind]).

%!  requires(+State, ?Kind, -WitnessPlan) is nondet.
%
%   Como requires/2, e WitnessPlan é uma solução mínima de State. Como
%   Kind é indispensável, WitnessPlan sempre contém uma ação desse tipo.
%   Há uma resposta por tipo exigido, cada uma com o mesmo plano.
requires(State, Kind, WitnessPlan) :-
    findall(K, requires(State, K), Kinds),
    Kinds \== [],
    solve(State, WitnessPlan),
    member(Kind, Kinds).
