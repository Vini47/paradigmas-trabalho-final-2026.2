/*  test_state.pl: Testes da representação do estado (state.pl).

    Para rodar:
        $ swipl -g run_tests -t halt backend/prolog/test_state.pl
*/

:- use_module(state).
:- use_module(library(plunit)).
:- use_module(library(lists)).
:- use_module(library(apply)).

:- begin_tests(board).

test(corners_are_in_bounds) :-
    forall(member(Pos, [0-0, 0-5, 5-0, 5-5]), in_bounds(Pos)).

test(outside_is_not_in_bounds) :-
    forall(member(Pos, [-1-0, 0-(-1), 6-0, 0-6]), \+ in_bounds(Pos)).

%   Com a posição livre, in_bounds/1 enumera o tabuleiro inteiro.
test(enumerates_36_cells, true(Count == 36)) :-
    aggregate_all(count, in_bounds(_), Count).

test(next_pos_in_each_direction) :-
    forall(member(Dir-Expected, [up-(1-3), down-(3-3), left-(2-2), right-(2-4)]),
           next_pos(2-3, Dir, Expected)).

%   Com a direção livre, next_pos/3 enumera os quatro vizinhos.
test(next_pos_enumerates_neighbours, true(Neighbours == [1-3, 3-3, 2-2, 2-4])) :-
    findall(Next, next_pos(2-3, _, Next), Neighbours).

%   next_pos/3 não confere limites: quem chama decide.
test(next_pos_may_leave_the_board, true(Next == (-1)-0)) :-
    next_pos(0-0, up, Next).

test(opposite_is_symmetric) :-
    forall(opposite(Dir, Back), opposite(Back, Dir)).

test(wall_and_archer_occupy) :-
    new_state(5-0, 0-5, [wall(2-2, left)], [archer(1-1, down)], 10, State),
    occupied(State, 2-2),
    occupied(State, 1-1).

test(empty_cell_is_not_occupied, fail) :-
    new_state(5-0, 0-5, [wall(2-2, left)], [], 10, State),
    occupied(State, 3-3).

%   A saída não é obstáculo para o cavaleiro.
test(exit_is_not_occupied, fail) :-
    new_state(5-0, 0-5, [], [], 10, State),
    occupied(State, 0-5).

:- end_tests(board).


:- begin_tests(state).

test(new_state_starts_the_game) :-
    new_state(5-0, 0-5, [], [], 12, State),
    state_turn(State, 0),
    state_limit(State, 12),
    state_status(State, playing),
    state_decrees(State, [wall-block, push-single]).

%   A ordem em que as peças são informadas não muda o estado.
test(pieces_are_kept_sorted, true(StateA == StateB)) :-
    new_state(5-0, 0-5, [wall(3-1, up), wall(1-4, left)], [], 10, StateA),
    new_state(5-0, 0-5, [wall(1-4, left), wall(3-1, up)], [], 10, StateB).

%   "Alterar" um campo cria outro estado e deixa o original como estava.
test(set_knight_keeps_the_original) :-
    new_state(5-0, 0-5, [wall(2-2, left)], [], 10, State0),
    set_knight(State0, 4-0, State),
    state_knight(State0, 5-0),
    state_knight(State, 4-0),
    state_walls(State, [wall(2-2, left)]).

test(decree_options) :-
    findall(Type-Effect, decree_option(Type, Effect), Options),
    Options == [wall-block, wall-reflect, push-single, push-double].

test(six_manual_puzzles, true(Ids == [1, 2, 3, 4, 5, 6])) :-
    findall(Id, puzzle(Id, _), Ids).

test(six_named_phases,
     true(Names == ['O Empurrão Decisivo', 'O Decreto da Torre', 'O Corredor Espelhado',
               'O Espelho da Muralha', 'O Escudo Empurrado', 'A Sombra'])) :-
    findall(Name, puzzle(_, Name, _), Names).

test(puzzles_start_in_play) :-
    forall(puzzle(_, State),
           ( state_status(State, playing), state_turn(State, 0) )).

%   Em todo puzzle, as peças estão dentro do tabuleiro e em casas distintas.
test(puzzles_are_well_formed) :-
    forall(puzzle(_, State), well_formed(State)).

well_formed(State) :-
    state_knight(State, Knight),
    state_exit(State, Exit),
    state_walls(State, Walls),
    state_archers(State, Archers),
    findall(Pos, ( member(wall(Pos, _), Walls) ; member(archer(Pos, _), Archers) ), Pieces),
    Cells = [Knight, Exit | Pieces],
    forall(member(Pos, Cells), in_bounds(Pos)),
    sort(Cells, Distinct),
    same_length(Cells, Distinct).

:- end_tests(state).


:- begin_tests(json).

%   O dict que o Python envia: textos chegam como strings ("left").
python_state(_{ knight: _{row: 5, col: 0},
                exit: _{row: 0, col: 5},
                walls: [_{row: 2, col: 3, direction: "left"}],
                archers: [_{row: 0, col: 2, direction: "down"}],
                decrees: _{wall: "block", push: "single"},
                turn: 3,
                limit: 12,
                status: "playing"
              }).

test(reads_a_state_from_python, true(State == Expected)) :-
    python_state(Dict),
    state_dict(State, Dict),
    Expected = state(5-0, 0-5, [wall(2-3, left)], [archer(0-2, down)], none,
                     [wall-block, push-single], 3, 12, playing).

