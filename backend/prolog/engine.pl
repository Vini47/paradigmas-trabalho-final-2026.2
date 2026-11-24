/*  engine.pl: O motor de turnos do Castelo Inquieto.

    Este módulo responde a uma única pergunta: dado um estado e uma ação,
    qual é o estado seguinte? A resposta é o predicado move/3 (e move/4,
    que também conta o que aconteceu).

    UM TURNO TEM CINCO ETAPAS, SEMPRE NESTA ORDEM
    ---------------------------------------------
        1. a ação do jogador é validada e aplicada;
        2. a sombra espelha a ação do cavaleiro (se o puzzle a usar);
        3. as muralhas se movem;
        4. o fogo amigo é resolvido e as ameaças são recalculadas;
        5. o turno soma 1 e a situação da partida é decidida.

    move/4 é literalmente a conjunção dessas etapas. Se qualquer uma falhar
    (por exemplo, a ação é inválida), o move inteiro falha e nada muda.

    move/3 É UMA RELAÇÃO, NÃO UMA FUNÇÃO
    ------------------------------------
    Com a ação conhecida, move/3 calcula o próximo estado. Com a ação LIVRE
    (uma variável), ele enumera por backtracking todas as jogadas válidas e
    o estado a que cada uma leva. É assim que o solver.pl explora o jogo,
    sem precisar de uma função separada "liste as jogadas possíveis".

    COMO TESTAR NO TERMINAL
    -----------------------
        $ swipl backend/prolog/engine.pl
        ?- puzzle(1, S), move(S, push(right), S2, Events).
        ?- puzzle(1, S), move(S, Action, _).        % ; mostra a próxima
*/

:- module(engine,
          [ move/3,     % +State, ?Action, -NewState
            move/4      % +State, ?Action, -NewState, -Events
          ]).

:- use_module(library(lists)).
:- use_module(state).
:- use_module(tactics).


/* =========================================================================
   1. A TRANSIÇÃO
   ========================================================================= */

%!  move(+State, ?Action, -NewState) is nondet.
%
%   NewState é o estado depois de o jogador fazer Action em State.
move(State, Action, NewState) :-
    move(State, Action, NewState, _Events).

%!  move(+State, ?Action, -NewState, -Events) is nondet.
%
%   Como move/3, e Events é a lista dos eventos do turno, na ordem em que
%   aconteceram. A interface usa essa lista para animar o turno.
%
%   A primeira linha exige que a partida esteja em andamento: depois de
%   uma vitória ou derrota, nenhuma jogada é aceita.
move(State0, Action, State, Events) :-
    state_status(State0, playing),
    apply_action(Action, State0, State1, ActionEvents),
    move_shadow(Action, State1, State2, ShadowEvents),
    move_walls(State2, State3, WallEvents),
    resolve_crossfire(State3, State4, FireEvents),
    end_turn(State4, State, EndEvents),
    append([ActionEvents, ShadowEvents, WallEvents, FireEvents, EndEvents], Events).


/* =========================================================================
   2. ETAPA 1: A AÇÃO DO JOGADOR
   ========================================================================= */

%!  apply_action(?Action, +State0, -State, -Events) is nondet.
%
%   Uma cláusula por tipo de ação. Andar e esperar são resolvidos aqui;
%   empurrar e reescrever são delegados ao tactics.pl, de modo que existe
%   um único fluxo de turno para todas as ações.
%
%   Em "andar", as três condições são a própria definição de passo válido:
%   a casa vizinha existe, está dentro do tabuleiro e não está ocupada.
%   Com Dir livre, next_pos/3 propõe as quatro direções e as condições
%   seguintes descartam as inválidas.
apply_action(step(Dir), State0, State, [knight_moved(From, To)]) :-
    state_knight(State0, From),
    next_pos(From, Dir, To),
    in_bounds(To),
    \+ occupied(State0, To),
    set_knight(State0, To, State).
apply_action(wait, State, State, [knight_waited]).
apply_action(push(Dir), State0, State, Events) :-
    direction(Dir),
    apply_push(Dir, State0, State, Events).
apply_action(rewrite(Type-Effect), State0, State, Events) :-
    decree_option(Type, Effect),
    apply_rewrite(Type-Effect, State0, State, Events).


/* =========================================================================
   3. ETAPA 2: AS MURALHAS
   =========================================================================

   Regra: cada muralha tenta andar uma casa na sua direção. Se a casa
   seguinte está bloqueada, ela inverte a direção e NÃO sai do lugar neste
   turno (volta a andar no turno seguinte).

   As muralhas são processadas uma por vez, na ordem da lista (que é
   ordenada por linha e coluna). Cada muralha enxerga a posição NOVA das
   que já andaram e a posição ANTIGA das que ainda vão andar. Assim, quando
   duas disputam a mesma casa, o resultado é sempre o mesmo.
*/

