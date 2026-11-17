/*  tactics.pl: Mecânicas táticas (arqueiros, ameaças, empurrão, decretos).

    VERSÃO PROVISÓRIA. Este arquivo existe para que o engine.pl e o
    solver.pl possam ser desenvolvidos e testados antes de as regras táticas
    ficarem prontas. O Integrante 2 substitui o corpo dos três predicados
    abaixo, MANTENDO os nomes e a ordem dos argumentos: é por eles que o
    engine.pl chama as regras táticas dentro do fluxo único do turno.

    Enquanto for provisório, o jogo se comporta assim:
      - nenhuma casa está ameaçada (ninguém perde por flecha);
      - empurrar e reescrever decreto nunca são jogadas válidas.
*/

:- module(tactics,
          [ threatened/2,       % +State, ?Pos
            apply_push/4,       % +Dir, +State0, -State, -Events
            apply_rewrite/4     % +Decree, +State0, -State, -Events
          ]).

%!  threatened(+State, ?Pos) is nondet.
%
%   Pos está na linha de tiro de algum arqueiro em State. O engine.pl
%   chama este predicado DEPOIS de mover as muralhas, com Pos igual à casa
%   do cavaleiro.
threatened(_State, _Pos) :-
    fail.

%!  apply_push(+Dir, +State0, -State, -Events) is semidet.
%
%   State é State0 depois de o cavaleiro empurrar o arqueiro vizinho na
%   direção Dir. Deve falhar quando o empurrão não é uma jogada válida.
%   Events é a lista de eventos gerados (archer_pushed/2, archer_removed/1).
apply_push(_Dir, _State0, _State, _Events) :-
    fail.

%!  apply_rewrite(+Decree, +State0, -State, -Events) is semidet.
%
%   State é State0 com o decreto Decree (um par Tipo-Efeito, como
%   wall-reflect) em vigor. Deve falhar quando o decreto já está ativo.
%   Events é a lista de eventos gerados (decree_rewritten/1).
apply_rewrite(_Decree, _State0, _State, _Events) :-
    fail.
