/*  state.pl: Representação do estado do Castelo Inquieto.

    Este módulo é a base dos outros: ele define COMO uma partida é escrita
    em Prolog e oferece os predicados que os demais módulos usam para
    consultar e alterar esse estado. Ele não aplica nenhuma regra de turno
    (isso é trabalho do engine.pl).

    REPRESENTAÇÃO
    -------------
    Uma partida inteira é um único termo:

        state(Knight, Exit, Walls, Archers, Shadow, Decrees, Turn, Limit, Status)

        Knight, Exit   posição Linha-Coluna, de 0 a 5 (linha 0 no topo)
        Walls          lista ordenada de wall(Pos, Dir)
        Archers        lista ordenada de archer(Pos, Dir)
        Shadow         none, ou shadow(Pos): a sombra que espelha o cavaleiro
        Decrees        [wall-Efeito, push-Alcance]
        Turn, Limit    turno atual (começa em 0) e limite de turnos
        Status         playing | won | lost

    Por que um termo e não fatos dinâmicos (assert/retract)? Porque a busca
    do solver.pl precisa testar jogadas e voltar atrás. Com o estado dentro
    de um termo imutável, voltar atrás é só o backtracking normal do Prolog:
    o estado anterior continua existindo, intacto.

    As listas ficam sempre ordenadas para que duas partidas iguais sejam
    exatamente o mesmo termo, qualquer que seja a ordem em que as peças
    foram informadas.

    COMO TESTAR NO TERMINAL
    -----------------------
        $ swipl backend/prolog/state.pl
        ?- puzzle(1, S), state_dict(S, D).
        ?- next_pos(2-3, Dir, Pos), in_bounds(Pos).
*/

:- module(state,
          [ % tabuleiro
            direction/1,        % ?Dir
            opposite/2,         % ?Dir, ?Opposite
            in_bounds/1,        % ?Pos
            next_pos/3,         % +Pos, ?Dir, -Next
            occupied/2,         % +State, +Pos
            % decretos
            decree_option/2,    % ?Type, ?Effect
            % construção e leitura do estado
            new_state/6,        % +Knight, +Exit, +Walls, +Archers, +Limit, -State
            state_knight/2,     % +State, -Knight
            state_exit/2,       % +State, -Exit
            state_walls/2,      % +State, -Walls
            state_archers/2,    % +State, -Archers
            state_shadow/2,     % +State, -Shadow
            state_decrees/2,    % +State, -Decrees
            state_turn/2,       % +State, -Turn
            state_limit/2,      % +State, -Limit
            state_status/2,     % +State, -Status
            % "alteração": devolvem um estado NOVO com um campo trocado
            set_knight/3,       % +State0, +Knight, -State
            set_walls/3,        % +State0, +Walls, -State
            set_archers/3,      % +State0, +Archers, -State
            set_shadow/3,       % +State0, +Shadow, -State
            set_decrees/3,      % +State0, +Decrees, -State
            set_turn/3,         % +State0, +Turn, -State
            set_limit/3,        % +State0, +Limit, -State
            set_status/3,       % +State0, +Status, -State
            % conversão para o formato JSON da API
            state_dict/2,       % ?State, ?Dict
            action_dict/2,      % ?Action, ?Dict
            event_dict/2,       % +Event, -Dict
            % puzzles
            puzzle/2,           % ?Id, -State
            puzzle/3            % ?Id, ?Name, -State
          ]).

:- use_module(library(lists)).
:- use_module(library(apply)).


/* =========================================================================
   1. TABULEIRO
   ========================================================================= */

%!  delta(?Dir, ?DRow, ?DCol) is nondet.
%
%   Fatos: quanto cada direção soma à linha e à coluna. A linha 0 fica no
%   topo, por isso "up" diminui a linha. Toda a geometria do jogo sai
%   destes quatro fatos.
delta(up,    -1,  0).
delta(down,   1,  0).
delta(left,   0, -1).
delta(right,  0,  1).

%!  direction(?Dir) is nondet.
%
%   Dir é uma das quatro direções. Com Dir livre, enumera todas.
direction(Dir) :-
    delta(Dir, _, _).

