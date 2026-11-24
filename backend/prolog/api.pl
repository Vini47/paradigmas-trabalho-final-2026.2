:- encoding(utf8).
/*  api.pl: Fachada entre a API HTTP e o núcleo do Castelo.

    O Python só chama os predicados deste módulo. Cada um recebe dicts (o
    que veio no JSON) e devolve OU um dict de resposta OU um único átomo de
    erro, sempre com sucesso (det). Assim o Python não precisa interpretar
    falhas: se o resultado é um átomo, é o código do erro.

    ERROS, na ordem em que são verificados
    --------------------------------------
        invalid_state    o dict do estado não passa em state_dict/2
        game_over        a partida decodificada não está em `playing`
        invalid_action   (só api_move) o dict da ação não passa em action_dict/2
        illegal_move     (só api_move) move/4 não aceita a ação
        unsolvable       (só solve/hint) não há solução dentro do limite
        search_timeout   (só solve/hint/generate) a busca passou do tempo permitido
        invalid_seed     (só generate) a semente não é um número inteiro
        generation_failed (só generate) nenhum tabuleiro sorteado foi aceito

    FORMA DA RESPOSTA
    -----------------
    Só dicts, listas, átomos, números e strings: o janus não sabe converter
    termos compostos (Linha-Coluna, step(up)) para Python. Por isso tudo
    passa por state_dict/2, action_dict/2 e event_dict/2.

        game    {state, threats, actions}
        move    {game, events}
        solve   {actions}
        hint    {action, reason}   (o dict de hint_dict/2, sem alteração)
        generate {seed, game}      (a semente que gera de novo o mesmo puzzle)

    `threats` e `actions` são calculados aqui, a partir do próprio motor:
    threatened/2 e move/3 com a ação livre. Ficam ordenados com sort/2
    sobre os TERMOS (posições por linha e coluna; wait < push < rewrite <
    step), antes da conversão, para a ordem ser estável.

    COMO TESTAR NO TERMINAL
    -----------------------
        $ swipl backend/prolog/api.pl
        ?- api_puzzles([P|_]), get_dict(game, P, G), get_dict(actions, G, A).
        ?- state:puzzle(1, S), state_dict(S, D), api_hint(D, H).
        ?- api_generate(42, G).
        $ swipl -g run_tests -t halt backend/prolog/test_api.pl
*/
:- module(api,
          [ game_dict/2,        % +State, -Game
            api_puzzles/1,      % -Puzzles
            api_move/3,         % +StateDict, +ActionDict, -Result
            api_solve/2,        % +StateDict, -Result
            api_solve/3,        % +StateDict, +Seconds, -Result
            api_hint/2,         % +StateDict, -Result
            api_hint/3,         % +StateDict, +Seconds, -Result
            api_generate/1,     % -Result
            api_generate/2,     % +Seed, -Result
            api_generate/3      % +Seed, +Seconds, -Result
          ]).
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(random)).
:- use_module(library(time)).
:- use_module(state).
:- use_module(engine).
:- use_module(tactics).
:- use_module(solver).
:- use_module(hint).
:- use_module(generator).

%   Tempo máximo (em segundos) de uma busca de solve/hint. Tem de ficar
%   ABAIXO do timeout de 15 s que frontend/src/Api.elm usa em solve/hint:
%   assim o normal é o Elm receber o 422 search_timeout com mensagem, e não
%   desistir antes por conta própria.
default_search_seconds(10).

/* =========================================================================
   1. O JOGO: ESTADO + AMEAÇAS + AÇÕES LEGAIS
   ========================================================================= */

%!  game_dict(+State, -Game) is det.
%
%   Game é _{state, threats, actions}. `threats` são as casas distintas
%   ameaçadas por flechas; `actions` são as ações distintas que move/3
%   aceita (vazio quando a partida terminou).
game_dict(State, _{state: StateDict, threats: Threats, actions: Actions}) :-
    state_dict(State, StateDict),
    threat_dicts(State, Threats),
    action_dicts(State, Actions).

threat_dicts(State, Dicts) :-
    findall(Row-Col, threatened(State, Row-Col), Cells),
    sort(Cells, Sorted),
    maplist(cell_dict, Sorted, Dicts).

cell_dict(Row-Col, _{row: Row, col: Col}).

%   Com a ação livre, move/3 enumera as jogadas válidas por backtracking.
%   Em partida encerrada ele falha, e o findall dá [].
action_dicts(State, Dicts) :-
    findall(Action, move(State, Action, _), Actions),
    sort(Actions, Sorted),
    maplist(action_dict, Sorted, Dicts).

%!  api_puzzles(-Puzzles) is det.
%
%   Puzzles é a lista de _{id, name, game}, um por fase, em ordem de id.
api_puzzles(Puzzles) :-
    findall(Id-phase(Name, State), puzzle(Id, Name, State), Pairs),
    keysort(Pairs, Sorted),
    maplist(puzzle_dict, Sorted, Puzzles).

