/*  tactics.pl: Mecânicas táticas (arqueiros, ameaças, empurrão, decretos).

    ARQUEIROS E FLECHAS
    -------------------
    Um arqueiro atira em linha reta, na sua direção, e a flecha percorre
    casas até encontrar algo que a pare:

      - a borda do tabuleiro;
      - outro arqueiro;
      - uma muralha. O que acontece depende do decreto das muralhas:
          block   a flecha para na casa antes da muralha (escudo);
          reflect a flecha gira 90 graus no sentido horário nessa casa e
                  continua.

    Toda casa percorrida está AMEAÇADA, inclusive a do cavaleiro e a da
    saída. A casa do próprio arqueiro não é ameaçada.

    A busca da flecha é uma relação sobre o estado, sem contadores
    mutáveis: arrow_trace/4 descreve o trajeto e threatened/2 o consulta.
*/
:- module(tactics,
          [ threatened/2,       % +State, ?Pos
            apply_push/4,       % +Dir, +State0, -State, -Events
            apply_rewrite/4     % +Decree, +State0, -State, -Events
          ]).
:- use_module(library(lists)).
:- use_module(state).

/* =========================================================================
   1. FLECHAS E AMEAÇAS
   ========================================================================= */

%   Teto de casas que uma flecha percorre (inclui as viradas de reflexão).
%   Garante que paredes dispostas em ciclo não prendam a busca.
max_arrow_steps(36).

clockwise(up, right).
clockwise(right, down).
clockwise(down, left).
clockwise(left, up).

%!  threatened(+State, ?Pos) is nondet.
%
%   Pos está na linha de tiro de algum arqueiro em State. Com Pos livre,
%   enumera as casas ameaçadas (pode repetir casas).
threatened(State, Pos) :-
    state_archers(State, Archers),
    member(Archer, Archers),
    arrow_trace(State, Archer, Cells, _Killed),
    member(Pos, Cells).

%!  arrow_trace(+State, +Archer, -Cells, -Killed) is det.
%
%   Cells são as casas percorridas pela flecha de Archer, na ordem.
%   Killed são os arqueiros atingidos por uma flecha REFLETIDA (a flecha
%   direta apenas para neles).
arrow_trace(State, archer(From, Dir), Cells, Killed) :-
    state_walls(State, Walls),
    state_archers(State, Archers),
    state_decrees(State, Decrees),
    memberchk(wall-Effect, Decrees),
    max_arrow_steps(Max),
    fly(From, Dir, false, Max, arrow(Effect, Walls, Archers, From), Cells, Killed).

%!  fly(+Pos, +Dir, +Reflected, +Steps, +Ctx, -Cells, -Killed) is det.
%
%   A flecha está em Pos, indo para Dir. Reflected diz se já foi refletida
%   alguma vez; Steps é o que resta do teto de casas.
fly(_, _, _, 0, _, [], []) :- !.
fly(Pos, Dir, Reflected, Steps, Ctx, Cells, Killed) :-
    Steps1 is Steps - 1,
    Ctx = arrow(Effect, Walls, Archers, Shooter),
    next_pos(Pos, Dir, Next),
    (   \+ in_bounds(Next)
    ->  Cells = [], Killed = []
    ;   memberchk(wall(Next, _), Walls)
    ->  (   Effect == reflect
        ->  clockwise(Dir, NewDir),
            fly(Pos, NewDir, true, Steps1, Ctx, Cells, Killed)
        ;   Cells = [], Killed = []
        )
    ;   memberchk(archer(Next, _), Archers)
    ->  Cells = [],
        (   Reflected == true, Next \== Shooter
        ->  Killed = [Next]
        ;   Killed = []
        )
    ;   Cells = [Next | Cells1],
        fly(Next, Dir, Reflected, Steps1, Ctx, Cells1, Killed)
    ).

/* =========================================================================
   2. EMPURRÃO E DECRETOS (provisórios até os próximos commits)
   ========================================================================= */

%!  apply_push(+Dir, +State0, -State, -Events) is semidet.
apply_push(_Dir, _State0, _State, _Events) :-
    fail.

%!  apply_rewrite(+Decree, +State0, -State, -Events) is semidet.
apply_rewrite(_Decree, _State0, _State, _Events) :-
    fail.
