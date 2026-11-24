<!--
  TEMPLATE DO RELATÓRIO DE ENTREGA: Paradigmas de Programação

  Como usar:
  - Copie este arquivo para a raiz do repositório do grupo, com o nome
    RELATORIO.md, e preencha todas as seções.
  - Os textos entre <!- - e - -> (como este) são instruções. Eles não
    aparecem quando o arquivo é visualizado, mas APAGUE-OS antes de entregar.
  - Troque tudo o que estiver entre [colchetes].
  - Seja direto. Frases curtas e listas valem mais que parágrafos longos.
    Um relatório típico cabe em 4 a 8 páginas.
  - O relatório e o código são avaliados juntos. Sempre que possível,
    aponte para o código (arquivo e linha) em vez de descrevê-lo. Os
    critérios de avaliação estão em AVALIACAO.md.
  - ANTES DE ENTREGAR, rode o validador na raiz do repositório:

        uv run scripts/validar_entrega.py

    Ele confere a FORMA do relatório (comentários apagados, colchetes
    preenchidos, tabelas bem formadas, seções presentes, arquivos
    existentes), não o conteúdo. Corrija todos os ERROS apontados.
-->

# [Nome do projeto]

## 1. Identificação

<!--
  Os grupos têm de 3 a 7 pessoas (5, em média). A tabela abaixo tem 5
  linhas: adicione ou remova linhas conforme o tamanho do seu grupo, aqui e
  na seção 10. Os grupos podem misturar alunos das turmas das 14h e das 16h:
  indique a turma de CADA integrante.
-->

| Nome completo          | Matrícula | Turma (14h/16h) | Usuário GitHub  |
| ---------------------- | --------- | --------------- | --------------- |
| Vitor Valerio Hoffmann | 222006211 | [14h]           | @vitor-hoffmann |
| Atyrson Souto da Silva | 251005945 | [14h]           | @Atyrson        |
| [Nome]                 | [000000]  | [14h]           | [@usuario]      |
| [Nome]                 | [000000]  | [16h]           | [@usuario]      |
| [Nome]                 | [000000]  | [14h]           | [@usuario]      |

- **Nome do projeto:** [o mesmo do título acima]
- **Nome do grupo:** [um nome criativo, que não se repita na turma]
  <!--
    O nome do grupo identifica vocês nas planilhas de notas e na chamada
    para a apresentação. Não dá para validar se é único, então caprichem:
    "Grupo 3" vai colidir com o "Grupo 3" da outra turma.
  -->
