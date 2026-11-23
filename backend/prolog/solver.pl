/*  solver.pl: Busca de uma sequência de ações que vence a partida.

    A IDEIA
    -------
    Não há aqui um algoritmo que "sabe jogar". O que existe é a DEFINIÇÃO
    do que significa poder vencer:

        uma partida é winnable se já está vencida, ou se existe uma jogada
        que leva a uma partida winnable.

    O Prolog procura a jogada sozinho: move/3 com a ação livre propõe as
    jogadas uma a uma, e o backtracking desfaz as que não levam à vitória.

    BUSCA EM PROFUNDIDADE ITERATIVA
    -------------------------------
    O limite de turnos do próprio jogo serve de limite de profundidade.
    solve/2 pergunta: "se restasse só 1 turno, daria para vencer?". Depois
    "e com 2 turnos?", "com 3?"... até o número de turnos que realmente
    restam. A primeira resposta positiva é, portanto, a solução MAIS CURTA.
    E como a profundidade tem um teto, a busca sempre termina, inclusive
    nos puzzles sem solução.

    Não é preciso contar a profundidade à mão: quando os turnos acabam, o
    engine.pl declara derrota e move/3 para de aceitar jogadas.

    CICLOS E ESTADOS REPETIDOS
    --------------------------
    Dois cuidados impedem trabalho infinito ou repetido:

      - Ciclos: cada jogada gasta um turno. Andar em círculos consome os
        turnos e termina em derrota; não existe caminho infinito.

      - Estados repetidos: caminhos diferentes chegam à mesma situação
        (direita+cima = cima+direita). A diretiva `:- table winnable/1`
        liga o TABLING: o Prolog guarda a resposta de cada estado na
        primeira vez que a calcula e, nas seguintes, consulta a tabela em
        vez de buscar de novo.

    Para a tabela reconhecer situações iguais, a busca renumera os turnos
    (veja rebase/2): o que decide se dá para vencer é a posição das peças e
    QUANTOS turnos restam, não o número do turno atual.

    COMO TESTAR NO TERMINAL
    -----------------------
        $ swipl backend/prolog/solver.pl
        ?- state:puzzle(3, S), solve(S, Actions).
        $ swipl -g bench -t halt backend/prolog/bench_solver.pl   % medições
*/

:- module(solver,
          [ solve/2,            % +State, -Actions
            count_solutions/3   % +State, +MaxLength, -Count
          ]).

:- use_module(library(aggregate)).
:- use_module(state).
:- use_module(engine).

%   Tabling de winnable/1 e de wins/2 (veja "Estados repetidos" acima).
:- table winnable/1.
:- table wins/2.

%!  solve(+State, -Actions) is semidet.
%
%   Actions é a menor sequência de ações que leva State à vitória. Falha
%   se não há como vencer dentro do limite de turnos, ou se a partida já
%   terminou.
%
%   between/3 gera as profundidades 1, 2, 3... até MaxDepth. Para cada uma,
%   with_turns_left/3 cria a mesma partida com apenas Depth turnos
%   restantes. A primeira que for winnable é mantida pelo corte, que impede
%   o Prolog de procurar soluções mais longas depois.
solve(State, Actions) :-
    state_status(State, playing),
    turns_left(State, MaxDepth),
    abolish_all_tables,          % esquece as tabelas de buscas anteriores
    between(1, MaxDepth, Depth),
    with_turns_left(State, Depth, ShortGame),
    winnable(ShortGame),
    !,
    winning_actions(ShortGame, Actions).

%!  winnable(+State) is semidet.
%
%   É possível vencer a partir de State com os turnos que restam nele.
%
%   Estados de derrota somem da busca sem nenhum teste explícito: eles não
%   são vitória (a primeira cláusula falha) e move/3 falha em partida
%   encerrada (a segunda cláusula falha).
winnable(State) :-
    state_status(State, won).
winnable(State) :-
    move(State, _Action, Next),
    rebase(Next, Rebased),
    winnable(Rebased).