%!  opposite(?Dir, ?Opposite) is nondet.
opposite(up,    down).
opposite(down,  up).
opposite(left,  right).
opposite(right, left).

%!  in_bounds(?Pos) is nondet.
%
%   Pos é uma casa do tabuleiro 6x6. between/3 funciona nos dois sentidos:
%   com Pos conhecida ele VERIFICA os limites; com Pos livre ele ENUMERA as
%   36 casas.
in_bounds(Row-Col) :-
    between(0, 5, Row),
    between(0, 5, Col).

%!  next_pos(+Pos, ?Dir, -Next) is nondet.
%
%   Next é a casa vizinha de Pos na direção Dir. Não confere os limites do
%   tabuleiro: quem chama decide o que fazer quando Next cai fora (o
%   cavaleiro não pode andar; a muralha inverte a direção).
next_pos(Row-Col, Dir, NextRow-NextCol) :-
    delta(Dir, DRow, DCol),
    NextRow is Row + DRow,
    NextCol is Col + DCol.

%!  occupied(+State, +Pos) is semidet.
%
%   Há uma muralha ou um arqueiro em Pos. A saída NÃO conta como ocupada:
%   o cavaleiro precisa poder entrar nela.
occupied(State, Pos) :-
    state_walls(State, Walls),
    memberchk(wall(Pos, _), Walls),
    !.
occupied(State, Pos) :-
    state_archers(State, Archers),
    memberchk(archer(Pos, _), Archers).


/* =========================================================================
   2. DECRETOS
   ========================================================================= */

%!  decree_option(?Type, ?Effect) is nondet.
%
%   Fatos: os decretos que existem no jogo. O primeiro efeito de cada tipo
%   é o que vale no início da partida.
decree_option(wall, block).      % a muralha bloqueia a flecha
decree_option(wall, reflect).    % a muralha reflete a flecha
decree_option(push, single).     % o empurrão desloca uma casa
decree_option(push, double).     % o empurrão desloca duas casas


/* =========================================================================
   3. CONSTRUÇÃO, LEITURA E "ALTERAÇÃO" DO ESTADO
   ========================================================================= */

%!  new_state(+Knight, +Exit, +Walls, +Archers, +Limit, -State) is det.
%
%   State é uma partida no turno 0, em andamento, com os decretos iniciais.
%   sort/2 deixa as listas na ordem padrão do Prolog (por linha, depois por
%   coluna), que é a forma canônica do estado.
%   A sombra começa desligada (none). Um puzzle que queira a mecânica a liga
%   com set_shadow/3; os demais seguem exatamente como antes.
new_state(Knight, Exit, Walls, Archers, Limit,
          state(Knight, Exit, SortedWalls, SortedArchers, none,
                [wall-block, push-single], 0, Limit, playing)) :-
    sort(Walls, SortedWalls),
    sort(Archers, SortedArchers).

%   Leitura. Cada acessor é um fato: a unificação com o termo state/8
%   "abre" o estado e devolve o campo pedido. Os outros módulos usam estes
%   predicados em vez de escrever state(...) por extenso; assim, se um
%   campo for acrescentado, só este arquivo muda.
state_knight(state(Knight, _, _, _, _, _, _, _, _), Knight).
state_exit(state(_, Exit, _, _, _, _, _, _, _), Exit).
state_walls(state(_, _, Walls, _, _, _, _, _, _), Walls).
state_archers(state(_, _, _, Archers, _, _, _, _, _), Archers).
state_shadow(state(_, _, _, _, Shadow, _, _, _, _), Shadow).
state_decrees(state(_, _, _, _, _, Decrees, _, _, _), Decrees).
state_turn(state(_, _, _, _, _, _, Turn, _, _), Turn).
state_limit(state(_, _, _, _, _, _, _, Limit, _), Limit).
state_status(state(_, _, _, _, _, _, _, _, Status), Status).

