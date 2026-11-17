:- encoding(utf8).
/*  hint.pl: Dicas com explicação.

    A dica é o primeiro passo da solução mais curta de solve/2, mais uma
    frase que explica POR QUE esse passo. A explicação é calculada com o
    próprio move/4, então nunca afirma algo que o motor não confirme.

        $ swipl backend/prolog/hint.pl
        ?- state:puzzle(1, S), hint(S, Action-Reason).
*/
:- module(hint,
          [ hint/2,         % +State, -Action-Reason
            hint_dict/2     % +State, -Dict
          ]).
:- use_module(library(lists)).
:- use_module(state).
:- use_module(engine).
:- use_module(solver).

%!  hint(+State, -Hint) is semidet.
%
%   Hint é Action-Reason: a próxima ação e o motivo, em texto. Falha se a
%   partida terminou ou não há solução dentro do limite de turnos.
hint(State, Action-Reason) :-
    solve(State, [Action | Rest]),
    length(Rest, Remaining),
    Total is Remaining + 1,
    why(Action, State, Why),
    format(string(Reason), "~w Caminho mais curto: ~d jogada(s).", [Why, Total]).

%!  hint_dict(+State, -Dict) is semidet.
%
%   Dict é _{action: ActionDict, reason: String}, pronto para o JSON da
%   rota /api/hint. O Python só repassa o dicionário.
hint_dict(State, _{action: ActionDict, reason: Reason}) :-
    hint(State, Action-Reason),
    action_dict(Action, ActionDict).

/* =========================================================================
   EXPLICAÇÕES
   ========================================================================= */

why(wait, State, Why) :-
    unsafe_steps(State, Dirs),
    Dirs \== [],
    !,
    findall(Name, ( member(Dir, Dirs), dir_name(Dir, Name) ), Names),
    atomic_list_concat(Names, ' ou ', Text),
    format(string(Why),
           "Espere um turno: andar para ~w terminaria o turno em casa ameaçada.",
           [Text]).
why(wait, _State, "Espere um turno: as muralhas precisam se mover antes de você avançar.").
why(step(Dir), _State, Why) :-
    dir_name(Dir, Name),
    format(string(Why),
           "Ande para ~w: é o próximo passo do caminho mais curto até a saída.",
           [Name]).
why(push(Dir), State, Why) :-
    dir_name(Dir, Name),
    once(move(State, push(Dir), _, Events)),
    (   memberchk(archer_removed(_), Events)
    ->  format(string(Why),
               "Empurre para ~w: o arqueiro é esmagado contra uma muralha ou outro arqueiro.",
               [Name])
    ;   format(string(Why),
               "Empurre para ~w: o arqueiro sai do lugar e deixa de ameaçar o caminho.",
               [Name])
    ).
why(rewrite(wall-reflect), _State,
    "Reescreva as muralhas para refletir: a flecha vira e pode atingir outro arqueiro.").
why(rewrite(wall-block), _State,
    "Reescreva as muralhas para bloquear: elas voltam a ser escudo contra as flechas.").
why(rewrite(push-single), _State,
    "Reescreva o empurrão para 1 casa: o arqueiro não vai além do ponto desejado.").
why(rewrite(push-double), _State,
    "Reescreva o empurrão para 2 casas: o arqueiro será empurrado mais longe.").

%   Direções em que andar agora terminaria o turno em casa ameaçada.
unsafe_steps(State, Dirs) :-
    findall(Dir,
            ( move(State, step(Dir), _, Events),
              memberchk(game_lost(threatened), Events) ),
            Dirs).

dir_name(up, 'cima').
dir_name(down, 'baixo').
dir_name(left, 'a esquerda').
dir_name(right, 'a direita').