- **Repositório:** [https://github.com/...]
- **Commit ou tag entregue:** [`a1b2c3d` ou `v1.0`]
  <!--
    O avaliador vai olhar exatamente esta versão. Para criar uma tag:
      git tag v1.0 && git push origin v1.0
  -->
- **Ponto de partida:** [template do Sudoku com ajustes | variante do Sudoku | outro jogo conhecido | remix original | jogo inventado]
  <!--
    Escolha UMA faixa. Ela define o ajuste de escopo da nota do grupo
    (AVALIACAO.md, seção 1.5). O professor confirma a faixa na apresentação.
  -->
- **Slides da apresentação oral:** [`docs/apresentacao.pdf` | link externo | não há]
  <!--
    No final do semestre, cada grupo faz uma apresentação oral de 15
    minutos. Slides são opcionais; se o grupo usar, coloque o arquivo no
    repositório (de preferência em PDF) e indique o caminho aqui.
  -->

## 2. Resumo

<!--
  De 3 a 5 linhas: o que o sistema faz, para quem, e qual problema o
  Prolog resolve nele. Quem ler só esta seção deve entender o projeto.
-->

[Resumo do projeto.]

![Captura de tela do sistema](docs/captura.png)

<!-- Uma ou duas capturas de tela da interface. Crie a pasta docs/ se precisar. -->

## 3. Como executar

**Requisitos** (com as versões que o grupo usou):

- SWI-Prolog 9.2 ou mais novo, com o comando `swipl` no PATH (usamos 10.0.2)
- Node.js 20.19 ou mais novo na série 20, ou 22.12 ou mais novo, com `npm` (usamos Node 24.21 e npm 11.19)
- uv, que instala sozinho o Python 3.11 ou mais novo (usamos uv 0.9.17 e Python 3.12)
- `make`
- um compilador C: Xcode Command Line Tools no macOS (`xcode-select --install`)
  ou `build-essential` no Debian/Ubuntu. O `janus-swi` só tem pacote pronto
  para Windows; no macOS e no Linux, o `uv sync` compila a extensão na hora.

O Elm 0.19.2, o `elm-format` e o `elm-test` são instalados pelo `npm` em
`frontend/node_modules`. Nada precisa ser instalado globalmente.

**Instalação e execução:**

Na raiz do repositório:

```sh
make install    # uv sync no backend e npm install no frontend (só na primeira vez)
make dev        # sobe o backend na porta 8000 e o frontend na 5173
```

Depois, abra http://localhost:5173, escolha um puzzle e jogue. A
documentação da API fica em http://localhost:8000/docs.

Sem `make`, use dois terminais:

```sh
# terminal 1
cd backend
uv sync
uv run fastapi dev app/main.py

# terminal 2
cd frontend
npm install
npm run dev
```

Se o `uv sync` falhar ao instalar o `janus-swi`, confira se `swipl --version`
funciona e se há um compilador C. Se o SWI-Prolog foi atualizado depois da
primeira instalação, o `janus-swi` guardado no cache ainda aponta para a
versão antiga. Para compilá-lo de novo, rode na pasta `backend`:

```sh
uv sync --reinstall-package janus-swi --no-binary-package janus-swi --no-cache
```

**Testes:**

```sh
make test           # tudo: PLUnit, pytest e elm-test
make test-prolog    # só o Prolog
make test-backend   # só a API, com o Prolog de verdade por trás
make test-elm       # só o Elm
```

Rode o `elm-test` por `make test-elm` ou `npm test`, não por `npx elm-test`:
o `npx` pode baixar uma versão que não funciona com o Elm 0.19.2.

**Testado em:** macOS 27.2 (Apple Silicon), no Chromium 156

## 4. Arquitetura

<!--
  Um diagrama simples (pode ser em texto) mostrando as partes do sistema e
  como elas se comunicam. Diga em uma frase a responsabilidade de cada parte.
-->

```
[Elm] --HTTP/JSON--> [Python] --janus--> [Prolog]
```

| Parte  | Responsabilidade | Arquivos principais    |
| ------ | ---------------- | ---------------------- |
| Prolog | [...]            | [`backend/prolog/...`] |
| Elm    | [...]            | [`frontend/src/...`]   |
| Python | [só integração]  | [`backend/app/...`]    |

## 5. Parte em Prolog

### 5.1 Predicados principais

<!--
  Os predicados mais importantes, com o local no código. Use a notação
  nome/aridade e indique entradas (+) e saídas (-), como na documentação
  do SWI-Prolog.
-->

| Predicado                                               | Local                                  | O que faz                                                                                                                                                                                                                                                       |
| ------------------------------------------------------- | -------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [`resolver(+Entrada, -Saida)`]                          | [`arquivo.pl:42`]                      | [...]                                                                                                                                                                                                                                                           |
| [...]                                                   | [...]                                  | [...]                                                                                                                                                                                                                                                           |
| `count_solutions(+State, +Max, -Count)`                 | `backend/prolog/analysis.pl`           | Conta, até `Max`, as soluções de tamanho mínimo. `generate/2` usa para descartar tabuleiros com muitas soluções.                                                                                                                                                |
| `generate(+Seed, -State)`                               | `backend/prolog/generator.pl:69`       | Gera e testa: sorteia tabuleiros a partir da semente e fica com o primeiro que `solve/2` resolve, que não é trivial e que tem no máximo 100 soluções mínimas.                                                                                                   |
| `puzzle(4, ?Name, -State)` e `puzzle(5, ?Name, -State)` | `backend/prolog/state.pl:421` e `:429` | O Espelho da Muralha: só se vence reescrevendo as muralhas para `reflect`. O Escudo Empurrado: só se vence empurrando um arqueiro. As duas têm solução mínima única, conferida por `audit.pl`.                                                                  |
| `move_shadow(+Action, +State0, -State, -Events)`        | `backend/prolog/tactics.pl:247`        | A sombra (Eco) espelha o passo do cavaleiro: anda na direção oposta e, nas outras ações, fica parada. `move/3` a chama no mesmo fluxo das demais mecânicas e `outcome/3` declara derrota (`game_lost(caught)`) quando ela termina o turno na casa do cavaleiro. |
| `puzzle(6, ?Name, -State)`                              | `backend/prolog/state.pl:438`          | A Sombra: ir reto encosta na sombra; a solução dá a volta e a prende na borda. Tem solução mínima única de 6 passos, conferida por `count_solutions/3`.                                                                                                         |

### 5.2 Conceitos do paradigma lógico utilizados

<!--
  Marque o que o projeto usa DE FATO e indique onde. Não é preciso usar
  tudo; é preciso explicar bem o que foi usado.
-->

- [ ] Fatos e regras como base de conhecimento: [onde]
- [ ] Unificação e casamento de padrões: [onde]
- [ ] Recursão (inclusive sobre listas): [onde]
- [ ] Backtracking e múltiplas soluções: [onde]
- [ ] `findall/3`, `bagof/3`, `setof/3` ou similares: [onde]
- [ ] Corte (`!`) ou negação (`\+`), e por que foram necessários: [onde]
- [ ] Programação por restrições (CLP(FD) ou outra): [onde]
- [ ] Predicados de ordem superior (`maplist`, `foldl`, `include`...): [onde]
- [ ] Outro: [...]

### 5.3 Trecho em destaque

<!--
  Escolha o trecho de Prolog de que o grupo mais se orgulha (ou o mais
  difícil). Cole o código e explique como ele funciona: o que é declarado,
  como o Prolog chega à resposta, e por que essa solução é "lógica" e não
  uma tradução de um algoritmo imperativo.
-->

```prolog
[trecho]
```

[Explicação.]

## 6. Parte em Elm

### 6.1 Modelo e mensagens

<!--
  Os tipos centrais do programa: o Model, o tipo Msg e os custom types do
  domínio. Explique as escolhas: por que um custom type e não um Bool, por
  que Maybe ou Result, etc.
-->

```elm
[type alias Model = ...]
[type Msg = ...]
```

A fase da partida é representada pelo custom type `Phase`: `Stopped`, `PlayingPhase`, `ChoosingDecree`, `Animating`, `WonPhase` e `LostPhase`. O Elm rejeita jogadas fora de `PlayingPhase`, decretos fora de `ChoosingDecree` e reinícios ou trocas de puzzle durante animações/requisições. `Remote` separa carregamento, sucesso e falha; `Result` preserva os erros HTTP; `pending` impede requisições concorrentes. `eventQueue` apresenta os eventos devolvidos pelo Prolog em ordem através de uma subscription temporal.

[Explicação das escolhas.]

### 6.2 Conceitos do paradigma funcional utilizados

- [ ] Arquitetura Elm (Model, update, view): [onde]
- [ ] Custom types e `case` exaustivo: [onde]
- [ ] `Maybe` e `Result` no lugar de null e exceções: [onde]
- [ ] Funções de ordem superior e aplicação parcial: [onde]
- [ ] Composição (`|>`, `>>`): [onde]
- [ ] Decoders e encoders JSON: [onde]
- [ ] Comandos e subscriptions (efeitos controlados): [onde]
- [ ] Imutabilidade e atualização de records: [onde]
- [ ] Outro: [...]

### 6.3 Trecho em destaque

```elm
[trecho]
```

[Explicação.]

## 7. Integração

<!--
  Curto: a parte Python não é avaliada. Liste as rotas ou a forma de
  comunicação e o formato dos dados trocados. Se o grupo não usou Python,
  explique como Elm e Prolog se comunicam.
-->

| Rota / chamada      | Entrada             | Saída          | Predicado Prolog                                                         |
| ------------------- | ------------------- | -------------- | ------------------------------------------------------------------------ |
| [`POST /api/...`]   | [...]               | [...]          | [`...`]                                                                  |
| `GET /api/generate` | `?seed=N`, opcional | `{seed, game}` | `api_generate/1,2` (`backend/prolog/api.pl:217`), que chama `generate/2` |

## 8. Testes e validação

<!--
  Como o grupo sabe que o sistema funciona? Testes automatizados (plunit,
  pytest, elm-test), roteiros de teste manual, casos de borda verificados.
-->

- [O que foi testado e como.]
- [Casos de borda considerados.]
- Fases 4 e 5 (`test_analysis.pl`): com `requires/2`, a 4 exige reescrever e a 5 exige empurrar; as duas têm solução mínima única. `test_integration.py` joga os dois pela API.
- Sombra/Eco (fase 6): `move_shadow/4` tem testes em `test_tactics.pl` (espelho, borda e muralha que a bloqueiam, ações que não a movem) e `test_engine.pl` (contato = derrota, ordem dos eventos). A fase tem solução mínima única de 6 passos (`test_analysis.pl`), e `test_integration.py` joga a fase pela API conferindo que a sombra se move.
- `generate/2` (`test_generator.pl`): para várias sementes, o puzzle tem solução dentro do limite, está bem formado, não é trivial e repete com a mesma semente. Pela API, um puzzle gerado é vencido seguindo as dicas.

## 9. Limitações e problemas conhecidos

<!--
  Seja honesto. Um problema conhecido e bem descrito vale mais que um
  problema escondido que o avaliador descobre sozinho.
-->

- [Limitação ou bug conhecido, e em que situação acontece.]
- [O que o grupo faria com mais tempo.]
- A geração costuma levar de 0,2 s a 5 s, mas uma semente chegou a 6,5 s nas medições. Se passar de 10 s, a API devolve "A busca demorou demais." e basta pedir outro puzzle. Os tabuleiros gerados são pequenos (até 10 jogadas na solução) para a busca caber nesse tempo.
- A mesma semente gera o mesmo puzzle só na mesma versão do SWI-Prolog, porque o sorteio depende do gerador aleatório dele.

## 10. Contribuição de cada integrante

<!--
  O que cada pessoa fez. Deve ser coerente com o histórico de commits do
  repositório. Todos os integrantes precisam concordar com esta tabela.
-->

| Integrante                             | Principais contribuições                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Vitor Valerio Hoffmann                 | Interface: reorganizou os controles da partida em blocos — Movimento, Ações especiais, Ajuda (`8518a13`) — e corrigiu a animação do turno, em que as peças pulavam ao destino antes de deslizar (`fdd6432`). Mecânica Sombra/Eco de ponta a ponta: o campo `Shadow` no estado (`78b4882`), `move_shadow/4` com derrota por contato no Prolog (`f4efd5f`), o modelo, o decoder e o desenho da sombra no Elm (`37cd548`), a fase 6 "A Sombra" (`e2cef41`) e a sincronia do README e do RELATORIO com as fases (`173400e`).                                                                                                                          |
| Atyrson Souto da Silva                 | Fases manuais 4 "O Espelho da Muralha" e 5 "O Escudo Empurrado", com arqueiros (`7f3690c`), jogadas pela API nos testes (`0c1f1ed`). Extras de análise e geração: `count_solutions/3` no solver (`5953d60`) e `generate/2`, que gera e testa puzzles solucionáveis a partir de uma semente (`f720cdd`), exposto como `GET /api/generate` (`730fd50`). No Elm: `Api.generate` e o decoder do puzzle gerado (`1c8121b`) e o botão de puzzle aleatório (`7c88453`). Documentou a rota no README (`04a8099`) e as extensões no relatório (`fb88399`), e ajustou a leitura UTF-8 em `test_api.py` (`0be5666`).                                         |
| Vinicius Vieira                        | Apresentação no Elm: desenho das peças, legenda, barra de turno e etiquetas de decreto (`e361c24`) e os eventos do último turno no tabuleiro (`ce04f25`); extração da renderização para `View.elm` (`33591cb`). Rejeição de turno e limite negativos no decoder (`d297ab8`), teste jogando partidas inteiras pela API (`e126230`) e a documentação de execução, testes e do contrato JSON (`533f104`, `740d9e4`, `887817c`).                                                                                                                                                                                                                      |
| Vinicius Castelo                       | Arquitetura Elm e controle da partida: o fluxo de fases e a ordem dos eventos no Main (`6067022`), o commit inicial do frontend (`81a88c8`) e um ajuste no JSON (`b9f7bf7`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| Pedro Henrique (@PedroHhenriq)         | Mecânicas táticas em Prolog: trajetória das flechas e ameaças (`224a60e`), fogo amigo de flechas refletidas (`682c217`), reescrita de decretos (`aee8b48`), empurrão de arqueiros (`a4cb040`), integração do fogo amigo no turno com `arrow_fired` (`fd57ad5`) e `hint/2` com justificativa (`a2107e0`). Fases nomeadas auditadas (`fad819a`) e seus títulos na API (`409412f`), com os helpers de turno no solver (`edf7d85`). Frontend: tabuleiro com pips, modo reflect e d-pad (`f439082`), tema medieval e sprites (`8ecb070`, `9cb4fde`), módulo de atalhos (`2f280d3`) e a ligação de teclas, desfazer e aplicar-dica no Main (`7a2970c`). |
| Pedro Braga                            | Domínio e comunicação no Elm: o módulo `Castle` com elm-test (`54a2f36`), o `Api` com decoders e encoders estritos e as fixtures (`49fc4ca`, `6454f96`) e a tela mínima do Castelo no lugar do Sudoku (`acec54f`). Backend: a fachada Prolog com testes de costura PLUnit (`c7da0ee`) e a exposição via FastAPI (`96d11d4`). Testes da API — fixtures do Elm, ameaças e derrota por flecha, eventos (`2721d89`, `16541e5`, `dd1285b`) — e correções em `requires/3` e nos atalhos (`427202a`, `b3e3950`).                                                                                                                                         |
| Limirio Guimarães (CBLimirioGuimaraes) | Base do núcleo em Prolog: a representação do estado, o motor de turnos e o solver (`d1aaeae`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |

<!--
  Além desta tabela, que é do grupo, cada integrante entrega uma avaliação
  360 graus individual no SEU repositório do GitHub Classroom, em
  avaliacao-360/<matricula>.md. Veja o modelo em avaliacao-360/TEMPLATE.md.
-->

## 11. Fontes, código de terceiros e uso de IA

<!--
  Declare tudo o que não foi escrito pelo grupo. Declarar não tira pontos;
  deixar de declarar pode anular o trabalho.
-->

**Código reaproveitado.** [Ex.: "Partimos do template do Sudoku. Mantivemos
a integração Python e a estrutura do frontend; o arquivo `x.pl` e os
módulos `Y.elm` e `Z.elm` foram escritos pelo grupo."]

**Referências.** [Livros, documentação, tutoriais, repositórios consultados.]

**Uso de ferramentas de IA.**

- **Faixa de uso no código:** [nenhum | pontual | auxiliar | intensivo]
  <!--
    nenhum: não usou. pontual: autocompletar, dúvidas, explicar erros.
    auxiliar: trechos gerados pela IA e revisados pelo grupo. intensivo: a
    IA escreveu a maior parte do código. Veja o efeito em AVALIACAO.md,
    seção 1.5. Não declarar anula o trabalho; declarar não tira pontos.
  -->

| Ferramenta          | Para que foi usada | Como o grupo verificou o resultado |
| ------------------- | ------------------ | ---------------------------------- |
| [Nome ou "nenhuma"] | [...]              | [...]                              |

## 12. Apresentação oral

<!--
  A apresentação tem 15 minutos e acontece no final do semestre. Uma
  divisão que costuma funcionar: 2 min de contexto, 5 min de demonstração
  do sistema funcionando, 6 min mostrando o código Prolog e Elm mais
  interessante, 2 min de limitações e aprendizados. Todos os integrantes
  devem falar.

  Preencha esta seção antes da apresentação.
-->

- **Slides:** [mesmo caminho indicado na seção 1, ou "não há"]
- **Roteiro:**

| Parte                       | Duração | Quem apresenta |
| --------------------------- | :-----: | -------------- |
| [Contexto e objetivo]       | [2 min] | [Nome]         |
| [Demonstração]              | [5 min] | [Nome]         |
| [Código Prolog]             | [3 min] | [Nome]         |
| [Código Elm]                | [3 min] | [Nome]         |
| [Limitações e aprendizados] | [2 min] | [Nome]         |

## 13. Reflexão sobre os paradigmas

<!--
  De 1 a 3 parágrafos. Perguntas que podem ajudar:
  - O que ficou mais simples em Prolog do que seria numa linguagem
    imperativa? E o que ficou mais difícil?
  - O que o compilador do Elm impediu que desse errado?
  - Como a forma de pensar mudou entre as duas linguagens?
-->

[Reflexão.]

---

<!--
  CHECKLIST ANTES DE ENTREGAR (apague esta seção depois de conferir)

  - [ ] `uv run scripts/validar_entrega.py` termina sem erros.
  - [ ] Todos os integrantes, com matrícula e turma, estão na seção 1.
  - [ ] O commit ou tag da seção 1 existe no repositório e é a versão final.
  - [ ] As instruções da seção 3 funcionam numa máquina sem nada instalado
        além dos requisitos listados.
  - [ ] Os locais indicados (arquivo:linha) conferem com o commit entregue.
  - [ ] As seções 10 e 11 foram revisadas por todo o grupo.
  - [ ] Se há slides, o arquivo está no repositório e o caminho da seção 1
        está certo.
  - [ ] Cada integrante entregou a própria avaliação 360 graus no seu
        repositório individual, em avaliacao-360/<matricula>.md.
  - [ ] Nenhum texto entre [colchetes] ou comentário de instrução sobrou.
-->
