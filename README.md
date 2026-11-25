# Castelo Inquieto — Divisão do trabalho entre os integrantes

Este documento organiza as responsabilidades do grupo no desenvolvimento do **Castelo Inquieto**, projeto final de Paradigmas de Programação com Prolog e Elm.

A divisão considerou a dificuldade técnica, as dependências entre as partes e os critérios de avaliação, de modo que cada integrante teve uma entrega principal, participou dos testes e consegue explicar o código sob sua responsabilidade. Os títulos abaixo indicam a área que cada pessoa liderou; algumas tarefas foram compartilhadas, e a contribuição detalhada por pessoa, com os commits, está na seção 10 do `RELATORIO.md`.

---

## 1. Resumo do projeto

O jogo é um puzzle de turnos em um tabuleiro 6x6. O jogador controla um cavaleiro que precisa chegar à saída, considerando muralhas móveis, arqueiros, decretos que alteram as regras do castelo e uma sombra (Eco) que espelha seus passos.

Em cada turno, o jogador realiza uma ação disponível: andar, esperar, empurrar um arqueiro ou reescrever um decreto. Depois da ação, as muralhas e a sombra se movimentam e as ameaças são recalculadas. O jogador perde se terminar o turno em uma casa ameaçada ou na mesma casa da sombra, e vence ao alcançar a saída dentro do limite de turnos. Há seis fases feitas à mão e um gerador que sorteia puzzles com solução.

- **Prolog:** representa o estado do jogo, aplica as regras, verifica ameaças e procura soluções.
- **Elm:** representa o domínio da aplicação, controla os estados da interface e apresenta o tabuleiro e os eventos.
- **Python/FastAPI:** faz somente a comunicação HTTP/JSON entre o Elm e o Prolog. Não deve concentrar regras do jogo.

## 2. Divisão de responsabilidades

### Limírio Correia Guimarães — Prolog: estado, movimentação e resolvedor

**Responsabilidade principal:** construir o estado do jogo, implementar a movimentação básica e desenvolver a busca que encontra uma sequência de ações para vencer.

**Tarefas:**

- Definir a representação do estado: posição do cavaleiro, saída, muralhas, arqueiros, decretos ativos e turno atual.
- Criar predicados auxiliares para validar posições, verificar limites do tabuleiro e identificar casas ocupadas.
- Implementar as ações básicas `Andar` e `Esperar`.
- Implementar o movimento das muralhas: deslocamento de uma casa por turno e inversão da direção ao atingir um limite ou obstáculo, conforme as regras definidas pelo grupo.
- Definir, junto a quem cuida das mecânicas táticas, a assinatura de `move/3` e a ordem das etapas de um turno. O predicado deve relacionar estado, ação e novo estado.
- Implementar `solve/2` usando busca em profundidade iterativa ou outra estratégia acordada pelo grupo, retornando uma sequência de ações que leve à vitória.
- Evitar ciclos e estados repetidos durante a busca e definir um limite de profundidade adequado aos puzzles 6x6.
- Criar testes PLUnit para movimentação, limites do tabuleiro, espera, deslocamento das muralhas, casos de bloqueio e puzzles básicos solucionáveis.
- Medir o comportamento da busca nos puzzles escolhidos e registrar limitações relevantes.

**Entregas esperadas:**

- Módulo Prolog responsável pela representação do estado, movimentação básica e busca.
- Testes PLUnit da camada básica e de `solve/2`.
- Descrição das decisões de representação do estado e da estratégia de busca para o relatório.

**Critério de conclusão:** os movimentos básicos funcionam isoladamente no `swipl` e `solve/2` encontra uma sequência válida nos puzzles básicos sem entrar em ciclos nos casos testados.

### Pedro Henrique Ferreira (@PedroHhenriq) — Prolog: arqueiros, ameaças e mecânicas especiais

**Responsabilidade principal:** implementar as regras táticas que tornam os puzzles interessantes e integrá-las ao motor de movimentação e à busca.

**Tarefas:**

