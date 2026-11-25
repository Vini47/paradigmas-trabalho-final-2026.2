:- encoding(utf8).
/*  test_api.pl: Testes da fachada da API (api.pl).

    Esta suíte é a costura entre o núcleo (engine, tactics, solver, hint) e
    a fachada: game_dict/2 é comparado com findall/3 ao vivo sobre move/3 e
    threatened/2, e não só com listas escritas à mão.

    Os dicts de entrada passam por TEXTO JSON (state_json/2, action_json/2):
    assim os valores enumerados chegam como strings, como chegam do Python
    via janus, e não como átomos.

    Para rodar:
        $ swipl -g run_tests -t halt backend/prolog/test_api.pl
*/
:- use_module(state).
:- use_module(engine).
:- use_module(tactics).
:- use_module(solver).
:- use_module(hint).
:- use_module(generator).
:- use_module(api).
:- use_module(library(plunit)).
:- use_module(library(lists)).
:- use_module(library(apply)).
%   A biblioteca de JSON mudou de nome no SWI-Prolog 10.
:- if(exists_source(library(json))).
:- use_module(library(json)).
:- else.
:- use_module(library(http/json)).
:- endif.
:- use_module(library(time)).

%   json_dict(+Dict, -Json): passa o dict por texto JSON e o lê de volta,
%   como se tivesse vindo de uma requisição HTTP.
json_dict(Dict, Json) :-
    atom_json_dict(Text, Dict, [width(0)]),
    atom_json_dict(Text, Json, []).

%   state_json(+State, -StateDict): o estado como o Python o entregaria.
state_json(State, Json) :-
    state_dict(State, Dict),
    json_dict(Dict, Json).

action_json(Action, Json) :-
    action_dict(Action, Dict),
    json_dict(Dict, Json).

%   plain(+Term): só dicts, listas, átomos, números e strings (o que o
%   janus sabe converter); nenhum termo composto como 1-2 ou step(up).
plain(Term) :-
    (   is_dict(Term)
    ->  dict_pairs(Term, _, Pairs),
        forall(member(_-Value, Pairs), plain(Value))
    ;   is_list(Term)
    ->  maplist(plain, Term)
    ;   atomic(Term)
    ).

%   board(+Walls, +Archers, -State): cavaleiro em 5-5, saída em 5-0.
board(Walls, Archers, State) :-
    new_state(5-5, 5-0, Walls, Archers, 20, State).

reflecting(State0, State) :-
    set_decrees(State0, [wall-reflect, push-single], State).

%   Dois arqueiros e uma muralha: com o decreto reflect a flecha dobra.
crossfire_state(State) :-
    board([wall(0-3, down)], [archer(0-0, right), archer(3-2, left)], State0),
    reflecting(State0, State).

%   Copiado de bench_solver.pl ("barreira + 4 muralhas, limite 40"): uma
%   linha de muralhas separa cavaleiro e saída; sem solução, e a busca
%   leva dezenas de segundos.
slow_state(State) :-
    findall(wall(2-Col, right), between(0, 5, Col), Row),
    append(Row,
           [wall(4-1, right), wall(3-4, up), wall(5-3, left), wall(3-0, down)],
           Walls),
    new_state(5-0, 0-0, Walls, [], 40, State).

%   Fase 2 com limite curto: a menor solução tem 6 jogadas.
short_limit_state(State) :-
    puzzle(2, State0),
    set_limit(State0, 5, State).

game_actions(Game, Actions) :-
    get_dict(actions, Game, Dicts),
    maplist(action_dict, Actions, Dicts).

game_threats(Game, Cells) :-
    get_dict(threats, Game, Dicts),
    findall(Row-Col,
            ( member(D, Dicts), get_dict(row, D, Row), get_dict(col, D, Col) ),
            Cells).