puzzle_dict(Id-phase(Name, State), _{id: Id, name: Name, game: Game}) :-
    game_dict(State, Game).

/* =========================================================================
   2. JOGADA
   ========================================================================= */

%!  api_move(+StateDict, +ActionDict, -Result) is det.
%
%   Result é _{game, events} com o estado depois da jogada e os eventos do
%   turno, ou um átomo de erro (invalid_state, game_over, invalid_action,
%   illegal_move).
api_move(StateDict, ActionDict, Result) :-
    (   \+ state_dict(_, StateDict)
    ->  Result = invalid_state
    ;   state_dict(State, StateDict),
        \+ state_status(State, playing)
    ->  Result = game_over
    ;   \+ action_dict(_, ActionDict)
    ->  Result = invalid_action
    ;   state_dict(State, StateDict),
        action_dict(Action, ActionDict),
        (   once(move(State, Action, Next, Events))
        ->  game_dict(Next, Game),
            maplist(event_dict, Events, EventDicts),
            Result = _{game: Game, events: EventDicts}
        ;   Result = illegal_move
        )
    ).

/* =========================================================================
   3. SOLUÇÃO E DICA
   ========================================================================= */

%!  api_solve(+StateDict, -Result) is det.
%!  api_solve(+StateDict, +Seconds, -Result) is det.
%
%   Result é _{actions: [ActionDict]} (a solução mais curta) ou um átomo
%   de erro (invalid_state, game_over, unsolvable, search_timeout). A busca
%   para depois de Seconds segundos; api_solve/2 usa 10 s.
api_solve(StateDict, Result) :-
    default_search_seconds(Seconds),
    api_solve(StateDict, Seconds, Result).

api_solve(StateDict, Seconds, Result) :-
    search(StateDict, Seconds, solve, Outcome),
    (   Outcome = found(Actions)
    ->  maplist(action_dict, Actions, ActionDicts),
        Result = _{actions: ActionDicts}
    ;   Result = Outcome
    ).

%!  api_hint(+StateDict, -Result) is det.
%!  api_hint(+StateDict, +Seconds, -Result) is det.
%
%   Result é o dict _{action, reason} de hint_dict/2, ou um átomo de erro
%   (invalid_state, game_over, unsolvable, search_timeout).
api_hint(StateDict, Result) :-
    default_search_seconds(Seconds),
    api_hint(StateDict, Seconds, Result).

api_hint(StateDict, Seconds, Result) :-
    search(StateDict, Seconds, hint_dict, Outcome),
    (   Outcome = found(Dict)
    ->  Result = Dict
    ;   Result = Outcome
    ).

%!  search(+StateDict, +Seconds, +Pred, -Outcome) is det.
%
%   Decodifica o estado e chama call(Pred, State, Found) com limite de
%   tempo. Outcome é found(Found) ou um dos átomos invalid_state,
%   game_over, unsolvable, search_timeout. Só time_limit_exceeded é
%   capturado: qualquer outro erro é um bug e deve aparecer.
search(StateDict, Seconds, Pred, Outcome) :-
    (   \+ state_dict(_, StateDict)
    ->  Outcome = invalid_state
    ;   state_dict(State, StateDict),
        \+ state_status(State, playing)
    ->  Outcome = game_over
    ;   state_dict(State, StateDict),
        catch(call_with_time_limit(Seconds,
                                   (   call(Pred, State, Found)
                                   ->  Outcome = found(Found)
                                   ;   Outcome = unsolvable
                                   )),
              time_limit_exceeded,
              Outcome = search_timeout)
    ).

/* =========================================================================
   4. PUZZLE GERADO
   ========================================================================= */

%!  api_generate(-Result) is det.
%!  api_generate(+Seed, -Result) is det.
%!  api_generate(+Seed, +Seconds, -Result) is det.
%
%   Result é _{seed, game}: um puzzle de generate/2 com solução e a semente
%   que o gerou (mandar a mesma semente de novo devolve o mesmo puzzle).
%   Ou é um átomo de erro: invalid_seed, generation_failed, search_timeout.
%   Cada tabuleiro sorteado passa pelo solver, então a geração tem o mesmo
%   teto de tempo das buscas.
%
%   Sem semente, uma é sorteada. set_random(seed(random)) reinicia o
%   sorteio com uma fonte do sistema: sem isso, a semente nova dependeria
%   da semente do último puzzle gerado.
api_generate(Result) :-
    set_random(seed(random)),
    random_between(1, 999999, Seed),
    api_generate(Seed, Result).

api_generate(Seed, Result) :-
    default_search_seconds(Seconds),
    api_generate(Seed, Seconds, Result).

api_generate(Seed, Seconds, Result) :-
    (   \+ integer(Seed)
    ->  Result = invalid_seed
    ;   catch(call_with_time_limit(Seconds,
                                   (   generate(Seed, State)
                                   ->  game_dict(State, Game),
                                       Result = _{seed: Seed, game: Game}
                                   ;   Result = generation_failed
                                   )),
              time_limit_exceeded,
              Result = search_timeout)
    ).