- Implementar a trajetória das flechas: o arqueiro atira em linha reta até encontrar a primeira muralha ou o limite aplicável.
- Implementar `threatens/2` ou predicado equivalente para determinar quais casas estão ameaçadas no estado atual.
- Implementar os efeitos dos decretos das muralhas: bloquear ou refletir a flecha.
- Implementar a reescrita de decretos, incluindo a validação dos decretos disponíveis.
- Implementar a ação `Empurrar`, incluindo o deslocamento de um ou dois espaços conforme o decreto ativo e a eliminação do arqueiro quando ele for empurrado contra uma muralha ou outro inimigo.
- Integrar as ameaças ao resultado do turno: derrota ao terminar em uma casa ameaçada e vitória ao alcançar a saída dentro do limite.
- Implementar `hint/2`, aproveitando `solve/2` para devolver a próxima ação sugerida e uma justificativa compreensível.
- Trabalhar junto a quem cuida do estado e da movimentação para que as regras especiais sejam chamadas pelo mesmo fluxo de transição, sem criar uma segunda versão do estado.
- Criar testes PLUnit para flechas, bloqueios, reflexões, reescrita, empurrões, eliminação de arqueiros, vitória, derrota e dicas.

**Entregas esperadas:**

- Módulo Prolog das mecânicas táticas e especiais.
- Implementação de `hint/2` e testes PLUnit correspondentes.
- Explicação, para o relatório, de como as relações lógicas determinam ameaças e ações válidas.

**Critério de conclusão:** as mecânicas especiais funcionam em conjunto com `move/3` e `solve/2`, e possuem testes para situações válidas e inválidas.

**Observação:** `count_solutions/3` e `generate/2` são extensões, iniciadas depois que o resolvedor, a dica, os puzzles manuais e a integração principal ficaram estáveis. Essas extensões ficaram a cargo de quem cuidou da geração (ver a seção de Atyrson, abaixo).

### Pedro Henrique Braga de Morais — Elm: domínio, tipos, API e a ponte Python/FastAPI

**Responsabilidade principal:** modelar o domínio do jogo em Elm, definir como os dados da API são convertidos para tipos seguros e manter a ponte Python que liga o frontend ao Prolog.

**Tarefas:**

- Criar ou adaptar `Castle.elm` para representar posições, direções, cavaleiro, muralhas, arqueiros, decretos, ações e estado da partida.
- Utilizar _custom types_ para representar ações, decretos e situações do jogo, evitando combinações inválidas de `Bool` e valores soltos.
- Implementar funções puras para consultas locais do domínio, como verificar se uma posição está dentro do tabuleiro e preparar a previsão do próximo turno. Essa previsão serve à interface; o Prolog continua sendo a autoridade para validar e aplicar a jogada.
- Definir, junto à dupla do Prolog, os tipos Elm que correspondem ao estado, às ações e aos eventos do Prolog.
- Criar ou adaptar `Api.elm` com os tipos de requisição, comandos HTTP e decoders JSON para estado, solução, dica e eventos.
- Tratar respostas malformadas com `Result`/`Maybe` e mensagens de erro explícitas, sem ocultar falhas usando valores padrão genéricos.
- Implementar a ponte Python com Janus e FastAPI (`prolog.py` e `main.py`), expondo os predicados Prolog como rotas HTTP e mantendo o Python pequeno, só como camada de integração — as regras ficam no Prolog.
- Criar exemplos de JSON válidos e inválidos para validar os decoders, e os testes da API/integração.
- Documentar as decisões de modelagem funcional e as fronteiras entre domínio puro e comunicação HTTP.

**Entregas esperadas:**

- `Castle.elm` com o modelo de domínio e funções puras.
- `Api.elm` com os tipos, decoders e comandos HTTP.
- Rotas FastAPI e a ponte Janus (`prolog.py`, `main.py`) funcionais, com testes de API/integração.
- Exemplos de dados usados para testar os decoders.