%   Compara um Game com o que o motor responde agora.
matches_engine(State, Game) :-
    findall(Action, move(State, Action, _), Moves),
    sort(Moves, SortedMoves),
    findall(Pos, threatened(State, Pos), Cells),
    sort(Cells, SortedCells),
    game_actions(Game, SortedMoves),
    game_threats(Game, SortedCells),
    get_dict(state, Game, StateDict),
    state_dict(State, StateDict).

%   replay(+ActionDicts, +StateJson, -Final): aplica as ações com api_move/3,
%   reenviando o estado devolvido (como faz o cliente). Final é o dict do
%   estado depois da última ação.
replay([ActionJson], StateJson, Final) :-
    !,
    api_move(StateJson, ActionJson, Result),
    get_dict(game, Result, Game),
    get_dict(state, Game, Final).
replay([ActionJson | Rest], StateJson, Final) :-
    api_move(StateJson, ActionJson, Result),
    get_dict(game, Result, Game),
    get_dict(state, Game, StateDict),
    json_dict(StateDict, Next),
    replay(Rest, Next, Final).

:- begin_tests(api_game).

test(puzzle_1_requires_push) :-
    puzzle(1, State),
    game_dict(State, Game),
    game_actions(Game, Actions),
    memberchk(push(right), Actions).

test(game_matches_live_engine_for_every_puzzle) :-
    forall(puzzle(_, State),
           ( game_dict(State, Game), matches_engine(State, Game) )).

test(reflect_decree_threats_follow_threatened) :-
    crossfire_state(State),
    game_dict(State, Game),
    matches_engine(State, Game),
    findall(Pos, threatened(State, Pos), Cells),
    sort(Cells, Sorted),
    Sorted \== [],
    game_threats(Game, Sorted).

test(reflect_changes_the_threats) :-
    crossfire_state(Reflect),
    set_decrees(Reflect, [wall-block, push-single], Block),
    game_dict(Reflect, GameReflect),
    game_dict(Block, GameBlock),
    matches_engine(Block, GameBlock),
    game_threats(GameReflect, CellsReflect),
    game_threats(GameBlock, CellsBlock),
    CellsReflect \== CellsBlock.

test(threats_are_distinct_and_sorted) :-
    crossfire_state(State),
    game_dict(State, Game),
    game_threats(Game, Cells),
    sort(Cells, Cells).

test(finished_game_has_no_actions, true(Actions == [])) :-
    puzzle(1, State0),
    set_status(State0, won, State),
    game_dict(State, Game),
    game_actions(Game, Actions).

test(game_is_plain_data) :-
    crossfire_state(State),
    game_dict(State, Game),
    plain(Game).

test(puzzles_listed_by_id) :-
    api_puzzles(Puzzles),
    findall(Id, member(_{id: Id, name: _, game: _}, Puzzles), Ids),
    findall(Id, puzzle(Id, _, _), Expected),
    Ids == Expected,
    Ids == [1, 2, 3, 4, 5, 6],
    plain(Puzzles).

test(puzzles_have_names,
     true(Names == ['O Empurrão Decisivo', 'O Decreto da Torre', 'O Corredor Espelhado',
               'O Espelho da Muralha', 'O Escudo Empurrado', 'A Sombra'])) :-
    api_puzzles(Puzzles),
    findall(Name, (member(Puzzle, Puzzles), get_dict(name, Puzzle, Name)), Names).

test(puzzles_carry_their_game) :-
    api_puzzles(Puzzles),
    forall(member(P, Puzzles),
           ( get_dict(id, P, Id),
             get_dict(game, P, Game),
             puzzle(Id, _Name, State),
             matches_engine(State, Game) )).

:- end_tests(api_game).

:- begin_tests(api_move).

test(push_moves_the_archer_and_reports_events) :-
    puzzle(1, State0),
    state_json(State0, StateJson),
    action_json(push(right), ActionJson),
    api_move(StateJson, ActionJson, Result),
    once(move(State0, push(right), State1, Events)),
    get_dict(game, Result, Game),
    matches_engine(State1, Game),
    get_dict(events, Result, EventDicts),
    maplist(event_dict, Events, Expected),
    Expected =@= EventDicts,
    memberchk(_{type: archer_removed, at: _}, EventDicts).