%!  move_walls(+State0, -State, -Events) is det.
move_walls(State0, State, Events) :-
    state_walls(State0, Walls),
    step_walls(Walls, [], State0, MovedWalls, Events),
    sort(MovedWalls, SortedWalls),       % volta à forma canônica do estado
    set_walls(State0, SortedWalls, State).

%!  step_walls(+Pending, +Done, +State, -Walls, -Events) is det.
%
%   Recursão sobre a lista de muralhas. Pending são as que ainda não
%   andaram; Done é um acumulador com as que já andaram. Quando Pending
%   esvazia, Done é a resposta.
step_walls([], Done, _State, Done, []).
step_walls([Wall | Pending], Done, State, Walls, [Event | Events]) :-
    append(Pending, Done, OtherWalls),
    step_wall(Wall, OtherWalls, State, NewWall, Event),
    step_walls(Pending, [NewWall | Done], State, Walls, Events).

%!  step_wall(+Wall, +OtherWalls, +State, -NewWall, -Event) is det.
%
%   "Se bloqueada -> inverte ; senão -> anda". O se-então-senão garante
%   exatamente um resultado por muralha.
step_wall(wall(Pos, Dir), OtherWalls, State, NewWall, Event) :-
    next_pos(Pos, Dir, Next),
    (   wall_blocked(Next, OtherWalls, State)
    ->  opposite(Dir, Back),
        NewWall = wall(Pos, Back),
        Event = wall_bounced(Pos, Back)
    ;   NewWall = wall(Next, Dir),
        Event = wall_moved(Pos, Next)
    ).

%!  wall_blocked(+Pos, +OtherWalls, +State) is semidet.
%
%   Uma muralha não pode entrar em Pos. Cada cláusula é um motivo, e basta
%   um deles valer: fora do tabuleiro, outra muralha, arqueiro, cavaleiro
%   ou a casa da saída.
wall_blocked(Pos, _OtherWalls, _State) :-
    \+ in_bounds(Pos).
wall_blocked(Pos, OtherWalls, _State) :-
    memberchk(wall(Pos, _), OtherWalls).
wall_blocked(Pos, _OtherWalls, State) :-
    state_archers(State, Archers),
    memberchk(archer(Pos, _), Archers).
wall_blocked(Pos, _OtherWalls, State) :-
    state_knight(State, Pos).
wall_blocked(Pos, _OtherWalls, State) :-
    state_exit(State, Pos).


/* =========================================================================
   4. ETAPAS 3 E 4: AMEAÇAS E SITUAÇÃO DA PARTIDA
   ========================================================================= */

%!  end_turn(+State0, -State, -Events) is det.
end_turn(State0, State, Events) :-
    state_turn(State0, Turn0),
    Turn is Turn0 + 1,
    set_turn(State0, Turn, State1),
    outcome(State1, Status, Events),
    set_status(State1, Status, State).

%!  outcome(+State, -Status, -Events) is det.
%
%   A situação da partida ao fim do turno. A ORDEM das cláusulas é a regra
%   de prioridade combinada pelo grupo:
%
%       1. casa ameaçada: derrota (mesmo que seja a casa da saída);
%       2. sombra na mesma casa do cavaleiro: derrota por contato;
%       3. na saída: vitória (mesmo no último turno);
%       4. turno chegou ao limite: derrota;
%       5. nenhuma das anteriores: a partida continua.
%
%   O corte (!) em cada cláusula faz valer só a PRIMEIRA condição
%   verdadeira. Sem ele, uma casa ameaçada que também é a saída daria duas
%   respostas (lost e, no backtracking, won).
outcome(State, lost, [Fired, game_lost(threatened)]) :-
    state_knight(State, Knight),
    threatened(State, Knight),
    arrow_event(State, Knight, Fired),
    !.
outcome(State, lost, [game_lost(caught)]) :-
    state_shadow(State, shadow(Pos)),
    state_knight(State, Pos),
    !.
outcome(State, won, [game_won]) :-
    state_knight(State, Pos),
    state_exit(State, Pos),
    !.
outcome(State, lost, [game_lost(turn_limit)]) :-
    state_turn(State, Turn),
    state_limit(State, Limit),
    Turn >= Limit,
    !.
outcome(_State, playing, []).
