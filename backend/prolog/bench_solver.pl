:- encoding(utf8).

/*  bench_solver.pl: Mede o comportamento de solve/2.

    Para rodar:
        $ swipl -g bench -t halt backend/prolog/bench_solver.pl

    Para cada caso, mostra o tamanho da solução (ou "sem solução"), o
    número de inferências (passos de dedução do Prolog, que não dependem da
    máquina) e o tempo de CPU. Os casos sem solução são o pior cenário: a
    busca precisa esgotar todas as profundidades até o limite de turnos.
*/

:- module(bench_solver, [bench/0]).

:- use_module(library(lists)).
:- use_module(library(statistics)).
:- use_module(state).
:- use_module(solver).

%!  bench_case(?Name, -State) is nondet.
bench_case(Name, State) :-
    puzzle(Id, Phase, State),
    format(atom(Name), 'fase ~d (~w)', [Id, Phase]).
bench_case('guardas (busca funda)', State) :-
    guards_state(State).
bench_case('portão (exige espera)', State) :-
    gate_state(State).
bench_case('tabuleiro vazio, limite 10', State) :-
    new_state(5-0, 0-5, [], [], 10, State).
bench_case('barreira fixa, limite 12', State) :-
    barrier([], 12, State).
bench_case('barreira fixa, limite 20', State) :-
    barrier([], 20, State).
bench_case('barreira fixa, limite 40', State) :-
    barrier([], 40, State).
bench_case('barreira + 2 muralhas, limite 20', State) :-
    barrier([wall(4-1, right), wall(3-4, up)], 20, State).
bench_case('barreira + 2 muralhas, limite 40', State) :-
    barrier([wall(4-1, right), wall(3-4, up)], 40, State).
bench_case('barreira + 4 muralhas, limite 40', State) :-
    barrier([wall(4-1, right), wall(3-4, up), wall(5-3, left), wall(3-0, down)],
            40, State).

%   Guardas: duas muralhas cercam o cavaleiro e duas cercam a saída. O
%   caminho direto teria 10 passos, mas elas o fecham; a menor solução tem
%   13 jogadas, com uma espera e um passo para trás.
guards_state(State) :-
    new_state(5-0, 0-5,
              [wall(4-0, up), wall(5-1, right), wall(1-5, down), wall(0-4, left)],
              [], 16, State).

%   Portão: cinco muralhas fecham a linha 2 e deixam uma única brecha, que
%   anda para a esquerda a cada dois turnos. A saída está a 5 passos, mas é
%   preciso esperar a brecha: a menor solução tem 10 jogadas.
gate_state(State) :-
    new_state(5-0, 0-0,
              [wall(2-0, right), wall(2-1, right), wall(2-2, right),
               wall(2-3, right), wall(2-4, right)],
              [], 14, State).

%   Uma linha inteira de muralhas separa o cavaleiro da saída para sempre.
barrier(ExtraWalls, Limit, State) :-
    findall(wall(2-Col, right), between(0, 5, Col), Row),
    append(Row, ExtraWalls, Walls),
    new_state(5-0, 0-0, Walls, [], Limit, State).

%!  bench is det.
bench :-
    format("~w~t~36| ~w~t~14+ ~w~t~14+ ~w~n",
           [caso, resultado, inferencias, 'tempo (s)']),
    forall(bench_case(Name, State), report(Name, State)).

report(Name, State) :-
    call_time(( solve(State, Actions) -> Solved = true ; Solved = false ), Time),
    (   Solved == true
    ->  length(Actions, Length),
        format(atom(Result), "~w jogadas", [Length])
    ;   Result = 'sem solucao'
    ),
    get_dict(inferences, Time, Inferences),
    get_dict(cpu, Time, Cpu),
    format("~w~t~36| ~w~t~14+ ~D~t~14+ ~3f~n", [Name, Result, Inferences, Cpu]).