%   "Alteração". Em Prolog nada é modificado: cada predicado relaciona o
%   estado antigo com um estado NOVO, igual em tudo menos em um campo.
set_knight(state(_, E, W, A, Sh, D, T, L, S), Knight, state(Knight, E, W, A, Sh, D, T, L, S)).
set_walls(state(K, E, _, A, Sh, D, T, L, S), Walls, state(K, E, Walls, A, Sh, D, T, L, S)).
set_archers(state(K, E, W, _, Sh, D, T, L, S), Archers, state(K, E, W, Archers, Sh, D, T, L, S)).
set_shadow(state(K, E, W, A, _, D, T, L, S), Shadow, state(K, E, W, A, Shadow, D, T, L, S)).
set_decrees(state(K, E, W, A, Sh, _, T, L, S), Decrees, state(K, E, W, A, Sh, Decrees, T, L, S)).
set_turn(state(K, E, W, A, Sh, D, _, L, S), Turn, state(K, E, W, A, Sh, D, Turn, L, S)).
set_limit(state(K, E, W, A, Sh, D, T, _, S), Limit, state(K, E, W, A, Sh, D, T, Limit, S)).
set_status(state(K, E, W, A, Sh, D, T, L, _), Status, state(K, E, W, A, Sh, D, T, L, Status)).


/* =========================================================================
   4. CONVERSÃO PARA O FORMATO JSON
   =========================================================================

   O janus (a ponte com o Python) não consegue transportar termos compostos
   como state(...) ou 2-3. Ele transporta inteiros, textos, listas e dicts.
   Por isso a conversão é feita aqui: o Python recebe e devolve dicts no
   formato exato do JSON da API e não precisa conhecer a representação
   interna.

   Texto que vem do Python chega como STRING ("up"); dentro do Prolog
   usamos ÁTOMOS (up). text_atom/2 faz essa passagem.
*/

%!  state_dict(?State, ?Dict) is semidet.
%
%   Converte entre o termo state/8 e o dict da API. Com State conhecido,
%   monta o dict; caso contrário, lê o dict, VALIDANDO cada campo. Um dict
%   malformado (posição fora do tabuleiro, direção desconhecida, campo
%   faltando) faz o predicado falhar.
state_dict(State, Dict) :-
    nonvar(State),
    !,
    State = state(Knight, Exit, Walls, Archers, Shadow, Decrees, Turn, Limit, Status),
    pos_to_dict(Knight, KnightDict),
    pos_to_dict(Exit, ExitDict),
    maplist(piece_to_dict, Walls, WallDicts),
    maplist(piece_to_dict, Archers, ArcherDicts),
    Decrees = [wall-WallEffect, push-PushEffect],
    Base = _{ knight: KnightDict,
              exit: ExitDict,
              walls: WallDicts,
              archers: ArcherDicts,
              decrees: _{wall: WallEffect, push: PushEffect},
              turn: Turn,
              limit: Limit,
              status: Status
            },
    shadow_dict(Shadow, Base, Dict).
state_dict(State, Dict) :-
    is_dict(Dict),
    get_dict(knight, Dict, KnightDict),
    dict_to_pos(KnightDict, Knight),
    get_dict(exit, Dict, ExitDict),
    dict_to_pos(ExitDict, Exit),
    get_dict(walls, Dict, WallDicts),
    maplist(dict_to_piece(wall), WallDicts, Walls),
    get_dict(archers, Dict, ArcherDicts),
    maplist(dict_to_piece(archer), ArcherDicts, Archers),
    dict_shadow(Dict, Shadow),
    get_dict(decrees, Dict, DecreesDict),
    dict_to_decree(DecreesDict, wall, WallEffect),
    dict_to_decree(DecreesDict, push, PushEffect),
    get_dict(turn, Dict, Turn),
    get_dict(limit, Dict, Limit),
    integer(Turn), Turn >= 0,
    integer(Limit), Limit >= 0,
    get_dict(status, Dict, StatusText),
    text_atom(StatusText, Status),
    memberchk(Status, [playing, won, lost]),
    sort(Walls, SortedWalls),
    sort(Archers, SortedArchers),
    State = state(Knight, Exit, SortedWalls, SortedArchers, Shadow,
                  [wall-WallEffect, push-PushEffect], Turn, Limit, Status).