**Critério de conclusão:** o domínio compila, os tipos representam explicitamente as regras principais, a API converte corretamente respostas válidas e inválidas para valores Elm, e o jogo conversa de ponta a ponta com o Prolog.

### Vinicius Castelo Ferreira — Elm: Arquitetura Elm e controle da partida

**Responsabilidade principal:** controlar o fluxo da aplicação, as interações do jogador e as transições entre as fases do jogo.

**Tarefas:**

- Implementar a estrutura `Model`, `Msg`, `update`, `subscriptions` e a inicialização em `Main.elm`.
- Controlar as fases da partida, por exemplo: jogo parado, partida em andamento, escolha de decreto, animação, vitória e derrota.
- Tratar as mensagens do usuário: selecionar uma casa, andar, esperar, empurrar, escolher um decreto, pedir dica e reiniciar a partida.
- Conectar as mensagens e comandos definidos em `Api.elm` aos eventos da interface.
- Impedir ações durante a animação e impedir a escolha de decretos que não estejam disponíveis.
- Controlar a sequência de eventos retornados pelo Prolog para que a interface os apresente na ordem correta.
- Tratar carregamento, sucesso e falha das requisições sem deixar a aplicação em um estado inconsistente.
- Coordenar com o domínio Elm e a interface as assinaturas das mensagens e as propriedades necessárias para a renderização.

**Entregas esperadas:**

- `Main.elm` com Model, Msg, update, subscriptions e fluxo de partida.
- Controle da fila/ordem dos eventos e das fases de jogo.
- Registro das decisões da Arquitetura Elm para o relatório.

**Critério de conclusão:** os principais fluxos da partida são controlados pela Arquitetura Elm e não é possível executar ações incompatíveis com a fase atual.

### Vinicius Angelo de Brito Vieira — Elm: interface visual e animações

**Responsabilidade principal:** construir a apresentação visual do jogo e animar os eventos de cada turno no tabuleiro.

**Tarefas:**

- Criar os componentes visuais do tabuleiro 6x6, cavaleiro, saída, muralhas, arqueiros, indicadores de ameaça e painel de decretos.
- Criar ou adaptar `View.elm` (ou separar componentes equivalentes) para manter a renderização organizada e independente da lógica de domínio.
- Implementar o estilo visual em `style.css`, mantendo as classes e os componentes organizados.
- Apresentar visualmente os eventos controlados pela Arquitetura Elm: movimento do cavaleiro, deslocamento de muralhas, disparo de flechas, remoção de arqueiros, alteração de decreto, vitória e derrota.
- Alinhar com a dupla do Prolog e com o domínio Elm o formato JSON de entrada e saída.
- Reunir as instruções gerais para instalar, executar e testar o projeto em uma máquina limpa.

**Entregas esperadas:**

- Componentes visuais e `style.css`.
- `View.elm` ou módulos equivalentes de apresentação.
- Instruções de execução.

**Critério de conclusão:** o usuário consegue iniciar uma partida, executar ações pela interface, receber o resultado do Prolog e visualizar os eventos sem precisar executar consultas manualmente.

### Atyrson Souto da Silva — Prolog e Elm: geração de puzzles e fases extras

**Responsabilidade principal:** as extensões de análise e geração — contar soluções, gerar puzzles com solução a partir de uma semente e as fases manuais extras.

**Tarefas:**

- Implementar `count_solutions/3` (`analysis.pl`): contar os planos vencedores de tamanho mínimo até um teto.
- Implementar `generate/2` (`generator.pl`): sortear tabuleiros a partir de uma semente e aceitar o primeiro que tem solução, não é trivial e tem poucas soluções mínimas; parte dos puzzles ganha uma sombra.
- Expor a geração como `GET /api/generate`, com decoder e botão de "puzzle aleatório" no Elm.
- Criar as fases manuais 4 ("O Espelho da Muralha") e 5 ("O Escudo Empurrado"), com arqueiros, e seus testes pela API.
- Escrever os testes de `generate/2` e `count_solutions/3`.