test(result_is_plain_data) :-
    crossfire_state(State),
    state_json(State, StateJson),
    action_json(wait, ActionJson),
    api_move(StateJson, ActionJson, Result),
    plain(Result).

test(returned_state_is_accepted_again) :-
    puzzle(1, State),
    state_json(State, StateJson0),
    action_json(push(right), PushJson),
    api_move(StateJson0, PushJson, Result0),
    get_dict(game, Result0, Game0),
    get_dict(state, Game0, StateDict0),
    json_dict(StateDict0, StateJson1),
    action_json(step(right), StepJson),
    api_move(StateJson1, StepJson, Result1),
    get_dict(game, Result1, Game1),
    get_dict(state, Game1, StateDict1),
    get_dict(turn, StateDict1, 2).

test(winning_move_ends_the_game) :-
    new_state(0-4, 0-5, [], [], 5, State),
    state_json(State, StateJson),
    action_json(step(right), ActionJson),
    api_move(StateJson, ActionJson, Result),
    get_dict(events, Result, Events),
    last(Events, Last),
    Last = _{type: game_won},
    get_dict(game, Result, Game),
    get_dict(state, Game, StateDict),
    get_dict(status, StateDict, won),
    get_dict(actions, Game, []).

test(string_enums_are_accepted) :-
    atom_json_dict('{"type":"push","direction":"right"}', ActionJson, []),
    get_dict(type, ActionJson, Type),
    string(Type),
    puzzle(1, State),
    state_json(State, StateJson),
    api_move(StateJson, ActionJson, Result),
    is_dict(Result).

:- end_tests(api_move).

:- begin_tests(api_solve_hint).

test(solve_returns_plain_actions) :-
    puzzle(1, State),
    state_json(State, StateJson),
    api_solve(StateJson, Result),
    plain(Result),
    get_dict(actions, Result, Dicts),
    maplist(action_dict, Actions, Dicts),
    solve(State, Expected),
    Actions == Expected.

test(solution_replayed_through_api_move_wins) :-
    puzzle(1, State),
    state_json(State, StateJson),
    api_solve(StateJson, Result),
    get_dict(actions, Result, Actions),
    replay(Actions, StateJson, Final),
    get_dict(status, Final, won).

test(api_solve_2_agrees_with_api_solve_3) :-
    puzzle(3, State),
    state_json(State, StateJson),
    api_solve(StateJson, Result2),
    api_solve(StateJson, 10, Result3),
    Result2 =@= Result3.

test(hint_is_hint_dict_unchanged) :-
    puzzle(1, State),
    state_json(State, StateJson),
    api_hint(StateJson, Result),
    hint_dict(State, Expected),
    Result =@= Expected,
    plain(Result).

test(hint_is_the_first_step_of_the_solution) :-
    puzzle(2, State),
    state_json(State, StateJson),
    api_solve(StateJson, Solution),
    api_hint(StateJson, Hint),
    get_dict(actions, Solution, [First | _]),
    get_dict(action, Hint, First).

:- end_tests(api_solve_hint).

:- begin_tests(api_errors).

test(invalid_state_for_every_predicate) :-
    atom_json_dict('{"knight":{"row":9,"col":0}}', Bad, []),
    action_json(wait, ActionJson),
    api_move(Bad, ActionJson, M),
    api_solve(Bad, S),
    api_hint(Bad, H),
    M == invalid_state,
    S == invalid_state,
    H == invalid_state.

test(invalid_state_when_not_a_dict, true(Result == invalid_state)) :-
    action_json(wait, ActionJson),
    api_move("nope", ActionJson, Result).