%!  shadow_dict(+Shadow, +BaseDict, -Dict) is det.
%
%   Acrescenta a chave "shadow" ao dict SÓ quando há sombra. Sem sombra a
%   chave fica de fora, então o JSON de um estado sem sombra é idêntico ao
%   de antes da mecânica: o campo é opcional e não quebra quem já lê a API.
shadow_dict(none, Dict, Dict).
shadow_dict(shadow(Pos), Base, Dict) :-
    pos_to_dict(Pos, PosDict),
    put_dict(shadow, Base, PosDict, Dict).

%!  dict_shadow(+Dict, -Shadow) is semidet.
%
%   Lê a sombra do dict: a chave ausente é none; presente, tem de ser uma
%   posição válida (dict_to_pos recusa casas fora do tabuleiro).
dict_shadow(Dict, Shadow) :-
    (   get_dict(shadow, Dict, PosDict)
    ->  dict_to_pos(PosDict, Pos),
        Shadow = shadow(Pos)
    ;   Shadow = none
    ).

pos_to_dict(Row-Col, _{row: Row, col: Col}).

dict_to_pos(Dict, Row-Col) :-
    is_dict(Dict),
    get_dict(row, Dict, Row),
    get_dict(col, Dict, Col),
    integer(Row),
    integer(Col),
    in_bounds(Row-Col).

%   Muralhas e arqueiros têm a mesma forma: uma posição e uma direção.
%   `=..` (univ) desmonta wall(2-3, left) na lista [wall, 2-3, left], e por
%   isso uma única cláusula serve para os dois tipos de peça.
piece_to_dict(Piece, _{row: Row, col: Col, direction: Dir}) :-
    Piece =.. [_Kind, Row-Col, Dir].

dict_to_piece(Kind, Dict, Piece) :-
    dict_to_pos(Dict, Pos),
    get_dict(direction, Dict, DirText),
    text_atom(DirText, Dir),
    direction(Dir),
    Piece =.. [Kind, Pos, Dir].

dict_to_decree(Dict, Type, Effect) :-
    is_dict(Dict),
    get_dict(Type, Dict, EffectText),
    text_atom(EffectText, Effect),
    decree_option(Type, Effect).

%!  text_atom(+Text, -Atom) is semidet.
%
%   Atom é o átomo com as mesmas letras de Text, que pode ser uma string
%   (vinda do Python) ou já um átomo (vindo de um teste em Prolog).
text_atom(Text, Atom) :-
    ( atom(Text) ; string(Text) ),
    !,
    atom_string(Atom, Text).

%!  action_dict(?Action, ?Dict) is semidet.
%
%   Converte entre o termo da ação e o dict da API:
%
%       step(up)               {type: step, direction: up}
%       wait                   {type: wait}
%       push(right)            {type: push, direction: right}
%       rewrite(wall-reflect)  {type: rewrite, decree: {type: wall, effect: reflect}}
action_dict(Action, Dict) :-
    nonvar(Action),
    !,
    action_to_dict(Action, Dict).
action_dict(Action, Dict) :-
    is_dict(Dict),
    get_dict(type, Dict, TypeText),
    text_atom(TypeText, Type),
    dict_to_action(Type, Dict, Action).

action_to_dict(step(Dir), _{type: step, direction: Dir}).
action_to_dict(wait, _{type: wait}).
action_to_dict(push(Dir), _{type: push, direction: Dir}).
action_to_dict(rewrite(Type-Effect),
               _{type: rewrite, decree: _{type: Type, effect: Effect}}).

dict_to_action(step, Dict, step(Dir)) :-
    dict_to_direction(Dict, Dir).
dict_to_action(wait, _Dict, wait).
dict_to_action(push, Dict, push(Dir)) :-
    dict_to_direction(Dict, Dir).
dict_to_action(rewrite, Dict, rewrite(Type-Effect)) :-
    get_dict(decree, Dict, DecreeDict),
    is_dict(DecreeDict),
    get_dict(type, DecreeDict, TypeText),
    get_dict(effect, DecreeDict, EffectText),
    text_atom(TypeText, Type),
    text_atom(EffectText, Effect),
    decree_option(Type, Effect).

dict_to_direction(Dict, Dir) :-
    get_dict(direction, Dict, DirText),
    text_atom(DirText, Dir),
    direction(Dir).