**Critério de conclusão:** o gerador devolve puzzles jogáveis e reproduzíveis por semente, e `count_solutions/3` casa com o solver nos puzzles de teste.

### Vitor Valerio Hoffmann — Mecânica Sombra/Eco e interface

**Responsabilidade principal:** a mecânica da sombra (Eco) de ponta a ponta e o polimento dos controles e da animação da interface.

**Tarefas:**

- Implementar a sombra no Prolog: o campo `Shadow` no estado, `move_shadow/4` (`tactics.pl`) que espelha o passo do cavaleiro e a derrota por contato (`game_lost(caught)`) no `engine.pl`.
- Levar a sombra ao Elm: o campo no domínio, o decoder/encoder e o desenho da sombra no tabuleiro.
- Criar a fase 6 ("A Sombra") e os testes da mecânica nas três camadas.
- Reorganizar os controles da partida em blocos e corrigir a animação do turno (as peças deixaram de pular ao destino antes de deslizar).

**Critério de conclusão:** a sombra funciona de ponta a ponta, tem fase jogável e testes, e a interface anima o turno sem o salto.

### 2.1 Equilíbrio esperado

O grupo tem sete integrantes: cinco cobrem o núcleo (duas pessoas no Prolog, três no Elm/integração) e duas cuidam das extensões (geração e a mecânica da sombra). As responsabilidades foram agrupadas para que todos tenham implementação, testes e documentação — não apenas tarefas auxiliares.

| Integrante                     | Núcleo principal                                             |
| ------------------------------ | ------------------------------------------------------------ |
| Limírio Correia Guimarães      | Estado, movimentação básica, muralhas e busca Prolog         |
| Pedro Henrique Ferreira        | Arqueiros, ameaças, decretos, empurrão e dicas Prolog        |
| Pedro Henrique Braga de Morais | Domínio Elm, decoders/API e a ponte Python/FastAPI           |
| Vinicius Castelo Ferreira      | Arquitetura Elm, controle da partida e sequência de eventos  |
| Vinicius Angelo de Brito Vieira                | Interface Elm, animações e CSS                               |
| Atyrson Souto da Silva         | Geração de puzzles, contagem de soluções e fases 4 e 5       |
| Vitor Valerio Hoffmann         | Mecânica Sombra/Eco (Prolog e Elm), fase 6 e polimento da UI |

A contribuição real de cada pessoa, com os commits, está na seção 10 do `RELATORIO.md`.

---

## 3. Como as partes devem se comunicar

Este é o contrato que a API serve hoje. Quem manda nele é o Prolog: a conversão entre termos e JSON fica em `state_dict/2`, `action_dict/2` e `event_dict/2` (`backend/prolog/state.pl`), e as respostas são montadas em `backend/prolog/api.pl`. O Python só repassa o JSON, e o Elm o lê em `frontend/src/Api.elm`. Os exemplos abaixo saíram da API, com a fase 1 ("O Empurrão Decisivo"); onde aparece `"..."`, o trecho foi encurtado.

### 3.1 Formato do estado

Linhas e colunas vão de `0` a `5`, e a linha `0` fica no alto do tabuleiro.

```json
{
  "knight": { "row": 2, "col": 1 },
  "exit": { "row": 2, "col": 4 },
  "walls": [{ "row": 2, "col": 3, "direction": "up" }],
  "archers": [{ "row": 2, "col": 2, "direction": "up" }],
  "decrees": { "wall": "block", "push": "single" },
  "turn": 0,
  "limit": 4,
  "status": "playing"
}
```

- `direction`: `up`, `down`, `left` ou `right`.
- `decrees.wall`: `block` (muralhas bloqueiam flechas) ou `reflect` (refletem).
- `decrees.push`: `single` (empurrão de 1 casa) ou `double` (de 2).
- `status`: `playing`, `won` ou `lost`.
- `turn` e `limit` são inteiros a partir de `0`.
- Arqueiro eliminado sai da lista `archers`; não há campo de situação.
- `shadow`: a casa da sombra (`{ row, col }`), quando a fase usa o Eco. A chave é opcional e só aparece quando há sombra; sem ela, o estado não traz o campo (como nos exemplos acima).

