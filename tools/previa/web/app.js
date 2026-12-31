// Prévia da interface no navegador. Usa os números gerados pelo código real do BandKit
// (tools/previa/web/dados). Não há rede aqui além de ler esses arquivos locais.
//
// Recarregamento automático: o servidor (tools/previa/servidor.py) informa uma "versão" dos
// arquivos; quando ela muda, a página recarrega sozinha e mantém a aba e o cenário.

const ABAS = [
  { id: "hoje", titulo: "Hoje", icone: "◉" },
  { id: "sono", titulo: "Sono", icone: "☾" },
  { id: "saude", titulo: "Saúde", icone: "♥" },
  { id: "atividade", titulo: "Atividade", icone: "↗" },
  { id: "perfil", titulo: "Perfil", icone: "●" },
];

const CENARIOS = [
  "typicalDay", "poorSleep", "goodRecovery", "lowActivity",
  "longHistory", "noData", "bandDisconnected",
];

const PERIODOS = [
  { id: "week", titulo: "7 dias" },
  { id: "month", titulo: "30 dias" },
];

const ESTAGIOS = [
  { id: "awake", titulo: "Acordado", cor: "var(--acordado)" },
  { id: "rem", titulo: "REM", cor: "var(--rem)" },
  { id: "light", titulo: "Leve", cor: "var(--leve)" },
  { id: "deep", titulo: "Profundo", cor: "var(--profundo)" },
];

const estado = {
  cenario: "typicalDay",
  aba: "hoje",
  periodo: "week",
  tema: "escuro",
  selecionado: {},
  ...lerEstadoSalvo(),
};

const dadosPorCenario = {};

// MARK: Utilidades

function lerEstadoSalvo() {
  try {
    return JSON.parse(sessionStorage.getItem("previa-estado")) || {};
  } catch (_) {
    return {};
  }
}

function salvarEstado() {
  try {
    sessionStorage.setItem("previa-estado", JSON.stringify(estado));
  } catch (_) {
    // Sem armazenamento, a prévia continua funcionando; só não lembra a aba após recarregar.
  }
}

