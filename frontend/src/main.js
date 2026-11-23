// Ponto de entrada JavaScript. O Vite começa por aqui (veja index.html).
// Escolha UM dos dois estilos (as classes são as mesmas nos dois):
//   style.css          visual completo: temas próprios, fontes, gradientes,
//                      animações e várias técnicas de CSS moderno
//   style-simples.css  visual minimalista, quase só com @apply do Tailwind;
//                      um ponto de partida mais fácil de entender e modificar
import "./style.css";
import "./style-castelo.css";
// import "./style-simples.css";

// O vite-plugin-elm permite importar um módulo Elm como se fosse JS: ele
// compila src/Main.elm e recompila a cada alteração (hot reload).
import { Elm } from "./Main.elm";

// Tema inicial: a última escolha do jogador (guardada no localStorage do
// navegador) ou, na primeira visita, a preferência do sistema operacional.
const THEME_KEY = "castelo-theme";
const savedTheme = localStorage.getItem(THEME_KEY);
const systemIsDark = window.matchMedia("(prefers-color-scheme: dark)").matches;
const darkTheme = savedTheme ? savedTheme === "dark" : systemIsDark;

// `flags` é entregue à função `init` do Elm (veja o tipo Flags em Main.elm).
Elm.Main.init({
  node: document.getElementById("app"),
  flags: { darkTheme },
});

// Setas e Espaço são atalhos do jogo (src/Keys.elm), mas o navegador também
// rola a página com elas. O Elm recebe as teclas por Browser.Events.onKeyDown,
// que não consegue cancelar esse comportamento; por isso o cancelamento fica
// aqui. Os filtros repetem os de Keys.toCommand: fora de campos de
// formulário, sem Ctrl/Cmd/Alt, e o Espaço continua clicando o botão em foco.
const SCROLL_KEYS = new Set(["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", " "]);
const FORM_FIELDS = new Set(["INPUT", "TEXTAREA", "SELECT"]);
window.addEventListener("keydown", (event) => {
  const tag = event.target.tagName;
  const isShortcut =
    SCROLL_KEYS.has(event.key) &&
    !FORM_FIELDS.has(tag) &&
    !(event.ctrlKey || event.metaKey || event.altKey) &&
    !(event.key === " " && tag === "BUTTON");
  if (isShortcut) {
    event.preventDefault();
  }
});

// Guarda a escolha quando o botão de tema muda. Ouvimos o evento no
// `document` inteiro ("delegação de eventos") porque o checkbox é criado pelo
// Elm e pode ser recriado a qualquer momento.
//
// Isto poderia ser feito com uma PORT do Elm (um canal de mensagens entre Elm
// e JavaScript), mas para algo tão simples o JavaScript sozinho basta.
document.addEventListener("change", (event) => {
  if (event.target.matches(".theme-controller")) {
    localStorage.setItem(THEME_KEY, event.target.checked ? "dark" : "light");
  }
});