%   Ir para dict e voltar devolve o mesmo estado.
test(round_trip) :-
    forall(puzzle(_, State),
           ( state_dict(State, Dict),
             state_dict(Back, Dict),
             Back == State )).

test(writes_positions_as_row_and_col) :-
    new_state(5-0, 0-5, [wall(2-3, left)], [], 12, State),
    state_dict(State, Dict),
    get_dict(knight, Dict, Knight),
    get_dict(row, Knight, 5),
    get_dict(col, Knight, 0),
    get_dict(walls, Dict, [Wall]),
    get_dict(direction, Wall, left),
    get_dict(status, Dict, playing).

%   Sem sombra, a chave "shadow" não aparece: o JSON fica igual ao de antes
%   da mecânica, então quem já lê a API não precisa mudar nada.
test(state_without_shadow_omits_the_key, fail) :-
    new_state(5-0, 0-5, [], [], 12, State),
    state_dict(State, Dict),
    get_dict(shadow, Dict, _).

%   Com sombra, a chave aparece como posição, e ler de volta devolve a mesma
%   sombra.
test(writes_and_reads_a_shadow, true(Shadow == shadow(4-2))) :-
    new_state(5-0, 0-5, [], [], 12, State0),
    set_shadow(State0, shadow(4-2), State),
    state_dict(State, Dict),
    get_dict(shadow, Dict, ShadowDict),
    get_dict(row, ShadowDict, 4),
    get_dict(col, ShadowDict, 2),
    state_dict(Back, Dict),
    state_shadow(Back, Shadow).

%   A sombra do dict do Python chega como posição e vira shadow(Pos).
test(reads_a_shadow_from_python, true(Shadow == shadow(1-1))) :-
    python_state(Dict0),
    put_dict(shadow, Dict0, _{row: 1, col: 1}, Dict),
    state_dict(State, Dict),
    state_shadow(State, Shadow).

%   Uma sombra fora do tabuleiro é recusada, como qualquer posição inválida.
test(rejects_shadow_off_the_board, fail) :-
    python_state(Dict0),
    put_dict(shadow, Dict0, _{row: 6, col: 0}, Dict),
    state_dict(_, Dict).

%   Dicts malformados fazem a conversão falhar, em vez de criar um estado
%   inválido. Cada teste estraga um campo do dict de exemplo.
test(rejects_position_off_the_board, fail) :-
    python_state(Dict0),
    put_dict(knight, Dict0, _{row: 6, col: 0}, Dict),
    state_dict(_, Dict).

test(rejects_unknown_direction, fail) :-
    python_state(Dict0),
    put_dict(walls, Dict0, [_{row: 2, col: 3, direction: "diagonal"}], Dict),
    state_dict(_, Dict).

test(rejects_unknown_status, fail) :-
    python_state(Dict0),
    put_dict(status, Dict0, "paused", Dict),
    state_dict(_, Dict).

test(rejects_unknown_decree, fail) :-
    python_state(Dict0),
    put_dict(decrees, Dict0, _{wall: "explode", push: "single"}, Dict),
    state_dict(_, Dict).

test(rejects_missing_field, fail) :-
    python_state(Dict0),
    del_dict(exit, Dict0, _, Dict),
    state_dict(_, Dict).

test(reads_actions_from_python) :-
    action_dict(A1, _{type: "step", direction: "up"}),
    A1 == step(up),
    action_dict(A2, _{type: "wait"}),
    A2 == wait,
    action_dict(A3, _{type: "push", direction: "right"}),
    A3 == push(right),
    action_dict(A4, _{type: "rewrite", decree: _{type: "wall", effect: "reflect"}}),
    A4 == rewrite(wall-reflect).

test(action_round_trip) :-
    forall(member(Action, [step(left), wait, push(down), rewrite(push-double)]),
           ( action_dict(Action, Dict),
             action_dict(Back, Dict),
             Back == Action )).

test(rejects_unknown_action, fail) :-
    action_dict(_, _{type: "fly"}).

test(rejects_step_without_direction, fail) :-
    action_dict(_, _{type: "step"}).

test(rejects_unknown_decree_in_action, fail) :-
    action_dict(_, _{type: "rewrite", decree: _{type: "wall", effect: "explode"}}).

test(writes_events) :-
    event_dict(knight_moved(5-0, 4-0), Moved),
    get_dict(type, Moved, knight_moved),
    get_dict(to, Moved, To),
    get_dict(row, To, 4),
    event_dict(wall_bounced(2-5, left), Bounced),
    get_dict(direction, Bounced, left),
    event_dict(game_lost(turn_limit), Lost),
    get_dict(reason, Lost, turn_limit).

test(writes_tactical_events) :-
    event_dict(archer_removed(3-2), Removed),
    get_dict(type, Removed, archer_removed),
    get_dict(at, Removed, At),
    get_dict(row, At, 3),
    event_dict(arrow_fired(0-0, [0-1, 0-2]), Fired),
    get_dict(path, Fired, [_, Second]),
    get_dict(col, Second, 2),
    event_dict(decree_rewritten(wall-reflect), Decree),
    get_dict(decree, Decree, D),
    get_dict(effect, D, reflect).

test(writes_the_shadow_event) :-
    event_dict(shadow_moved(4-2, 4-1), Moved),
    get_dict(type, Moved, shadow_moved),
    get_dict(from, Moved, From),
    get_dict(col, From, 2),
    get_dict(to, Moved, To),
    get_dict(col, To, 1).

:- end_tests(json).