Toda resposta que traz um estado o embrulha num `game`, junto com o que a tela precisa para desenhar o turno sem repetir regra:

```json
{
  "state": { "...": "o estado acima" },
  "threats": [
    { "row": 0, "col": 2 },
    { "row": 1, "col": 2 }
  ],
  "actions": [
    { "type": "wait" },
    { "type": "push", "direction": "right" },
    { "type": "rewrite", "decree": { "type": "push", "effect": "double" } },
    { "type": "rewrite", "decree": { "type": "wall", "effect": "reflect" } },
    { "type": "step", "direction": "down" },
    { "type": "step", "direction": "left" },
    { "type": "step", "direction": "up" }
  ]
}
```

`threats` são as casas que alguma flecha atinge. `actions` são as jogadas que o Prolog aceita nesse estado; fica vazia quando a partida acabou.

### 3.2 Formato das ações

```json
{ "type": "step", "direction": "up" }
{ "type": "wait" }
{ "type": "push", "direction": "right" }
{ "type": "rewrite", "decree": { "type": "wall", "effect": "reflect" } }
```

Em `rewrite`, o decreto é `wall` (com `block` ou `reflect`) ou `push` (com `single` ou `double`).

### 3.3 Resposta de uma jogada

`POST /api/move` devolve o `game` depois da jogada e os eventos do turno, na ordem em que aconteceram. No exemplo, o cavaleiro empurra para a direita o arqueiro, que bate na muralha e é eliminado; depois a muralha anda. Hoje a tela mostra os eventos em ordem; eles serão usados nas animações do turno.

```json
{
  "game": { "...": "o game depois da jogada, no formato acima" },
  "events": [
    { "type": "archer_removed", "at": { "row": 2, "col": 2 } },
    {
      "type": "wall_moved",
      "from": { "row": 2, "col": 3 },
      "to": { "row": 1, "col": 3 }
    }
  ]
}
```

| Evento             | Campos                                                                           |
| ------------------ | -------------------------------------------------------------------------------- |
| `knight_moved`     | `from`, `to`                                                                     |
| `knight_waited`    | nenhum                                                                           |
| `wall_moved`       | `from`, `to`                                                                     |
| `wall_bounced`     | `at`, `direction` (a nova direção)                                               |
| `arrow_fired`      | `from` (o arqueiro), `path` (as casas que a flecha percorre até o cavaleiro)     |
| `archer_pushed`    | `from`, `to`                                                                     |
| `archer_removed`   | `at`                                                                             |
| `shadow_moved`     | `from`, `to` (a sombra espelhou o passo do cavaleiro)                            |
| `decree_rewritten` | `decree` (`{type, effect}`)                                                      |
| `game_won`         | nenhum                                                                           |
| `game_lost`        | `reason`: `threatened`, `turn_limit` ou `caught` (a sombra alcançou o cavaleiro) |

O `status` da partida fica em `game.state.status`.

### 3.4 Rotas

| Rota                | Corpo               | Resposta                                                                                                                                   |
| ------------------- | ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| `GET /api/puzzles`  | nenhum              | lista de `{id, name, game}`, uma por fase de `puzzle/3`, em que `name` é o nome da fase                                                    |
| `POST /api/move`    | `{state, action}`   | `{game, events}`                                                                                                                           |
| `POST /api/solve`   | `{state}`           | `{actions}`, o plano mais curto a partir desse estado                                                                                      |
| `POST /api/hint`    | `{state}`           | `{action, reason}`, a próxima jogada e o motivo, em português                                                                              |
| `GET /api/generate` | `?seed=N`, opcional | `{seed, game}`, um puzzle com solução sorteado por `generate/2`; a mesma semente devolve o mesmo puzzle, e sem `seed` o Prolog sorteia uma |

