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
          [ threatened/2,           % +State, ?Pos
            resolve_crossfire/3,    % +State0, -State, -Events
            arrow_event/3,          % +State, +Pos, -Event
            apply_push/4,       % +Dir, +State0, -State, -Events
            apply_rewrite/4,    % +Decree, +State0, -State, -Events
            move_shadow/4       % +Action, +State0, -State, -Events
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
   1b. FOGO AMIGO E EVENTO DA FLECHA
   ========================================================================= */

%!  resolve_crossfire(+State0, -State, -Events) is det.
%
%   Arqueiros atingidos por uma flecha REFLETIDA são eliminados. Os tiros
%   são simultâneos: o trajeto de cada flecha é calculado sobre State0.
%   O engine.pl chama este passo antes de decidir as ameaças, então um
%   arqueiro eliminado deixa de ameaçar.
resolve_crossfire(State0, State, Events) :-
    state_archers(State0, Archers0),
    findall(Pos,
            ( member(Archer, Archers0),
              arrow_trace(State0, Archer, _Cells, Killed),
              member(Pos, Killed) ),
            Hits0),
    sort(Hits0, Hits),
    survivors(Archers0, Hits, Archers),
    (   Hits == []
    ->  State = State0
    ;   set_archers(State0, Archers, State)
    ),
    findall(archer_removed(Pos), member(Pos, Hits), Events).

survivors([], _, []).
survivors([archer(Pos, Dir) | Rest], Hits, Survivors) :-
    (   memberchk(Pos, Hits)
    ->  Survivors = Survivors1
    ;   Survivors = [archer(Pos, Dir) | Survivors1]
    ),
    survivors(Rest, Hits, Survivors1).

%!  arrow_event(+State, +Pos, -Event) is semidet.
%
%   Event é arrow_fired(From, Path): a primeira flecha que atinge Pos e o
%   trajeto dela até Pos. Falha se Pos não está ameaçada.
arrow_event(State, Pos, arrow_fired(From, Path)) :-
    state_archers(State, Archers),
    once(( member(archer(From, Dir), Archers),
           arrow_trace(State, archer(From, Dir), Cells, _),
           path_until(Cells, Pos, Path) )).

path_until([Pos | _], Pos, [Pos]) :- !.
path_until([Cell | Cells], Pos, [Cell | Path]) :-
    path_until(Cells, Pos, Path).

/* =========================================================================
   2. EMPURRÃO E DECRETOS
   ========================================================================= */

%!  apply_push(+Dir, +State0, -State, -Events) is semidet.
%
%   O cavaleiro empurra o arqueiro da casa vizinha na direção Dir. O
%   alcance vem do decreto (single = 1 casa, double = 2). Passo a passo:
%
%     - muralha ou outro arqueiro na frente: o arqueiro é ELIMINADO;
%     - borda do tabuleiro ou casa da saída: o arqueiro PARA;
%     - caso contrário, avança uma casa.
%
%   Falha se não há arqueiro ali ou se o empurrão não muda nada (nem
%   move nem elimina). O cavaleiro não sai do lugar.
apply_push(Dir, State0, State, Events) :-
    state_knight(State0, Knight),
    next_pos(Knight, Dir, Target),
    state_archers(State0, Archers0),
    selectchk(archer(Target, ArcherDir), Archers0, Others),
    push_range(State0, Range),
    state_walls(State0, Walls),
    state_exit(State0, Exit),
    slide(Target, Dir, Range, push(Walls, Others, Exit), Final, Outcome),
    (   Outcome == removed
    ->  Archers = Others,
        moved_events(Target, Final, Moved),
        append(Moved, [archer_removed(Final)], Events)
    ;   Final \== Target,
        sort([archer(Final, ArcherDir) | Others], Archers),
        Events = [archer_pushed(Target, Final)]
    ),
    set_archers(State0, Archers, State).

push_range(State, Range) :-
    state_decrees(State, Decrees),
    memberchk(push-Kind, Decrees),
    range_cells(Kind, Range).

range_cells(single, 1).
range_cells(double, 2).

%!  slide(+Pos, +Dir, +Steps, +Ctx, -Final, -Outcome) is det.
%
%   Outcome é removed (esmagado) ou stopped (terminou onde Final está).
slide(Pos, _Dir, 0, _Ctx, Pos, stopped) :- !.
slide(Pos, Dir, Steps, Ctx, Final, Outcome) :-
    Ctx = push(Walls, Others, Exit),
    next_pos(Pos, Dir, Next),
    (   (   memberchk(wall(Next, _), Walls)
        ;   memberchk(archer(Next, _), Others)
        )
    ->  Final = Pos, Outcome = removed
    ;   (   \+ in_bounds(Next)
        ;   Next == Exit
        )
    ->  Final = Pos, Outcome = stopped
    ;   Steps1 is Steps - 1,
        slide(Next, Dir, Steps1, Ctx, Final, Outcome)
    ).

moved_events(Pos, Pos, []) :- !.
moved_events(From, To, [archer_pushed(From, To)]).

%!  apply_rewrite(+Decree, +State0, -State, -Events) is semidet.
%
%   Decree é Tipo-Efeito (wall-reflect, push-double...). Falha se esse
%   efeito já está em vigor ou se o tipo não existe no estado. A ordem da
%   lista de decretos é preservada, porque faz parte da forma canônica
%   do estado.
apply_rewrite(Type-Effect, State0, State, [decree_rewritten(Type-Effect)]) :-
    state_decrees(State0, Decrees0),
    memberchk(Type-Current, Decrees0),
    Current \== Effect,
    replace_decree(Decrees0, Type, Effect, Decrees),
    set_decrees(State0, Decrees, State).

replace_decree([Type-_ | Rest], Type, Effect, [Type-Effect | Rest]) :- !.
replace_decree([Other | Rest0], Type, Effect, [Other | Rest]) :-
    replace_decree(Rest0, Type, Effect, Rest).

/* =========================================================================
   3. A SOMBRA (ECO)
   =========================================================================

   A sombra é um eco do cavaleiro: quando ele ANDA, ela espelha o passo e vai
   na direção OPOSTA. Nas outras ações (esperar, empurrar, reescrever) ela
   fica parada. A sombra respeita o tabuleiro e as peças sólidas: não sai da
   borda nem entra numa muralha ou arqueiro; se o espelho a levaria a uma
   dessas casas, ela fica onde está.

   A sombra não bloqueia ninguém e não é atingida por flechas: é um fantasma.
   O perigo é o CONTATO. Se, ao fim do turno, ela estiver na mesma casa do
   cavaleiro, a partida é perdida (quem decide isso é outcome/3, no
   engine.pl).

   Com Shadow = none o estado atravessa este passo sem mudar nada, então o
   motor continua idêntico para os puzzles que não usam a mecânica.
*/

%!  move_shadow(+Action, +State0, -State, -Events) is det.
%
%   State é State0 depois de a sombra reagir a Action. Events é
%   [shadow_moved(De, Para)] quando ela anda, ou [] quando não há sombra ou
%   quando ela fica parada (espelho bloqueado, ou ação que não é um passo).
move_shadow(_Action, State0, State0, []) :-
    state_shadow(State0, none),
    !.
move_shadow(step(Dir), State0, State, Events) :-
    !,
    state_shadow(State0, shadow(Pos)),
    opposite(Dir, Mirror),
    next_pos(Pos, Mirror, Next),
    (   in_bounds(Next),
        \+ occupied(State0, Next)
    ->  set_shadow(State0, shadow(Next), State),
        Events = [shadow_moved(Pos, Next)]
    ;   State = State0,
        Events = []
    ).
move_shadow(_Action, State0, State0, []).