test(invalid_state_with_unknown_direction, true(Result == invalid_state)) :-
    puzzle(1, State),
    state_json(State, Json0),
    atom_json_dict('{"row":5,"col":3,"direction":"sideways"}', Wall, []),
    Json = Json0.put(walls, [Wall]),
    api_solve(Json, Result).

test(invalid_action, true(Result == invalid_action)) :-
    puzzle(1, State),
    state_json(State, StateJson),
    atom_json_dict('{"type":"fly"}', ActionJson, []),
    api_move(StateJson, ActionJson, Result).

test(invalid_action_missing_direction, true(Result == invalid_action)) :-
    puzzle(1, State),
    state_json(State, StateJson),
    atom_json_dict('{"type":"step"}', ActionJson, []),
    api_move(StateJson, ActionJson, Result).

test(illegal_move, true(Result == illegal_move)) :-
    puzzle(1, State),
    state_json(State, StateJson),
    action_json(step(right), ActionJson),
    api_move(StateJson, ActionJson, Result).

test(game_over_for_every_predicate) :-
    puzzle(1, State0),
    set_status(State0, lost, State),
    state_json(State, StateJson),
    action_json(wait, ActionJson),
    api_move(StateJson, ActionJson, M),
    api_solve(StateJson, S),
    api_hint(StateJson, H),
    M == game_over,
    S == game_over,
    H == game_over.

test(game_over_comes_before_invalid_action, true(Result == game_over)) :-
    puzzle(1, State0),
    set_status(State0, won, State),
    state_json(State, StateJson),
    atom_json_dict('{"type":"fly"}', ActionJson, []),
    api_move(StateJson, ActionJson, Result).

test(unsolvable_for_solve_and_hint) :-
    short_limit_state(State),
    state_json(State, StateJson),
    api_solve(StateJson, S),
    api_hint(StateJson, H),
    S == unsolvable,
    H == unsolvable.

test(search_timeout_is_prompt_and_covers_solve_and_hint) :-
    slow_state(State),
    state_json(State, StateJson),
    get_time(T0),
    api_solve(StateJson, 0.5, S),
    api_hint(StateJson, 0.5, H),
    get_time(T1),
    S == search_timeout,
    H == search_timeout,
    T1 - T0 < 2.

test(search_works_again_after_a_timeout) :-
    slow_state(Slow),
    state_json(Slow, SlowJson),
    api_solve(SlowJson, 0.5, Timeout),
    Timeout == search_timeout,
    puzzle(1, State),
    state_json(State, StateJson),
    api_solve(StateJson, Result),
    is_dict(Result).

:- end_tests(api_errors).

:- begin_tests(api_generate).

test(generate_returns_seed_and_game) :-
    api_generate(1, Result),
    plain(Result),
    get_dict(seed, Result, 1),
    get_dict(game, Result, Game),
    generate(1, State),
    matches_engine(State, Game).

test(same_seed_same_game) :-
    api_generate(3, First),
    api_generate(3, Second),
    First =@= Second.

%   Sem semente, uma é sorteada e devolvida; com ela, o puzzle se repete.
test(random_seed_is_reported_and_reusable) :-
    api_generate(Result),
    get_dict(seed, Result, Seed),
    integer(Seed),
    api_generate(Seed, Again),
    Result =@= Again.

%   O puzzle gerado, mandado de volta como estado, tem solução pela API.
test(generated_game_is_solvable_through_the_api) :-
    api_generate(2, Result),
    get_dict(game, Result, Game),
    get_dict(state, Game, StateDict),
    json_dict(StateDict, StateJson),
    api_solve(StateJson, Solution),
    get_dict(actions, Solution, Actions),
    replay(Actions, StateJson, Final),
    get_dict(status, Final, won).

test(invalid_seed) :-
    api_generate("abc", Text),
    api_generate(1.5, Float),
    Text == invalid_seed,
    Float == invalid_seed.

test(generation_timeout, true(Result == search_timeout)) :-
    api_generate(1, 0.001, Result).

:- end_tests(api_generate).