Toda recusa volta com status 422 e `{"detail": "<mensagem em português>"}`: estado ou ação malformados, jogada ilegal, partida já encerrada, puzzle sem solução, busca ou geração que passou de 10 s, semente que não é inteira ou gerador que não achou puzzle com solução. Por exemplo, andar para a direita no começo da fase 1 (o arqueiro ocupa a casa) devolve `{"detail": "Essa jogada não é permitida neste estado."}`.

`generate/2` (`backend/prolog/generator.pl`) sorteia tabuleiros e só aceita um quando `solve/2` encontra solução, a menor solução é mais longa que a distância entre o cavaleiro e a saída, e `count_solutions/3` (`backend/prolog/analysis.pl`) conta no máximo 100 soluções mínimas. O limite de turnos é a menor solução mais 3.

---

## 4. Prioridade de implementação

O projeto deve ser desenvolvido em camadas. A próxima camada só deve começar quando a anterior estiver jogável e testada.

| Prioridade                              | Camada             | O que precisa funcionar                                                                                                                                                                         |
| --------------------------------------- | ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 — Essencial                           | Base               | Tabuleiro 6x6, cavaleiro, saída, muralhas móveis, arqueiros de direção fixa, andar, esperar, cálculo de ameaças, vitória/derrota e fluxo básico na interface.                                   |
| 2 — Essencial para a identidade do jogo | Decretos           | Reescrever o comportamento das muralhas e aplicar a nova regra nos turnos seguintes.                                                                                                            |
| 3 — Importante, mas pode ser cortada    | Empurrar           | Empurrar arqueiros e eliminá-los quando atingirem muralha ou outro inimigo.                                                                                                                     |
| 4 — Extra (implementado)                | Eco                | A sombra espelha o passo do cavaleiro (anda na direção oposta) e encostar nela é derrota. Está na fase 6, "A Sombra" (`puzzle/3`), e no motor em `move_shadow/4` (`backend/prolog/tactics.pl`). |
| 5 — Extra                               | Contagem e geração | `count_solutions/3` e `generate/2`; podem ser substituídos pelos seis puzzles manuais previamente testados.                                                                                     |

**Ordem de corte se o prazo apertar:** Eco → Empurrar → `count_solutions/3` → `generate/2`.

Não cortem os testes da camada básica, a integração ou a capacidade de demonstrar uma partida completa. É melhor entregar poucos puzzles que funcionam do que muitas mecânicas incompletas.

---

## 5. Testes e critérios de conclusão do grupo

Cada integrante é responsável por testar a própria parte. Além disso, todos devem participar dos testes integrados.

### Testes Prolog

- O arquivo Prolog carrega no `swipl` sem avisos relevantes.
- Há testes PLUnit para movimentos válidos e inválidos.
- Há testes para o movimento das muralhas e para o cálculo de ameaças.
- Há testes para cada decreto e para o empurrão, caso implementado.
- Há testes para puzzle solucionável, sem solução e para os casos especiais previstos.
- `solve/2` não entra em ciclos nos puzzles de demonstração.

### Testes Elm

- `elm make` compila sem erros.
- `elm-format` foi aplicado.
- Os tipos representam explicitamente ações, decretos e fases da partida.
- Não é possível executar uma ação durante a animação.
- Respostas inválidas ou falhas HTTP são apresentadas ao usuário, sem travar a aplicação.

### Teste integrado

O grupo deve conseguir demonstrar, no mínimo:

1. iniciar um dos puzzles manuais;
2. andar e esperar;
3. observar a movimentação das muralhas e a atualização das ameaças;
4. reescrever um decreto;
5. vencer ou perder uma partida;
6. solicitar uma dica, se `hint/2` estiver integrado.

Se o empurrão estiver implementado, incluam também uma demonstração dessa mecânica.

---

## 6. Relatório e apresentação

O relatório não deve ficar sob responsabilidade exclusiva de um integrante. Cada pessoa escreve a parte correspondente ao código que desenvolveu e todos revisam o documento final.