%!  event_dict(+Event, -Dict) is semidet.
%
%   Converte um evento do turno no dict que a interface usa para animar.
%   Uma cláusula por evento do contrato: os seis primeiros são gerados pelo
%   engine.pl, os demais pelo tactics.pl.
event_dict(knight_moved(From, To), _{type: knight_moved, from: FromDict, to: ToDict}) :-
    pos_to_dict(From, FromDict),
    pos_to_dict(To, ToDict).
event_dict(knight_waited, _{type: knight_waited}).
event_dict(wall_moved(From, To), _{type: wall_moved, from: FromDict, to: ToDict}) :-
    pos_to_dict(From, FromDict),
    pos_to_dict(To, ToDict).
event_dict(wall_bounced(At, Dir), _{type: wall_bounced, at: AtDict, direction: Dir}) :-
    pos_to_dict(At, AtDict).
event_dict(game_won, _{type: game_won}).
event_dict(game_lost(Reason), _{type: game_lost, reason: Reason}).
event_dict(decree_rewritten(Type-Effect),
           _{type: decree_rewritten, decree: _{type: Type, effect: Effect}}).
event_dict(archer_pushed(From, To), _{type: archer_pushed, from: FromDict, to: ToDict}) :-
    pos_to_dict(From, FromDict),
    pos_to_dict(To, ToDict).
event_dict(archer_removed(At), _{type: archer_removed, at: AtDict}) :-
    pos_to_dict(At, AtDict).
event_dict(arrow_fired(From, Path), _{type: arrow_fired, from: FromDict, path: PathDicts}) :-
    pos_to_dict(From, FromDict),
    maplist(pos_to_dict, Path, PathDicts).
event_dict(shadow_moved(From, To), _{type: shadow_moved, from: FromDict, to: ToDict}) :-
    pos_to_dict(From, FromDict),
    pos_to_dict(To, ToDict).


/* =========================================================================
   5. FASES MANUAIS
   =========================================================================

   As seis fases têm nome, limite igual à solução mínima e são verificadas
   por analysis.pl. puzzle/2 continua disponível para os consumidores antigos.
*/

%!  puzzle(?Id, -State) is nondet.
%!  puzzle(?Id, ?Name, -State) is nondet.

%   1. Empurrar o arqueiro contra a muralha abre o corredor.
puzzle(1, 'O Empurrão Decisivo', State) :-
    new_state(2-1, 2-4, [wall(2-3, up)], [archer(2-2, up)], 4, State).

%   2. Reescrever um decreto e empurrar um arqueiro são indispensáveis.
puzzle(2, 'O Decreto da Torre', State) :-
    new_state(0-2, 3-3,
              [wall(1-0, right), wall(2-0, down)],
              [archer(1-2, right), archer(5-1, left)],
              6, State).

%   3. O corredor invertido também exige remover o arqueiro com um empurrão.
puzzle(3, 'O Corredor Espelhado', State) :-
    new_state(3-4, 3-1, [wall(3-2, down)], [archer(3-3, down)], 4, State).

%   4. Reescrever as muralhas para "reflect" vira a flecha de um arqueiro
%      contra outro e abre o caminho até a saída.
puzzle(4, 'O Espelho da Muralha', State) :-
    new_state(4-4, 1-1,
              [wall(1-5, right), wall(4-3, right), wall(5-4, left)],
              [archer(0-5, up), archer(2-5, down), archer(3-3, up)],
              7, State).

%   5. Um longo desvio que só fecha empurrando um arqueiro para fora da
%      linha de tiro no momento certo.
puzzle(5, 'O Escudo Empurrado', State) :-
    new_state(1-0, 4-5, [wall(1-2, right)],
              [archer(2-4, left), archer(5-3, right)],
              9, State).

%   6. A sombra espelha cada passo do cavaleiro, então ir reto até a saída a
%      encontra no meio do caminho (derrota por contato). É preciso dar a
%      volta e prendê-la na borda esquerda para fechar os últimos passos; a
%      muralha afunila a rota a uma única solução mínima.
puzzle(6, 'A Sombra', State) :-
    new_state(2-0, 2-4, [wall(1-3, up)], [], 6, State0),
    set_shadow(State0, shadow(2-2), State).

puzzle(Id, State) :-
    puzzle(Id, _Name, State).