%!  winning_actions(+State, -Actions) is det.
%
%   Reconstrói a sequência de ações. Só é chamado quando já se sabe que
%   State é winnable; por isso, a cada passo basta escolher uma jogada cujo
%   estado seguinte continue winnable. Essas perguntas já foram respondidas
%   durante a busca e estão na tabela, então aqui não há busca nova.
%
%   Os cortes fixam a primeira jogada que serve: uma solução basta.
winning_actions(State, []) :-
    state_status(State, won),
    !.
winning_actions(State, [Action | Actions]) :-
    move(State, Action, Next),
    rebase(Next, Rebased),
    winnable(Rebased),
    !,
    winning_actions(Rebased, Actions).


/* =========================================================================
   CONTAGEM DE SOLUÇÕES
   =========================================================================

   count_solutions/3 usa a mesma definição recursiva de winnable/1, mas em
   vez de perguntar "existe uma jogada que leva à vitória?" pergunta
   "quantas sequências levam à vitória?":

       numa partida vencida, há exatamente uma sequência (a vazia);
       nas outras, é a soma das sequências de cada estado seguinte.

   Uma partida perdida soma 0, porque move/3 não aceita mais jogadas. Com
   o tabling, cada estado é contado uma vez só, mesmo que muitos caminhos
   passem por ele: sem a tabela, a contagem cresceria exponencialmente.
*/

%!  count_solutions(+State, +MaxLength, -Count) is det.
%
%   Count é o número de sequências de ações DIFERENTES, com no máximo
%   MaxLength jogadas, que vencem a partida a partir de State. O limite de
%   turnos da partida também vale: se restam menos turnos que MaxLength,
%   valem os turnos que restam. Partida encerrada tem 0 soluções.
%
%   Com MaxLength igual ao tamanho da solução de solve/2, Count diz
%   quantas soluções MÍNIMAS existem: 1 significa um caminho único.
count_solutions(State, MaxLength, Count) :-
    must_be(nonneg, MaxLength),
    (   state_status(State, playing)
    ->  turns_left(State, Left),
        Depth is min(Left, MaxLength),
        (   Depth =:= 0
        ->  Count = 0               % sem jogadas, não há como vencer
        ;   abolish_all_tables,
            with_turns_left(State, Depth, ShortGame),
            wins(ShortGame, Count)
        )
    ;   Count = 0
    ).

%!  wins(+State, -Count) is det.
%
%   Count é o número de sequências que vencem State com os turnos que
%   restam nele. Os turnos restantes caem a cada jogada, então a recursão
%   nunca volta a um estado da própria pilha.
wins(State, Count) :-
    (   state_status(State, won)
    ->  Count = 1
    ;   aggregate_all(sum(C), next_wins(State, C), Count)
    ).

next_wins(State, Count) :-
    move(State, _Action, Next),
    rebase(Next, Rebased),
    wins(Rebased, Count).


/* =========================================================================
   TURNOS RESTANTES
   ========================================================================= */

%!  turns_left(+State, -Turns) is det.
turns_left(State, Turns) :-
    state_turn(State, Turn),
    state_limit(State, Limit),
    Turns is Limit - Turn.

%!  with_turns_left(+State0, +Turns, -State) is det.
%
%   State é State0 renumerado para estar no turno 0 de uma partida com
%   limite Turns. As peças, os decretos e a situação não mudam.
with_turns_left(State0, Turns, State) :-
    set_turn(State0, 0, State1),
    set_limit(State1, Turns, State).

%!  rebase(+State0, -State) is det.
%
%   Renumera os turnos sem mudar quantos restam: "turno 3 de 10" vira
%   "turno 0 de 7". Assim, duas situações com as mesmas peças e os mesmos
%   turnos restantes são o MESMO termo e ocupam uma só entrada na tabela,
%   não importa em que turno da partida apareceram.
rebase(State0, State) :-
    turns_left(State0, Turns),
    with_turns_left(State0, Turns, State).