| Integrante                     | Contribuição principal para o relatório                                                    |
| ------------------------------ | ------------------------------------------------------------------------------------------ |
| Limírio Correia Guimarães      | Representação do estado, movimentação básica, movimento das muralhas, `solve/2` e testes.  |
| Pedro Henrique Ferreira        | Ameaças, arqueiros, decretos, empurrão, `hint/2` e testes das mecânicas.                   |
| Pedro Henrique Braga de Morais | Tipos Elm, domínio puro, decoders JSON, comunicação HTTP e a ponte Python/FastAPI.         |
| Vinicius Castelo Ferreira      | Arquitetura Elm, estados da aplicação, mensagens, fluxo da partida e controle dos eventos. |
| Vinicius Angelo de Brito Vieira                | Componentes visuais, animações, CSS e instruções de execução.                              |
| Atyrson Souto da Silva         | `count_solutions/3`, `generate/2`, a rota de geração e as fases 4 e 5.                     |
| Vitor Valerio Hoffmann         | A mecânica Sombra/Eco (Prolog e Elm), a fase 6 e o polimento da interface.                 |

Cada integrante também deve:

- registrar sua contribuição real na seção de participação do grupo;
- escrever sua reflexão individual sobre o uso de Prolog e Elm;
- declarar corretamente o uso de ferramentas de IA, conforme as instruções do relatório;
- revisar as referências a `arquivo:linha` da sua parte;
- conseguir explicar o código que desenvolveu ou revisou.

Na apresentação de até 15 minutos, todos devem falar. Uma divisão possível é reservar aproximadamente 2 minutos para cada integrante e deixar o restante para a demonstração integrada e perguntas.

---

## 7. Combinados para manter a divisão justa

1. **Cada integrante implementa e testa.** Não vale considerar uma tarefa concluída apenas porque o código compila.
2. **A integração é compartilhada.** Quem cuida da ponte Python/FastAPI coordena a integração e os testes integrados, mas os demais ajudam a depurar problemas nas próprias partes.
3. **Não concentrem a documentação em uma pessoa.** Cada responsável documenta suas decisões, e quem cuida da interface reúne as instruções gerais de execução.
4. **Façam revisão cruzada.** A dupla do Prolog revisa junta a integração das regras e da busca; quem cuida do domínio e da Arquitetura Elm revisa os tipos e o fluxo; quem cuida da ponte verifica os contratos HTTP/JSON e a integração. Todos revisam o sistema completo.
5. **Avisem cedo sobre bloqueios.** Se uma tarefa depender de outra, combinem primeiro a assinatura dos predicados, os tipos Elm ou o JSON. Não esperem terminar tudo para integrar.
6. **Não adicionem extras antes do núcleo funcionar.** O gerador automático, o Eco e efeitos visuais elaborados vêm depois da partida básica completa.

## 8. Checklist final de entrega

- [ ] O projeto inicia seguindo as instruções do README.
- [ ] O Prolog carrega sem avisos relevantes.
- [ ] Os testes PLUnit passam.
- [ ] O Elm compila e está formatado com `elm-format`.
- [ ] Os testes da API passam.
- [ ] A partida pode ser jogada pela interface, sem consultas manuais no terminal.
- [ ] Os casos de borda prometidos no relatório foram testados.
- [ ] O Python contém apenas integração, sem regras centrais do jogo.
- [ ] O `RELATORIO.md` está preenchido e revisado por todos.
- [ ] A seção de uso de IA está declarada corretamente.
- [ ] A apresentação foi ensaiada e respeita o limite de 15 minutos.
- [ ] Cada integrante consegue explicar as partes que desenvolveu.
- [ ] O validador do repositório não aponta erros.

---

## 9. Observação sobre a divisão

Esta divisão partiu de uma proposta inicial baseada na descrição do Castelo Inquieto e na estrutura do repositório-modelo, e foi ajustada conforme o grupo trabalhou. A contribuição real de cada integrante, com os commits, está na seção 10 do `RELATORIO.md`.