function esc(texto) {
  return String(texto ?? "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

const num = (n) => Number(n).toLocaleString("pt-BR");

function dur(minutos) {
  const m = Math.round(minutos);
  return `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")} min`;
}

const dataCurta = (iso) => `${iso.slice(8, 10)}/${iso.slice(5, 7)}`;

function dataLonga(iso) {
  const texto = new Date(`${iso}T12:00:00`).toLocaleDateString("pt-BR", {
    weekday: "long", day: "numeric", month: "long",
  });
  return texto.charAt(0).toUpperCase() + texto.slice(1);
}

function indiceSelecionado(grupo, total) {
  const i = estado.selecionado[grupo];
  return Number.isInteger(i) && i >= 0 && i < total ? i : total - 1;
}

async function carregarTodos() {
  await Promise.all(CENARIOS.map(async (id) => {
    const resposta = await fetch(`dados/${id}.json`, { cache: "no-store" });
    dadosPorCenario[id] = await resposta.json();
  }));
}

// MARK: Gráficos (SVG desenhado aqui, sem bibliotecas)

const W = 340;
const H = 150;
const BASE = 18;
const TOPO = 8;

function rotulosDoEixo(rotulos) {
  const n = rotulos.length;
  const passo = Math.max(1, Math.ceil(n / 7));
  let s = "";
  rotulos.forEach((texto, i) => {
    if (i % passo !== 0 && i !== n - 1) return;
    const x = (i + 0.5) * (W / n);
    s += `<text class="eixo" x="${x.toFixed(1)}" y="${H - 4}" text-anchor="middle">${esc(texto)}</text>`;
  });
  return s;
}

function barras({ valores, rotulos, meta, cor, grupo, titulo }) {
  const n = valores.length;
  const teto = Math.max(meta || 0, ...valores, 1) * 1.08;
  const passo = W / n;
  const largura = Math.max(2, passo * 0.62);
  const sel = indiceSelecionado(grupo, n);
  let s = `<svg class="grafico" style="--cor:${cor}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(titulo)}">`;
  if (meta) {
    const y = TOPO + (H - BASE - TOPO) * (1 - meta / teto);
    s += `<line class="meta" x1="0" x2="${W}" y1="${y.toFixed(1)}" y2="${y.toFixed(1)}"/>`;
  }
  valores.forEach((v, i) => {
    const altura = (H - BASE - TOPO) * (v / teto);
    const x = i * passo + (passo - largura) / 2;
    const y = H - BASE - altura;
    const apagada = i === sel ? "" : " apagada";
    s += `<rect class="barra${apagada}" x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="${largura.toFixed(1)}" height="${Math.max(altura, 1).toFixed(1)}" rx="3"/>`;
  });
  // Áreas de toque mais largas que as barras, para o dedo acertar a coluna inteira.
  valores.forEach((_, i) => {
    s += `<rect data-acao="selecionar" data-grupo="${grupo}" data-indice="${i}" x="${(i * passo).toFixed(1)}" y="0" width="${passo.toFixed(1)}" height="${H}" fill="transparent"/>`;
  });
  s += rotulosDoEixo(rotulos);
  return s + "</svg>";
}

function faixa({ pontos, cor, grupo, titulo }) {
  const minimo = Math.min(...pontos.map((p) => p.minimo)) * 0.95;
  const maximo = Math.max(...pontos.map((p) => p.maximo)) * 1.05;
  const n = pontos.length;
  const passo = W / n;
  const y = (v) => TOPO + (H - BASE - TOPO) * (1 - (v - minimo) / (maximo - minimo || 1));
  const x = (i) => (i + 0.5) * passo;
  const topo = pontos.map((p, i) => `${x(i).toFixed(1)},${y(p.maximo).toFixed(1)}`);
  const base = pontos.map((p, i) => `${x(i).toFixed(1)},${y(p.minimo).toFixed(1)}`).reverse();
  const linha = pontos.map((p, i) => `${x(i).toFixed(1)},${y(p.media).toFixed(1)}`);
  const sel = indiceSelecionado(grupo, n);
  let s = `<svg class="grafico" style="--cor:${cor}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(titulo)}">`;
  s += `<polygon class="faixa-area" points="${[...topo, ...base].join(" ")}"/>`;
  s += `<polyline class="linha-media" points="${linha.join(" ")}" fill="none"/>`;
  pontos.forEach((p, i) => {
    const marcado = i === sel ? " marcado" : "";
    s += `<circle class="ponto${marcado}" cx="${x(i).toFixed(1)}" cy="${y(p.media).toFixed(1)}" r="${i === sel ? 4.5 : 3}"/>`;
  });
  pontos.forEach((_, i) => {
    s += `<rect data-acao="selecionar" data-grupo="${grupo}" data-indice="${i}" x="${(i * passo).toFixed(1)}" y="0" width="${passo.toFixed(1)}" height="${H}" fill="transparent"/>`;
  });
  s += rotulosDoEixo(pontos.map((p) => dataCurta(p.dia)));
  return s + "</svg>";
}

// MARK: Componentes

function segmentos(opcoes, atual, acao) {
  return `<div class="segmentos" role="group">` + opcoes.map((o) =>
    `<button data-acao="${acao}" data-${acao}="${o.id}" aria-pressed="${o.id === atual}">${esc(o.titulo)}</button>`
  ).join("") + `</div>`;
}

function estagiosHTML(estagios) {
  const total = ESTAGIOS.reduce((soma, e) => soma + (estagios[e.id] || 0), 0) || 1;
  const barra = ESTAGIOS.map((e) =>
    `<span style="width:${(((estagios[e.id] || 0) / total) * 100).toFixed(2)}%;background:${e.cor}"></span>`
  ).join("");
  const legenda = ESTAGIOS.map((e) =>
    `<span><i style="background:${e.cor}"></i>${e.titulo} ${dur(estagios[e.id] || 0)}</span>`
  ).join("");
  return `<div class="estagios">${barra}</div><div class="legenda-estagios">${legenda}</div>`;
}

function tile(titulo, valor, unidade, classe) {
  return `<div class="cartao"><div class="rotulo">${esc(titulo)}</div>` +
    `<div class="numero ${classe}">${esc(valor)}</div><div class="nota">${esc(unidade)}</div></div>`;
}

function vazio(titulo, texto) {
  return `<div class="cartao vazio"><strong>${esc(titulo)}</strong>${esc(texto)}</div>`;
}

// MARK: Telas

function telaHoje(d) {
  const h = d.hoje;
  let s = `<h1>Hoje</h1><p class="sub">${esc(dataLonga(h.dia))}</p>`;
  if (h.vazio) {
    return s + vazio("Ainda não há dados", "Quando a pulseira sincronizar, as medições aparecem aqui.");
  }

  const r = h.recuperacao;
  s += `<div class="cartao"><h2>Recuperação</h2>`;
  if (r.estado === "pronto") {
    s += `<ul class="lista">` + r.sinais.map((sinal) =>
      `<li>${esc(sinal.titulo)}<span class="sub-item">${num(Math.round(sinal.valor))} · <span class="chip">${esc(sinal.posicao)}</span></span></li>`
    ).join("") + `</ul>`;
  } else if (r.estado === "aprendendo") {
    s += `<p class="nota">Aprendendo o seu habitual: ${r.dias} de ${r.necessarios} dias.</p>`;
  } else {
    s += `<p class="nota">Falta a última noite para comparar com o seu habitual.</p>`;
  }
  s += `<p class="nota">${esc(r.resumo)}</p></div>`;

  s += `<div class="cartao"><h2>Sono</h2>`;
  if (h.noite) {
    const n = h.noite;
    s += `<div class="linha"><span class="numero">${dur(n.minutosDormidos)}</span><span class="rotulo">dormidos</span></div>` +
      `<p class="nota">${n.inicio} → ${n.fim}${h.minutosHabituais ? ` · habitual ${dur(h.minutosHabituais)}` : ""}</p>` +
      estagiosHTML(n.estagios);
  } else if (h.noiteAnterior) {
    const n = h.noiteAnterior;
    s += `<p class="nota">A noite de hoje ainda não chegou. Última noite (${dataCurta(n.dia)}): ${dur(n.minutosDormidos)}.</p>`;
  } else {
    s += `<p class="nota">Nenhuma noite registrada.</p>`;
  }
  s += `</div>`;

  s += `<div class="grade-dois">` +
    tile("Coração agora", h.fcAtual ?? "—", "bpm", "cor-coracao") +
    tile("Repouso", h.fcRepouso ?? "—", "bpm", "cor-coracao") + `</div>`;
  s += `<div class="grade-dois">` +
    tile("Variabilidade", h.hrv ?? "—", "ms", "cor-variabilidade") +
    tile("Passos", num(h.atividade?.passos ?? 0), `de ${num(d.metas.passos)}`, "cor-atividade") + `</div>`;

  const passos = h.atividade?.passos ?? 0;
  const percentual = Math.min(100, Math.round((passos / d.metas.passos) * 100));
  s += `<div class="cartao"><h2>Meta de passos</h2><div class="linha"><span>${percentual}% da meta</span>` +
    `<span class="rotulo">${h.atividade ? `${h.atividade.distanciaKm.toFixed(1).replace(".", ",")} km` : ""}</span></div>` +
    `<div class="trilho"><span style="width:${percentual}%"></span></div></div>`;

  s += `<div class="cartao"><h2>Passos por hora</h2>` + barras({
    valores: h.passosPorHora,
    rotulos: h.passosPorHora.map((_, i) => `${i}h`),
    cor: "var(--atividade)",
    grupo: "hoje-hora",
    titulo: "Passos por hora",
  }) + leituraHora(h) + `</div>`;

  s += `<div class="cartao"><h2>Passos nos últimos 7 dias</h2>` + barras({
    valores: h.passosSemana.map((p) => p.valor),
    rotulos: h.passosSemana.map((p) => dataCurta(p.dia)),
    meta: d.metas.passos,
    cor: "var(--atividade)",
    grupo: "hoje-semana",
    titulo: "Passos na semana",
  }) + `<p class="nota">A linha tracejada é a meta de ${num(d.metas.passos)} passos.</p></div>`;

  s += `<div class="cartao"><h2>Destaques</h2>`;
  s += h.insights.length
    ? `<ul class="lista">` + h.insights.map((i) =>
        `<li>${esc(i.titulo)}<span class="sub-item">${esc(i.detalhe)}</span></li>`).join("") + `</ul>`
    : `<p class="nota">Nenhum destaque hoje.</p>`;
  return s + `</div>`;
}

function leituraHora(h) {
  const i = indiceSelecionado("hoje-hora", h.passosPorHora.length);
  return `<div class="leitura">${i}h – ${i + 1}h: <strong>${num(h.passosPorHora[i])}</strong> passos</div>`;
}

function telaSono(d) {
  const s = d.sono[estado.periodo];
  let html = `<h1>Sono</h1>` + segmentos(PERIODOS, estado.periodo, "periodo");
  if (!s.noites.length) return html + vazio("Sem noites neste período", "Nenhuma noite foi registrada.");

  html += `<div class="grade-dois">` +
    tile("Média por noite", s.mediaMinutos ? dur(s.mediaMinutos) : "—", `${s.noites.length} noites`, "cor-sono") +
    tile("Regularidade", s.regularidade?.classificacao ?? "—", "horário de dormir", "") + `</div>`;

  const grupo = `sono-${estado.periodo}`;
  const i = indiceSelecionado(grupo, s.noites.length);
  const noite = s.noites[i];
  html += `<div class="cartao"><h2>Minutos dormidos</h2>` + barras({
    valores: s.noites.map((n) => n.minutosDormidos),
    rotulos: s.noites.map((n) => dataCurta(n.dia)),
    meta: d.metas.minutosSono,
    cor: "var(--sono)",
    grupo,
    titulo: "Minutos dormidos por noite",
  }) + `<div class="leitura">${dataCurta(noite.dia)}: <strong>${dur(noite.minutosDormidos)}</strong>` +
    `<small>${noite.inicio} → ${noite.fim}</small></div>` +
    `<p class="nota">A linha tracejada é a meta de ${dur(d.metas.minutosSono)}.</p></div>`;

  html += `<div class="cartao"><h2>Estágios da noite</h2>${estagiosHTML(noite.estagios)}</div>`;
  return html;
}

function telaSaude(d) {
  const c = d.coracao[estado.periodo];
  const h = d.hoje;
  let html = `<h1>Saúde</h1>` + segmentos(PERIODOS, estado.periodo, "periodo");
  html += `<div class="grade-dois">` +
    tile("Agora", h.fcAtual ?? "—", "bpm", "cor-coracao") +
    tile("Repouso", h.fcRepouso ?? "—", "bpm", "cor-coracao") + `</div>`;

  if (!c.pontos.length) return html + vazio("Sem medições neste período", "Quando a pulseira sincronizar, os valores aparecem aqui.");

  const grupo = `coracao-${estado.periodo}`;
  const i = indiceSelecionado(grupo, c.pontos.length);
  const p = c.pontos[i];
  html += `<div class="cartao"><h2>Frequência cardíaca</h2>` + faixa({
    pontos: c.pontos,
    cor: "var(--coracao)",
    grupo,
    titulo: "Frequência cardíaca no período",
  }) + `<div class="leitura">${dataCurta(p.dia)}: média <strong>${p.media} bpm</strong>` +
    `<small>mínimo ${p.minimo} · máximo ${p.maximo} bpm</small></div></div>`;

  html += `<div class="cartao"><div class="linha"><span>Média do período</span><span class="numero">${c.media ?? "—"}</span></div>` +
    `<p class="nota">${num(c.medicoes)} medições em ${c.dias} dias. Mínimo ${c.minimo ?? "—"}, máximo ${c.maximo ?? "—"} bpm.</p></div>`;
  return html;
}

function telaAtividade(d) {
  const a = d.atividade[estado.periodo];
  let html = `<h1>Atividade</h1>` + segmentos(PERIODOS, estado.periodo, "periodo");
  html += `<div class="grade-dois">` +
    tile("Total de passos", num(a.totalPassos), `${a.dias.length} dias`, "cor-atividade") +
    tile("Média por dia", a.mediaPassos ? num(a.mediaPassos) : "—", "passos", "cor-atividade") + `</div>`;
  html += `<div class="cartao"><div class="linha"><span>Dias na meta</span>` +
    `<span class="numero">${a.diasNaMeta} de ${a.dias.length}</span></div></div>`;

  const grupo = `atividade-${estado.periodo}`;
  const i = indiceSelecionado(grupo, a.dias.length);
  const dia = a.dias[i];
  html += `<div class="cartao"><h2>Passos por dia</h2>` + barras({
    valores: a.dias.map((x) => x.passos),
    rotulos: a.dias.map((x) => dataCurta(x.dia)),
    meta: d.metas.passos,
    cor: "var(--atividade)",
    grupo,
    titulo: "Passos por dia",
  }) + `<div class="leitura">${dataCurta(dia.dia)}: <strong>${num(dia.passos)}</strong> passos` +
    `<small>${dia.distanciaKm.toFixed(1).replace(".", ",")} km · ${num(dia.energiaKcal)} kcal · ${dia.horasAtivas} h ativas</small></div></div>`;

  html += `<div class="cartao"><h2>Últimos dias</h2><ul class="lista">` +
    [...a.dias].reverse().slice(0, 7).map((x) =>
      `<li><div class="linha"><span>${dataCurta(x.dia)}</span><span>${num(x.passos)} passos</span></div></li>`
    ).join("") + `</ul></div>`;
  return html;
}

function telaPerfil(d) {
  let html = `<h1>Perfil</h1>`;
  html += `<div class="cartao"><h2>Cenário de demonstração</h2>` +
    CENARIOS.map((id) => {
      const c = dadosPorCenario[id].cenario;
      const ativo = id === estado.cenario;
      return `<button class="opcao" data-acao="cenario" data-cenario="${id}">` +
        `<span>${esc(c.titulo)}<small>${esc(c.resumo)}</small></span>` +
        (ativo ? `<span class="marca">✓</span>` : "") + `</button>`;
    }).join("") + `</div>`;

  html += `<div class="cartao"><h2>Aparência</h2>` +
    `<div class="segmentos" role="group">` +
    [["escuro", "Escuro"], ["claro", "Claro"]].map(([id, titulo]) =>
      `<button data-acao="tema" data-tema="${id}" aria-pressed="${estado.tema === id}">${titulo}</button>`
    ).join("") + `</div></div>`;

  html += `<div class="cartao"><h2>Sobre esta prévia</h2>` +
    `<p class="nota">Esta prévia mostra as telas com dados fictícios. Ela não se conecta à pulseira e não testa o Bluetooth. ` +
    `Os números vêm do mesmo código do app.</p></div>`;
  return html;
}

// MARK: Desenho e eventos

const TELAS = { hoje: telaHoje, sono: telaSono, saude: telaSaude, atividade: telaAtividade, perfil: telaPerfil };

function desenhar() {
  if (!dadosPorCenario[estado.cenario]) estado.cenario = "typicalDay";
  document.body.dataset.tema = estado.tema;
  const d = dadosPorCenario[estado.cenario];

  document.getElementById("faixa").innerHTML =
    `<span>Dados demonstrativos · ${esc(d.cenario.titulo)}</span>` +
    `<button class="botao-pequeno" data-acao="aba" data-aba="perfil">Trocar</button>`;

  const tela = document.getElementById("tela");
  const posicao = tela.scrollTop;
  tela.innerHTML = TELAS[estado.aba](d);
  tela.scrollTop = posicao;

  document.getElementById("abas").innerHTML = ABAS.map((a) =>
    `<button data-acao="aba" data-aba="${a.id}" ${a.id === estado.aba ? 'aria-current="page"' : ""}>` +
    `<span class="icone">${a.icone}</span>${a.titulo}</button>`
  ).join("");
}

document.addEventListener("click", (evento) => {
  const alvo = evento.target.closest("[data-acao]");
  if (!alvo) return;
  const acao = alvo.dataset.acao;
  if (acao === "aba") estado.aba = alvo.dataset.aba;
  else if (acao === "periodo") estado.periodo = alvo.dataset.periodo;
  else if (acao === "cenario") {
    estado.cenario = alvo.dataset.cenario;
    estado.selecionado = {};
  } else if (acao === "tema") estado.tema = alvo.dataset.tema;
  else if (acao === "selecionar") estado.selecionado[alvo.dataset.grupo] = Number(alvo.dataset.indice);
  salvarEstado();
  desenhar();
});

// MARK: Recarregamento automático (desenvolvimento)

let versaoConhecida = null;

async function vigiarArquivos() {
  try {
    const resposta = await fetch("/__versao", { cache: "no-store" });
    const versao = await resposta.text();
    if (versaoConhecida === null) versaoConhecida = versao;
    else if (versao !== versaoConhecida) {
      salvarEstado();
      location.reload();
      return;
    }
    setTimeout(vigiarArquivos, 800);
  } catch (_) {
    // Sem servidor de desenvolvimento (página aberta direto do disco): tenta de novo mais devagar.
    setTimeout(vigiarArquivos, 3000);
  }
}

(async function iniciar() {
  await carregarTodos();
  desenhar();
  vigiarArquivos();
})();
