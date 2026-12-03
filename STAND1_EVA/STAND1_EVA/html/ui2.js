/* EVA Stand1 — interface nova.
   O usuário cria os ambientes e escolhe as cenas de cada um. Dados vêm do Ruby por
   window.kitEstado; ações voltam por window.sketchup.<callback>(json). Artes, Render IA,
   Predefinição e Logos ainda abrem a interface clássica na aba certa.
   O rodapé é o registro do que acontece: pendências, andamento da exportação e histórico. */
(function () {
  'use strict';

  var TIPO = { iso: 'ISO', planta: 'PLANTA', vista: 'VISTA', render: 'RENDER' };
  var ORDEM = ['iso', 'planta', 'vista', 'render'];
  var CAM  = { iso: 'isométrica', planta: 'topo', planta_torta: 'topo inclinado', vista: 'vista reta', vista_torta: 'vista inclinada', persp: 'perspectiva' };

  var S = {
    view: 'amb', amb: null, tab: 'cenas', ptab: 'kit', filter: '', cf: '', pick: {},
    tema: 'dark', dicas: true, sb: false, log: false, logTab: 'pend', ren: false, novo: false, conf: false,
    ks: null, projeto: '', versao: '', upd: null,
    act: { run: false, txt: '', pct: 0 }, hist: [], pend: null,
    pasta: '', larg: 3840, cotas: true, cotasP: true, niveis: false, expo: null, fila: [],
    fundo: 'white', corte: true, cortePct: 3, ia: false, linhas: 'finas',
    pl: null, plMsg: null, tomada: false
  };

  /* ---------- utilidades ---------- */
  function $(s, r) { return (r || document).querySelector(s); }
  function $$(s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); }
  function esc(s) { return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }
  function I(n, c) { return '<svg class="i ' + (c || '') + '"><use href="#i-' + n + '"/></svg>'; }
  function su(a, d) {
    try { if (window.sketchup && window.sketchup[a]) window.sketchup[a](d === undefined ? '' : d); } catch (e) {}
  }
  function acao(o) { su('kit_acao', JSON.stringify(o)); }
  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function hora() { var d = new Date(); return pad(d.getHours()) + ':' + pad(d.getMinutes()); }
  function log(k, t) { S.hist.unshift({ k: k, t: t, s: hora() }); if (S.hist.length > 60) S.hist.pop(); }
  function tira(s) { return String(s).replace(/^\s+|\s+$/g, ''); }
  function pastaDe(nome) { var n = tira(String(nome).replace(/[\\\/:*?"<>|]/g, '_')).replace(/[. ]+$/, ''); return n || '_'; }
  var toastT = null;
  function toast(msg) {
    var t = $('#toast'); if (!t) return;
    t.textContent = msg; t.classList.add('on');
    clearTimeout(toastT); toastT = setTimeout(function () { t.classList.remove('on'); }, 2600);
  }

  /* ---------- dados ---------- */
  function ambs() { return (S.ks && S.ks.ambientes) || []; }
  function todas() { return (S.ks && S.ks.cenas) || []; }
  function ambPorId(id) { var l = ambs(); for (var i = 0; i < l.length; i++) { if (l[i].chave === id) return l[i]; } return null; }
  function curAmb() { return ambPorId(S.amb); }
  function tem(a, t) { return a.cenas.some(function (c) { return c.tipo_sym === t; }); }
  function totalCenas() { return ambs().reduce(function (s, a) { return s + a.cenas.length; }, 0); }
  function soltas() { return todas().filter(function (c) { return !c.amb; }); }

  // Avisos do Ruby (texto curto) -> { k, t, d, sid? }
  function avs(a) {
    return (a.avisos || []).map(function (t) {
      if (t === 'vazio') return { k: 'warn', t: 'Sem cenas', d: 'Adicione as cenas deste ambiente na lista "Adicionar cenas".' };
      if (t === 'sem planta') return { k: 'warn', t: 'Sem planta', d: 'A largura, a profundidade e a área vêm da planta de topo.' };
      if (t === 'sem ISO') return { k: 'warn', t: 'Sem ISO', d: 'A altura geral vem da ISO.' };
      var m = /^"(.*)" inclinada (.*)$/.exec(t);
      if (m) return { k: 'warn', t: m[1] + ' inclinada ' + m[2], d: 'Ajuste a câmera para a vista reta: o corte e as medidas dependem disso.', cena: m[1] };
      m = /^"(.*)" não guarda a câmera$/.exec(t);
      if (m) return { k: 'warn', t: m[1] + ' não guarda a câmera', d: 'Marque "Câmera" nas propriedades da cena, senão ela sai do jeito que a tela estiver.', cena: m[1] };
      return { k: 'info', t: t, d: '' };
    });
  }
  function pronto(a) { return avs(a).length === 0; }
  function sidDaCena(a, nome) { for (var i = 0; i < a.cenas.length; i++) { if (a.cenas[i].nome === nome) return a.cenas[i].sid; } return null; }

  // Tudo o que pode estar faltando, para o rodapé.
  function pendencias() {
    var out = [];
    if (!S.ks) return out;
    if (!todas().length) out.push({ k: 'info', t: 'O modelo não tem cenas', d: 'Salve cenas no SketchUp e volte aqui.' });
    if (todas().length && !ambs().length) out.push({ k: 'warn', t: 'Nenhum ambiente criado', d: 'Crie um ambiente e escolha as cenas dele.', go: 'novo' });
    ambs().forEach(function (a) {
      avs(a).forEach(function (x) { out.push({ k: x.k, t: a.nome + ' · ' + x.t, d: x.d, amb: a.chave, sid: x.cena ? sidDaCena(a, x.cena) : null }); });
    });
    var sl = soltas().length;
    if (sl && ambs().length) out.push({ k: 'info', t: sl + (sl === 1 ? ' cena fora dos ambientes' : ' cenas fora dos ambientes'), d: 'Não vão para o kit. Tudo certo se for de propósito.' });
    if (ambs().length && !S.pasta) out.push({ k: 'warn', t: 'Pasta do kit não escolhida', d: 'Escolha onde gravar as imagens.', go: 'pasta' });
    return out;
  }
  function nPend() { return pendencias().filter(function (p) { return p.k === 'warn'; }).length; }

  /* ---------- renderização ---------- */
  function renderAll() {
    var app = $('#app');
    var ae = document.activeElement, focoId = null;
    if (ae && ae.getAttribute && ae.getAttribute('data-fid')) focoId = '[data-fid="' + ae.getAttribute('data-fid') + '"]';
    else if (ae && ae.id && /^(flt|cflt|novoIn)$/.test(ae.id)) focoId = '#' + ae.id;
    var pane = $('.pane'), navs = $('.navs'), lst = $('.act-list');
    var sp = pane ? pane.scrollTop : 0, sn = navs ? navs.scrollTop : 0, sl = lst ? lst.scrollTop : 0;
    var a = curAmb(), P = S.view === 'proj';
    app.className = 'app' + (S.dicas ? '' : ' no-tips');
    app.innerHTML =
      '<header class="top">' +
        '<button class="ib menu-btn" id="menuBtn" aria-label="Abrir ambientes">' + I('menu') + '</button>' +
        '<div class="logo">' + I('cube') + '</div><div class="brand">EVA <span>Stand1</span></div>' +
        (S.projeto ? '<div class="proj" title="' + esc(S.projeto) + '">' + I('folder') + '<span>' + esc(S.projeto) + '</span></div>' : '') +
        '<div class="sp"></div>' +
        '<button class="tipbtn" id="tipBtn" aria-pressed="' + S.dicas + '" title="Mostrar ou esconder as dicas (?)">' + I('bulb') + '<span>Dicas</span></button>' +
        '<button class="ib" id="themeBtn" aria-label="Alternar tema" title="Alternar tema">' + I(S.tema === 'dark' ? 'sun' : 'moon') + '</button>' +
        (S.versao ? '<button class="ver" id="verBtn" title="Procurar atualização">v' + esc(S.versao) + '</button>' : '') +
      '</header>' + banner() +
      '<div class="body">' +
        '<div class="scrim' + (S.sb ? ' on' : '') + '" id="scrim"></div>' +
        '<aside class="sidebar' + (S.sb ? ' open' : '') + '">' + sidebar() + '</aside>' +
        '<main class="main">' + (P ? projMain() : (a ? ambMain(a) : vazio())) + '</main>' +
      '</div>' + activity() + (window.EVAX ? window.EVAX.overlay() : '') + '<div class="toast" id="toast"></div>';
    bind();
    var np = $('.pane'), nn = $('.navs'), nl = $('.act-list');
    if (window.EVAX) window.EVAX.after();
    if (np) np.scrollTop = sp;
    if (nn) nn.scrollTop = sn;
    if (nl) nl.scrollTop = sl;
    if (focoId) { var f = $(focoId); if (f) { f.focus(); try { f.setSelectionRange(f.value.length, f.value.length); } catch (e) {} } }
  }

  function banner() {
    var u = S.upd; if (!u) return '';
    var msg;
    if (u.estado === 'baixando') msg = '<b>Baixando a atualização…</b>';
    else if (u.estado === 'ok') msg = '<b>Atualização instalada.</b> <span>Reinicie o SketchUp para concluir.</span>';
    else if (u.estado === 'falhou') msg = '<b>Não foi possível instalar.</b> <span>O download foi aberto no navegador.</span>';
    else msg = '<b>Nova versão ' + esc(u.versao) + ' disponível.</b> <span>' + esc((u.notas || '').slice(0, 140)) + '</span>';
    var btn = u.estado === 'novo' ? '<button class="btn pri sm" id="updGo">Atualizar</button>' : '';
    return '<div class="upd">' + I('info') + '<div class="tx">' + msg + '</div>' + btn +
           (u.estado === 'baixando' ? '' : '<button class="btn ghost sm" id="updNo">' + (u.estado === 'novo' ? 'Depois' : 'Fechar') + '</button>') + '</div>';
  }

  function vazio() {
    if (!S.ks) return '<div class="pane"><div class="empty">' + I('layers') + '<b>Lendo as cenas…</b></div></div>';
    if (!todas().length) return '<div class="pane"><div class="empty">' + I('layers') + '<b>Nenhuma cena no modelo</b><span>Salve cenas no SketchUp e volte aqui.</span></div></div>';
    return '<div class="pane"><div class="empty">' + I('layers') + '<b>Crie o primeiro ambiente</b>' +
      '<span>Dê um nome (ex.: KV, ARENA) e escolha as cenas que entram nele. Só o que estiver num ambiente vai para o kit.</span>' +
      '<div style="display:flex;gap:8px;margin-top:8px;flex-wrap:wrap;justify-content:center"><button class="btn pri" data-novo="1">＋ Novo ambiente</button>' +
      '<button class="btn ghost" id="sugBtn" title="Cria ambientes pelos nomes das cenas soltas (PLANTA ARENA → ARENA). Você revisa depois.">Sugerir pelos nomes</button></div></div></div>';
  }

  function sidebar() {
    var l = ambs(), f = S.filter.toLowerCase(), np = nPend();
    var itens = l.filter(function (a) { return !f || a.nome.toLowerCase().indexOf(f) >= 0; }).map(function (a) {
      var w = avs(a);
      return '<button class="nav' + (S.view === 'amb' && S.amb === a.chave ? ' on' : '') + '" data-amb="' + esc(a.chave) + '" title="' + esc(a.nome + (w.length ? ' · ' + w.map(function (x) { return x.t.toLowerCase(); }).join(', ') : '')) + '">' +
        '<span class="nm">' + esc(a.nome) + '</span><span class="cnt num">' + a.cenas.length + '</span>' +
        '<span class="st" aria-hidden="true"><i class="dot iso' + (tem(a, 'iso') ? ' on' : ' need') + '"></i><i class="dot planta' + (tem(a, 'planta') ? ' on' : ' need') + '"></i><i class="dot vista' + (tem(a, 'vista') ? ' on' : '') + '"></i></span></button>';
    }).join('');
    if (!itens) itens = '<p class="hint" style="padding:6px 10px;margin:0">' + (l.length ? 'Nenhum ambiente com esse nome.' : 'Nenhum ambiente ainda.') + '</p>';
    var novo = S.novo ? '<div class="novo-amb"><input class="inp" id="novoIn" placeholder="Nome do ambiente" aria-label="Nome do novo ambiente" maxlength="80"><span class="hint tip">Enter cria · Esc cancela</span></div>' : '';
    return '<div class="search">' + I('search') + '<input id="flt" type="search" placeholder="Filtrar ambientes" value="' + esc(S.filter) + '" aria-label="Filtrar ambientes"></div>' +
      '<div class="navs">' +
        '<button class="nav' + (S.view === 'proj' ? ' on' : '') + '" data-go="proj">' + I('cube') + '<span class="nm">Projeto</span>' +
          (np ? '<span class="chip nrm warn" title="Pendências">' + np + '</span>' : (l.length ? '<span class="chip nrm ok">' + I('check') + '</span>' : '')) + '</button>' +
        '<div class="sec"><span class="ov">Ambientes</span><span class="ov num">' + l.length + '</span></div>' + novo + itens +
      '</div>' +
      '<div class="side-f"><button id="novoBtn" data-novo="1">' + I('layers') + '<span style="flex:1;text-align:left;white-space:nowrap">Novo ambiente</span><span class="kbd">N</span></button></div>';
  }

  /* ----- ambiente ----- */
  function ambMain(a) {
    var tabs = [['cenas', 'layers', 'Cenas', a.cenas.length], ['artes', 'image', 'Artes', null], ['render', 'spark', 'Render IA', null], ['exp', 'export', 'Exportar', null]];
    var titulo = S.ren ? '<input class="inp" id="renIn" value="' + esc(a.nome) + '" aria-label="Novo nome do ambiente" style="font-size:22px;font-weight:700;height:42px;max-width:100%">'
                       : '<h1>' + esc(a.nome) + '</h1>';
    var tps = ORDEM.map(function (t) { var n = a.cenas.filter(function (c) { return c.tipo_sym === t; }).length; return n ? '<span class="chip ' + t + '">' + n + ' ' + TIPO[t] + '</span>' : ''; }).join('');
    return '<div class="mh"><div class="crumb"><span>Projeto</span>' + I('chev') + '<span>Ambientes</span></div>' +
      '<div class="mh-r"><div style="min-width:0">' + titulo +
        '<div class="meta"><span><b class="num">' + a.cenas.length + '</b> ' + (a.cenas.length === 1 ? 'cena' : 'cenas') + '</span>' + tps + '</div></div>' +
      '<div class="acts"><button class="btn" id="renBtn">Renomear</button>' +
        '<button class="btn ' + (S.conf ? 'danger' : 'ghost') + '" id="delBtn">' + (S.conf ? 'Confirmar exclusão' : 'Excluir') + '</button></div></div></div>' +
      '<nav class="tabs" role="tablist">' + tabs.map(function (t) {
        return '<button class="tab' + (S.tab === t[0] ? ' on' : '') + '" role="tab" aria-selected="' + (S.tab === t[0]) + '" data-tab="' + t[0] + '">' + I(t[1]) + t[2] + (t[3] != null ? '<span class="badge num">' + t[3] + '</span>' : '') + '</button>';
      }).join('') + '</nav><div class="pane">' + ({ cenas: tabCenas, artes: tabArtes, render: tabRender, exp: tabExp }[S.tab])(a) + '</div>';
  }

  function linhaCena(c, extra) {
    var sub = (c.pelo_nome ? 'tipo pelo nome' : 'tipo pela câmera') + (c.camera && CAM[c.camera] ? ' · câmera ' + CAM[c.camera] : '') + (c.inclinada ? ' · inclinada ' + c.inclinada + '°' : '');
    return '<span class="chip ' + c.tipo_sym + '">' + esc(c.tipo) + '</span>' +
      '<div style="min-width:0"><div class="t1" title="' + esc(c.nome) + '">' + esc(c.nome) + '</div><div class="t2">' + esc(sub) + (extra || '') + '</div></div>';
  }

  function tabCenas(a) {
    var h = '<div class="stack">';
    var w = avs(a).filter(function (x) { return x.k === 'warn' && x.t !== 'Sem cenas'; });
    if (w.length) h += '<div class="callout">' + I('alert') + '<div class="grow"><b>' + esc(w.map(function (x) { return x.t; }).join(' · ')) + '</b>' +
      '<p class="tip">' + esc(w[0].d) + '</p></div></div>';

    // cenas do ambiente
    h += '<section class="card"><div class="card-h"><h3>Cenas neste ambiente</h3><span class="hint tip">Duplo clique vai para a cena</span></div><div class="list">';
    if (!a.cenas.length) h += '<div class="empty" style="padding:22px 16px"><b>Nenhuma cena ainda</b><span>Marque as cenas na lista abaixo e clique em Adicionar.</span></div>';
    a.cenas.forEach(function (c) {
      h += '<div class="row" data-scene="' + esc(c.sid) + '" tabindex="0">' + linhaCena(c) +
        '<div class="end"><button class="ib" data-tirar="' + esc(c.sid) + '" title="Tirar deste ambiente" aria-label="Tirar deste ambiente">' + I('x') + '</button></div></div>';
    });
    h += '</div></section>';

    // adicionar
    var f = S.cf.toLowerCase();
    var lista = todas().filter(function (c) { return c.amb !== a.chave && (!f || c.nome.toLowerCase().indexOf(f) >= 0); });
    var marcadas = lista.filter(function (c) { return S.pick[c.sid]; }).length;
    h += '<section class="card"><div class="card-h"><h3>Adicionar cenas</h3><span class="hint">' + soltas().length + ' fora dos ambientes</span></div>' +
      '<div class="pick-bar"><div class="search sm">' + I('search') + '<input id="cflt" type="search" placeholder="Filtrar cenas" value="' + esc(S.cf) + '" aria-label="Filtrar cenas"></div>' +
      '<button class="btn sm ghost" id="pickAll"' + (lista.length ? '' : ' disabled') + '>' + (marcadas && marcadas === lista.length ? 'Desmarcar todas' : 'Marcar todas') + '</button>' +
      '<button class="btn sm pri" id="addBtn"' + (marcadas ? '' : ' disabled') + '>＋ Adicionar' + (marcadas ? ' ' + marcadas : '') + '</button></div><div class="list">';
    if (!lista.length) h += '<p class="hint" style="padding:12px 16px;margin:0">' + (f ? 'Nenhuma cena com esse nome.' : 'Todas as cenas do modelo já estão neste ambiente.') + '</p>';
    lista.forEach(function (c) {
      var dono = c.amb ? ambPorId(c.amb) : null;
      h += '<div class="row pick' + (S.pick[c.sid] ? ' sel' : '') + (dono ? ' outro' : '') + '" data-pick="' + esc(c.sid) + '" tabindex="0">' +
        '<span class="ck" aria-hidden="true">' + (S.pick[c.sid] ? I('check') : '') + '</span>' +
        linhaCena(c, dono ? ' · <b class="em">em ' + esc(dono.nome) + '</b>' : '') + '<span></span></div>';
    });
    h += '</div></section>';
    return h + '</div>';
  }

  function legado(titulo, aba, texto) {
    return '<section class="card legado">' + I('sliders') + '<h3>' + esc(titulo) + '</h3>' +
      '<p>Esta área ainda funciona na interface clássica. ' + esc(texto) + '</p>' +
      '<button class="btn" data-legado="' + aba + '">Abrir na interface clássica</button></section>';
  }
  function ext(n, a) { return window.EVAX && window.EVAX[n] ? window.EVAX[n](a) : ''; }
  function tabArtes(a) { return ext('artes', a); }
  function tabRender(a) { return ext('render', a); }
  function tabExp(a) {
    var arq = arquivosKit([a]);
    var run = S.act.run, extra = (S.cotasP ? arq.filter(function (x) { return x.tipo === 'planta'; }).length : 0);
    return '<div class="stack"><section class="card"><div class="card-h"><h3>Neste ambiente</h3><span class="hint">' + (arq.length + extra) + ' imagens</span></div><div class="card-b">' +
      (arq.length ? '<div class="hint" style="margin-bottom:8px">Pasta: <b style="font-weight:600;color:var(--fg)">' + esc(pastaDe(a.nome)) + '</b> em ' + esc(S.pasta || 'nenhuma pasta escolhida') + '</div>' +
        '<div class="hint">' + esc(arq.map(function (x) { return x.arq; }).join(' · ')) + (extra ? ' · + ' + extra + ' planta com cotas' : '') + '</div>' : '<p class="hint" style="margin:0">Este ambiente não tem cenas para exportar.</p>') +
      '</div></section><div style="display:flex;gap:8px;flex-wrap:wrap"><button class="btn pri" id="expAmb"' + (run || !arq.length ? ' disabled' : '') + '>' + I('export') + 'Exportar este ambiente</button>' +
      '<button class="btn ghost" id="expCfg">Pasta, largura e cotas</button></div></div>';
  }

  /* ----- projeto ----- */
  function projMain() {
    var l = ambs(), np = nPend();
    var tabs = [['kit', 'Ambientes', l.length], ['exp', 'Exportar kit', null], ['planta', 'Planta e elétrica', null], ['mapa', 'Mapa de Artes', null], ['pre', 'Predefinição', null], ['logos', 'Logos', null], ['ui', 'Interface', null]];
    return '<div class="mh"><div class="crumb"><span>Projeto</span></div>' +
      '<div class="mh-r"><div style="min-width:0"><h1>' + esc(S.projeto || 'Projeto') + '</h1><div class="meta">' +
        '<span><b class="num">' + l.length + '</b> ambientes</span><span><b class="num">' + totalCenas() + '</b> cenas no kit</span>' +
        (S.ks ? (np ? '<button class="chip warn nrm" id="pendChip">' + I('alert') + np + (np === 1 ? ' pendência' : ' pendências') + '</button>' : '<span class="chip ok nrm">' + I('check') + 'Sem pendências</span>') : '') +
      '</div></div><div class="acts"><button class="btn pri" id="expKit"' + (l.length ? '' : ' disabled') + '>' + I('export') + 'Exportar kit completo</button></div></div></div>' +
      '<nav class="tabs">' + tabs.map(function (t) {
        return '<button class="tab' + (S.ptab === t[0] ? ' on' : '') + '" data-ptab="' + t[0] + '">' + t[1] + (t[2] != null ? '<span class="badge num">' + t[2] + '</span>' : '') + '</button>';
      }).join('') + '</nav><div class="pane">' + ({ kit: projKit, pre: projPre, logos: projLogos, exp: projExp, planta: projPlanta, mapa: projMapa, ui: projUi }[S.ptab])() + '</div>';
  }
  function projKit() {
    var l = ambs();
    if (!l.length) return vazio().replace(/^<div class="pane">|<\/div>$/g, '');
    return '<div class="stack"><section class="card tw"><table class="tbl"><thead><tr><th>Ambiente</th><th>Cenas</th><th></th></tr></thead><tbody>' +
      l.map(function (a) {
        var ch = '<div style="display:flex;gap:4px;flex-wrap:wrap">' + ORDEM.filter(function (t) { return tem(a, t); }).map(function (t) {
          var n = a.cenas.filter(function (c) { return c.tipo_sym === t; }).length; return '<span class="chip ' + t + '">' + (n > 1 ? n + ' ' : '') + TIPO[t] + '</span>'; }).join('') + '</div>';
        var w = avs(a);
        return '<tr style="cursor:pointer" data-amb="' + esc(a.chave) + '"><td><b style="font-weight:600">' + esc(a.nome) + '</b></td><td class="nw">' + (a.cenas.length ? ch : '<span class="hint">vazio</span>') + '</td>' +
          '<td>' + (w.length ? '<span class="chip warn nrm" title="' + esc(w.map(function (x) { return x.t; }).join(' · ')) + '">' + I('alert') + esc(w[0].t) + (w.length > 1 ? ' +' + (w.length - 1) : '') + '</span>' : '<span class="chip ok nrm">' + I('check') + 'Pronto</span>') + '</td></tr>';
      }).join('') + '</tbody></table></section>' +
      '<div style="display:flex;gap:8px;flex-wrap:wrap"><button class="btn" data-novo="1">＋ Novo ambiente</button>' +
      (soltas().length ? '<button class="btn ghost" id="sugBtn" title="Cria ambientes pelos nomes das cenas soltas (PLANTA ARENA → ARENA). Você revisa depois.">Sugerir pelos nomes (' + soltas().length + ' soltas)</button>' : '') + '</div></div>';
  }
  // Nome de arquivo no kit: ISO/PLANTA sem número quando há uma só; várias (e VISTA/RENDER) numeradas.
  // Tem que ficar igual a Kit.plano_exportacao (kit.rb).
  function arquivosKit(lista) {
    var out = [];
    (lista || ambs()).forEach(function (a) {
      ORDEM.forEach(function (t) {
        var cs = a.cenas.filter(function (c) { return c.tipo_sym === t; });
        cs.forEach(function (c, i) {
          var rot = TIPO[t];
          out.push({ pasta: pastaDe(a.nome), arq: ((cs.length > 1 || t === 'vista' || t === 'render') ? rot + ' ' + pad(i + 1) : rot) + '.png', tipo: t, cena: c.nome, sid: c.sid });
        });
      });
    });
    return out;
  }
  function opt(l, d, ctl) { return '<div class="opt"><div class="l"><b>' + l + '</b><span class="tip">' + d + '</span></div>' + ctl + '</div>'; }
  function projExp() {
    var arq = arquivosKit(), pastas = {}, ordem = [];
    arq.forEach(function (x) { if (!pastas[x.pasta]) { pastas[x.pasta] = []; ordem.push(x.pasta); } pastas[x.pasta].push(x.arq); });
    var cotasN = (S.cotasP ? arq.filter(function (x) { return x.tipo === 'planta'; }).length : 0);
    var run = S.act.run, e = S.expo, res = '';
    if (e && !run) {
      var falhas = (e.failed || []).map(function (f) { return f.name; }).join(', ');
      res = e.ok === false ? '<div class="callout warn">' + I('alert') + '<div><b>Não exportou</b><br>' + esc(e.error || '') + '</div></div>'
        : '<div class="callout ' + (falhas ? 'warn' : 'ok') + '">' + I(falhas ? 'alert' : 'check') + '<div><b>' + e.exported.length + ' imagens gravadas</b><br>' + esc(e.folder || '') +
          (falhas ? '<br>Falharam: ' + esc(falhas) : '') + '<br><a href="#" id="verLog">Ver detalhes no registro</a></div></div>';
    }
    return '<div class="stack">' + res +
      '<section class="card"><div class="card-b">' +
      opt('Pasta do kit', 'Cada ambiente vira uma subpasta com o nome completo.', '<div style="display:flex;gap:8px;align-items:center;min-width:0"><span class="hint" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;max-width:260px" title="' + esc(S.pasta) + '">' + esc(S.pasta || 'Nenhuma escolhida') + '</span><button class="btn sm" id="pastaBtn">' + I('folder') + 'Escolher</button></div>') +
      opt('Largura das imagens', 'A altura segue a proporção de cada cena.', '<select id="largSel">' + [[3840, '3840 px (4K)'], [2560, '2560 px (2K)'], [1920, '1920 px (FHD)'], [1280, '1280 px (HD)']].map(function (r) { return '<option value="' + r[0] + '"' + (S.larg === r[0] ? ' selected' : '') + '>' + r[1] + '</option>'; }).join('') + '</select>') +
      opt('ISO com cotas', 'Ligado: a ISO sai com largura, profundidade e altura. Desligado: sai limpa. É sempre uma imagem só.', sw('cotasSw', S.cotas)) +
      opt('Cotas parciais de altura na ISO', 'Além da altura geral, cota cada nível: parede até a testeira (ex.: 2,50 m + 0,70 m). Só aparece na ISO com cotas.', sw('niveisSw', S.niveis)) +
      opt('Planta também com cotas', 'Gera a planta limpa e uma segunda "PLANTA - cotas" com largura, profundidade e a área do piso.', sw('cotasPSw', S.cotasP)) +
      '</div></section>' +
      '<section class="card"><div class="card-h"><h3>Planta</h3><button class="btn ghost sm" id="xAjustar">Cores e tamanhos</button></div><div class="card-b">' +
      (S.pl ? opt('Projeções acima do corte', 'Nas plantas do kit.', sw('xProj', S.pl.proj)) + opt('Grid de 1 m', 'Nas plantas do kit.', sw('xGrid', S.pl.grid)) +
        opt('Elétrica + legenda', 'Símbolos, fita LED e legenda nas plantas do kit.', sw('xEle', S.pl.ele)) : '<p class="hint" style="margin:0">Lendo…</p>') +
      '</div></section>' +
      '<section class="card"><div class="card-h"><h3>O que será gravado</h3><span class="hint">' + (arq.length + cotasN) + ' imagens · ' + ordem.length + ' pastas</span></div><div class="card-b">' +
      (ordem.length ? ordem.map(function (p) { return '<div style="padding:4px 0"><b style="font-weight:600">' + '<span style="margin-right:8px;display:inline-block;vertical-align:-3px">' + I('folder') + '</span>' + esc(p) + '</b><div class="hint" style="padding-left:22px">' + esc(pastas[p].join(' · ')) + '</div></div>'; }).join('') : '<p class="hint" style="margin:0">Nenhum ambiente com cenas.</p>') +
      '</div></section>' +
      '<div><button class="btn pri" id="goExp"' + (run || !arq.length ? ' disabled' : '') + '>' + I('export') + (run ? 'Exportando…' : 'Exportar kit') + '</button></div></div>';
  }
  /* ----- planta e elétrica (mesma configuração por projeto da interface clássica) ----- */
  var POS_LEG = [['auto', 'Automática'], ['direita', 'À direita da planta'], ['esquerda', 'À esquerda da planta'], ['cima', 'Acima da planta'], ['baixo', 'Abaixo da planta'],
    ['sup_esq', 'Canto sup. esquerdo'], ['sup_dir', 'Canto sup. direito'], ['inf_esq', 'Canto inf. esquerdo'], ['inf_dir', 'Canto inf. direito']];
  var ESC_DES = [[0.5, '50%'], [0.75, '75%'], [1, 'Auto'], [1.25, '125%'], [1.5, '150%'], [2, '200%'], [3, '300%']];
  function plSet(k, v) { if (!S.pl) return; S.pl[k] = v; su('planta_save_cfg', JSON.stringify(S.pl)); }
  function sw(id, on) { return '<label class="sw"><input type="checkbox" id="' + id + '"' + (on ? ' checked' : '') + '><i></i></label>'; }
  function cor(id, v) { return '<input type="color" id="' + id + '" value="' + esc(v) + '" style="width:36px;height:28px;padding:0;border:1px solid var(--line2);border-radius:8px;background:none;cursor:pointer">'; }
  function selOpts(id, lista, atual) {
    return '<select id="' + id + '">' + lista.map(function (r) { return '<option value="' + r[0] + '"' + (String(r[0]) === String(atual) ? ' selected' : '') + '>' + r[1] + '</option>'; }).join('') + '</select>';
  }
  function projPlanta() {
    var c = S.pl;
    if (!c) return '<div class="empty">' + I('layers') + '<b>Lendo a configuração…</b></div>';
    function linha(l, d, id, on, cid, cv) { return opt(l, d, '<div style="display:flex;gap:10px;align-items:center">' + (cid ? cor(cid, cv) : '') + sw(id, on) + '</div>'); }
    return '<div class="stack">' +
      (S.plMsg ? '<div class="callout ' + (S.plMsg.ok ? 'ok' : '') + '">' + I(S.plMsg.ok ? 'check' : 'alert') + '<div>' + esc(S.plMsg.t) + '</div></div>' : '') +
      '<section class="card"><div class="card-h"><h3>O que sai na planta</h3><span class="hint">vale na exportação, por projeto</span></div><div class="card-b">' +
      linha('Projeções acima do corte', 'Tracejado das estruturas acima da linha de corte.', 'plProj', c.proj, 'plCorProj', c.corProj) +
      linha('Grid de 1 m no piso', 'Linhas de 1 m sobre o piso.', 'plGrid', c.grid, 'plCorGrid', c.corGrid) +
      linha('Elétrica + legenda', 'Símbolos de elétrica, fita LED e a tabela de legenda.', 'plEle', c.ele, 'plCorEle', c.corEle) +
      '</div></section>' +
      '<section class="card"><div class="card-h"><h3>Elétrica e legenda</h3></div><div class="card-b">' +
      opt('Cor da fita LED', 'Linha de traço e ponto.', cor('plCorFita', c.corFita)) +
      opt('Cor do texto da legenda', 'Letras e linhas da tabela.', cor('plCorTexto', c.corTexto)) +
      opt('Espessura e tamanho', 'Linhas, símbolos e legenda já crescem com a planta; isto multiplica por cima.', selOpts('plEsc', ESC_DES, parseFloat(c.escDesenho) || 1)) +
      opt('Posição da legenda', 'Lado da planta ou canto da imagem.', selOpts('plPos', POS_LEG, c.posLegenda || 'auto')) +
      opt('Leitura das peças', 'Memorial usa as tags ESTRUTURAS/ELÉTRICA. Livre projeta o que estiver acima do corte, sem ler tags (só afeta as projeções).', '<div class="seg"><button data-plmodo="memorial" class="' + (c.modo !== 'livre' ? 'on' : '') + '">Memorial</button><button data-plmodo="livre" class="' + (c.modo === 'livre' ? 'on' : '') + '">Livre</button></div>') +
      '</div></section>' +
      '<div style="display:flex;gap:8px;flex-wrap:wrap">' +
        '<button class="btn" id="plTomada">' + (S.tomada ? 'Sair da tomada' : '＋ Tomada') + '</button>' +
        '<button class="btn" id="plAplicar">Aplicar na cena</button>' +
        '<button class="btn ghost" id="plLimpar">Limpar</button>' +
        '<button class="btn ghost" id="plIgnorar" title="Tira (ou devolve) da planta as peças selecionadas no SketchUp">Ignorar seleção</button></div>' +
      '<p class="hint tip" style="margin:0">Age só em cenas de topo paralelo. Tomada: clique no piso; ↑↓ troca o tipo, ←→ gira, + − tamanho, Esc sai. O DXF fica de fora daqui por enquanto.</p></div>';
  }
  function bindPlanta() {
    [['plProj', 'proj'], ['plGrid', 'grid'], ['plEle', 'ele'], ['xProj', 'proj'], ['xGrid', 'grid'], ['xEle', 'ele']].forEach(function (p) {
      var e = $('#' + p[0]); if (e) e.onchange = function () { plSet(p[1], e.checked); renderAll(); };
    });
    [['plCorProj', 'corProj'], ['plCorGrid', 'corGrid'], ['plCorEle', 'corEle'], ['plCorFita', 'corFita'], ['plCorTexto', 'corTexto']].forEach(function (p) {
      var e = $('#' + p[0]); if (e) e.onchange = function () { plSet(p[1], e.value); };
    });
    var es = $('#plEsc'); if (es) es.onchange = function () { plSet('escDesenho', parseFloat(es.value) || 1); };
    var ps = $('#plPos'); if (ps) ps.onchange = function () { plSet('posLegenda', ps.value); };
    $$('[data-plmodo]').forEach(function (b) { b.onclick = function () { plSet('modo', b.getAttribute('data-plmodo')); renderAll(); }; });
    q('#plTomada', function () { su('planta_tomada'); });
    q('#plAplicar', function () { if (S.pl) { S.plMsg = { ok: true, t: 'Aplicando planta na cena atual…' }; renderAll(); su('planta_preview', JSON.stringify(S.pl)); } });
    q('#plLimpar', function () { su('planta_limpar'); });
    q('#plIgnorar', function () { su('planta_ignorar'); });
    q('#xAjustar', function () { S.view = 'proj'; S.ptab = 'planta'; renderAll(); });
  }
  function projPre() { return ext('pre'); }
  function projLogos() { return ext('logos'); }
  function projMapa() { return ext('mapa'); }
  function projUi() {
    return '<div class="stack"><section class="card"><div class="card-b">' +
      opt('Tema', 'Escuro é o padrão; o claro serve para sala bem iluminada.', '<div class="seg"><button data-tema="dark" class="' + (S.tema === 'dark' ? 'on' : '') + '">Escuro</button><button data-tema="light" class="' + (S.tema === 'light' ? 'on' : '') + '">Claro</button></div>') +
      opt('Dicas', 'Textos que explicam como usar cada tela. Também no botão do cabeçalho e na tecla ?.', sw('dicasSw', S.dicas)) +
      opt('Interface clássica', 'A tela anterior continua disponível por um tempo, com todas as funções.', '<button class="btn" data-legado="">Abrir a clássica</button>') +
      '</div></section></div>';
  }

  /* ----- rodapé: registro do que acontece ----- */
  var IC = { ok: 'check', warn: 'alert', info: 'info', err: 'alert' };
  function activity() {
    var run = S.act.run, pend = pendencias(), np = pend.filter(function (p) { return p.k === 'warn'; }).length;
    var temErro = S.hist.length && S.hist[0].k === 'err';
    var texto;
    if (run) texto = '<b>' + esc(S.act.txt) + '</b>';
    else if (!S.ks) texto = '<b>Lendo as cenas…</b>';
    else if (S.hist.length) texto = '<b>' + esc(S.hist[0].t) + '</b> · ' + S.hist[0].s;
    else texto = '<b>Pronto</b> · ' + ambs().length + ' ambientes · ' + totalCenas() + ' cenas no kit';
    var tabs = [['pend', 'Pendências', np || null], ['exp', 'Exportação', S.fila.length || null], ['hist', 'Histórico', S.hist.length || null]];
    var corpo = { pend: logPend, exp: logExp, hist: logHist }[S.logTab](pend);
    return '<footer class="act"><div class="pg"><i style="width:' + (run ? S.act.pct : 0) + '%"></i></div>' +
      '<div class="act-bar"><span class="led' + (run ? ' run' : (temErro ? ' err' : '')) + '"></span><span class="tx" id="actTx">' + texto + '</span>' +
      (np ? '<button class="chip warn nrm" id="pendBtn" title="Ver o que está faltando">' + I('alert') + np + '</button>' : '') +
      '<button class="btn sm ghost" id="logBtn" aria-expanded="' + S.log + '">' + I('hist') + 'Registro</button></div>' +
      (S.log ? '<div class="act-log"><div class="act-tabs">' + tabs.map(function (t) {
          return '<button class="' + (S.logTab === t[0] ? 'on' : '') + '" data-logtab="' + t[0] + '">' + t[1] + (t[2] ? '<span class="badge' + (t[0] === 'pend' ? ' warn' : '') + '">' + t[2] + '</span>' : '') + '</button>';
        }).join('') + '<span class="sp"></span><button class="ib" id="logX" aria-label="Fechar">' + I('x') + '</button></div>' +
        '<div class="act-list">' + corpo + '</div></div>' : '') + '</footer>';
  }
  function logPend(pend) {
    if (!pend.length) return '<div class="lg">' + I('check', 'ok') + '<span>Nada faltando. Tudo pronto para exportar.</span><small></small></div>';
    return pend.map(function (p, i) {
      var alvo = p.amb || p.go ? ' data-pend="' + i + '" tabindex="0" style="cursor:pointer"' : '';
      return '<div class="lg"' + alvo + '>' + I(IC[p.k], p.k) + '<span><b>' + esc(p.t) + '</b>' + (p.d ? '<br><span class="hint">' + esc(p.d) + '</span>' : '') + '</span>' +
        '<small>' + (p.sid ? 'ir para a cena' : (p.amb ? 'abrir' : (p.go === 'pasta' ? 'escolher' : (p.go === 'novo' ? 'criar' : '')))) + '</small></div>';
    }).join('');
  }
  function logExp() {
    if (!S.fila.length) return '<div class="lg">' + I('info', 'info') + '<span>Nenhuma exportação nesta sessão. Exporte um ambiente ou o kit inteiro.</span><small></small></div>';
    var rot = { espera: 'aguardando', vai: 'exportando…', ok: 'gravada', erro: 'falhou' };
    var ico = { espera: ['hist', 'info'], vai: ['export', 'info'], ok: ['check', 'ok'], erro: ['alert', 'err'] };
    return S.fila.map(function (x) {
      return '<div class="lg' + (x.estado === 'vai' ? ' now' : '') + '" data-gosid="' + esc(x.sid) + '" style="cursor:pointer" title="Duplo clique vai para a cena">' + I(ico[x.estado][0], ico[x.estado][1]) +
        '<span><b>' + esc(x.pasta) + '/' + esc(x.arq) + '</b><br><span class="hint">' + esc(x.cena) + (x.msg ? ' · ' + esc(x.msg) : '') + '</span></span><small>' + rot[x.estado] + '</small></div>';
    }).join('') + ((S.expo && S.expo.avisos && S.expo.avisos.length) ? S.expo.avisos.map(function (a) { return '<div class="lg">' + I('alert', 'warn') + '<span>' + esc(a) + '</span><small>aviso</small></div>'; }).join('') : '');
  }
  function logHist() {
    if (!S.hist.length) return '<div class="lg"><span class="hint">Nada por aqui ainda.</span></div>';
    return S.hist.map(function (h) { return '<div class="lg">' + I(IC[h.k] || 'info', h.k) + '<span>' + esc(h.t) + '</span><small>' + h.s + '</small></div>'; }).join('');
  }

  /* ---------- eventos ---------- */
  function irPara(id) { S.view = 'amb'; S.amb = id; S.sb = false; S.ren = false; S.conf = false; S.pick = {}; S.cf = ''; renderAll(); }
  function salvarCfg() { if (window.EVAX) window.EVAX.salvar(); }
  function q(id, fn) { var el = $(id); if (el) el.onclick = fn; }
  function abrirNovo() { S.novo = true; S.sb = window.innerWidth < 720; renderAll(); var i = $('#novoIn'); if (i) i.focus(); }
  function exportar(ids) {
    if (!S.pasta) { toast('Escolha a pasta do kit primeiro'); S.view = 'proj'; S.ptab = 'exp'; renderAll(); return; }
    var lista = ids ? ambs().filter(function (a) { return ids.indexOf(a.chave) >= 0; }) : ambs();
    S.fila = arquivosKit(lista).map(function (x) { return { sid: x.sid, cena: x.cena, pasta: x.pasta, arq: x.arq, estado: 'espera' }; });
    S.expo = null; S.act = { run: true, txt: 'Preparando a exportação…', pct: 0 };
    S.log = true; S.logTab = 'exp';
    log('info', ids ? 'Exportando ' + lista.map(function (a) { return a.nome; }).join(', ') : 'Exportação do kit iniciada');
    renderAll();
    var cfg = { pasta: S.pasta, largura: S.larg, cotas: S.cotas, cotas_planta: S.cotasP, cotas_niveis: S.niveis,
               fundo: S.fundo, corte: S.corte, corte_pct: S.cortePct, ia: S.ia, linhas: S.linhas };
    if (ids) cfg.ambientes = ids;
    su('kit_exportar', JSON.stringify(cfg));
  }

  function bind() {
    $$('[data-amb]').forEach(function (b) { b.onclick = function () { irPara(b.getAttribute('data-amb')); }; });
    $$('[data-go="proj"]').forEach(function (b) { b.onclick = function () { S.view = 'proj'; S.sb = false; renderAll(); }; });
    $$('[data-tab]').forEach(function (b) { b.onclick = function () { S.tab = b.getAttribute('data-tab'); renderAll(); }; });
    $$('[data-ptab]').forEach(function (b) { b.onclick = function () { S.ptab = b.getAttribute('data-ptab'); renderAll(); }; });
    $$('[data-novo]').forEach(function (b) { b.onclick = abrirNovo; });
    $$('[data-scene]').forEach(function (r) {
      r.ondblclick = function (e) { if (e.target.closest('button')) return; su('ir_para_cena', r.getAttribute('data-scene')); toast('Indo para a cena'); };
      r.onkeydown = function (e) { if (e.key === 'Enter') { su('ir_para_cena', r.getAttribute('data-scene')); toast('Indo para a cena'); } };
    });
    $$('[data-tirar]').forEach(function (b) {
      b.onclick = function () { var a = curAmb(); S.pend = 'Cena tirada de ' + (a ? a.nome : ''); acao({ acao: 'remover', id: S.amb, sids: [b.getAttribute('data-tirar')] }); };
    });
    $$('[data-pick]').forEach(function (r) {
      var sid = r.getAttribute('data-pick');
      r.onclick = function () { if (S.pick[sid]) delete S.pick[sid]; else S.pick[sid] = true; renderAll(); };
      r.ondblclick = function () { su('ir_para_cena', sid); toast('Indo para a cena'); };
      r.onkeydown = function (e) { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); r.click(); } };
    });
    q('#pickAll', function () {
      var a = curAmb(), f = S.cf.toLowerCase();
      var lista = todas().filter(function (c) { return a && c.amb !== a.chave && (!f || c.nome.toLowerCase().indexOf(f) >= 0); });
      var todasMarcadas = lista.every(function (c) { return S.pick[c.sid]; });
      lista.forEach(function (c) { if (todasMarcadas) delete S.pick[c.sid]; else S.pick[c.sid] = true; });
      renderAll();
    });
    q('#addBtn', function () {
      var a = curAmb(); if (!a) return;
      var sids = Object.keys(S.pick).filter(function (s) { return todas().some(function (c) { return c.sid === s && c.amb !== a.chave; }); });
      if (!sids.length) return;
      S.pick = {}; S.pend = sids.length + (sids.length === 1 ? ' cena adicionada a ' : ' cenas adicionadas a ') + a.nome;
      acao({ acao: 'adicionar', id: a.chave, sids: sids });
    });
    var cf = $('#cflt'); if (cf) cf.oninput = function () { S.cf = cf.value; renderAll(); };
    q('#sugBtn', function () { S.pend = null; acao({ acao: 'sugerir' }); });
    var ni = $('#novoIn');
    if (ni) {
      var feito = false;
      var criar = function () {
        if (feito) return; feito = true; S.novo = false;
        var nome = tira(ni.value);
        if (nome) { S.pend = 'Ambiente criado: ' + nome; S.tab = 'cenas'; S.sb = false; acao({ acao: 'criar', nome: nome }); } else { renderAll(); }
      };
      ni.onkeydown = function (e) { if (e.key === 'Enter') criar(); if (e.key === 'Escape') { feito = true; S.novo = false; renderAll(); } };
      ni.onblur = criar;
    }
    q('#delBtn', function () {
      var a = curAmb(); if (!a) return;
      if (!S.conf) { S.conf = true; renderAll(); setTimeout(function () { if (S.conf) { S.conf = false; renderAll(); } }, 4000); return; }
      S.conf = false; S.pend = 'Ambiente excluído: ' + a.nome + ' (as cenas continuam no modelo)';
      acao({ acao: 'excluir', id: a.chave });
    });
    $$('[data-legado]').forEach(function (b) {
      b.onclick = function () { su('ui_trocar', JSON.stringify({ modo: 'classica', aba: b.getAttribute('data-legado') })); };
    });
    $$('[data-tema]').forEach(function (b) { b.onclick = function () { setTema(b.getAttribute('data-tema')); }; });
    var dsw = $('#dicasSw'); if (dsw) dsw.onchange = function () { setDicas(dsw.checked); };
    q('#tipBtn', function () { setDicas(!S.dicas); });
    q('#themeBtn', function () { setTema(S.tema === 'dark' ? 'light' : 'dark'); });
    q('#verBtn', function () { su('check_update'); toast('Procurando atualização…'); });
    q('#menuBtn', function () { S.sb = !S.sb; renderAll(); });
    q('#scrim', function () { S.sb = false; renderAll(); });
    q('#logBtn', function () { S.log = !S.log; renderAll(); });
    q('#logX', function () { S.log = false; renderAll(); });
    q('#pendBtn', function () { S.log = true; S.logTab = 'pend'; renderAll(); });
    q('#pendChip', function () { S.log = true; S.logTab = 'pend'; renderAll(); });
    q('#verLog', function (e) { e.preventDefault(); S.log = true; S.logTab = 'exp'; renderAll(); });
    $$('[data-logtab]').forEach(function (b) { b.onclick = function () { S.logTab = b.getAttribute('data-logtab'); renderAll(); }; });
    $$('[data-pend]').forEach(function (r) {
      var p = pendencias()[parseInt(r.getAttribute('data-pend'), 10)];
      r.onclick = function () {
        if (!p) return;
        S.log = false;                      // a pendência leva até o lugar; o painel sai da frente
        if (p.sid) { su('ir_para_cena', p.sid); toast('Indo para a cena'); }
        if (p.amb) { S.tab = 'cenas'; irPara(p.amb); }
        else if (p.go === 'pasta') { S.view = 'proj'; S.ptab = 'exp'; renderAll(); }
        else if (p.go === 'novo') { abrirNovo(); }
        else renderAll();
      };
      r.onkeydown = function (e) { if (e.key === 'Enter') r.click(); };
    });
    $$('[data-gosid]').forEach(function (r) { r.ondblclick = function () { su('ir_para_cena', r.getAttribute('data-gosid')); toast('Indo para a cena'); }; });
    q('#updGo', function () { S.upd.estado = 'baixando'; renderAll(); su('install_update', S.upd.rbz); });
    q('#updNo', function () { S.upd = null; renderAll(); });
    bindPlanta();
    q('#expKit', function () { S.view = 'proj'; S.ptab = 'exp'; renderAll(); });
    q('#expCfg', function () { S.view = 'proj'; S.ptab = 'exp'; renderAll(); });
    q('#expAmb', function () { exportar([S.amb]); });
    q('#goExp', function () { exportar(null); });
    q('#pastaBtn', function () { su('kit_pasta_escolher'); });
    var ls = $('#largSel'); if (ls) ls.onchange = function () { S.larg = parseInt(ls.value, 10) || 3840; salvarCfg(); };
    var cs = $('#cotasSw'); if (cs) cs.onchange = function () { S.cotas = cs.checked; salvarCfg(); renderAll(); };
    var nv = $('#niveisSw'); if (nv) nv.onchange = function () { S.niveis = nv.checked; salvarCfg(); };
    var cp = $('#cotasPSw'); if (cp) cp.onchange = function () { S.cotasP = cp.checked; salvarCfg(); renderAll(); };
    q('#renBtn', function () { S.ren = true; renderAll(); var i = $('#renIn'); if (i) { i.focus(); i.select(); } });
    var ri = $('#renIn');
    if (ri) {
      var antigo = curAmb() ? curAmb().nome : '', ok = false;
      var fim = function () {
        if (ok) return; ok = true; S.ren = false;
        var nome = tira(ri.value);
        if (nome && nome !== antigo) { if (window.EVAX) window.EVAX.renomeou(antigo, nome); S.pend = 'Ambiente renomeado: ' + antigo + ' → ' + nome; acao({ acao: 'renomear', id: S.amb, nome: nome }); } else { renderAll(); }
      };
      ri.onkeydown = function (e) { if (e.key === 'Enter') fim(); if (e.key === 'Escape') { ok = true; S.ren = false; renderAll(); } };
      ri.onblur = fim;
    }
    var f = $('#flt');
    if (f) f.oninput = function () { S.filter = f.value; renderAll(); };
  }

  function setTema(t) {
    S.tema = t; document.documentElement.setAttribute('data-theme', t);
    su('ux_set', JSON.stringify({ tema: t })); renderAll();
  }
  function setDicas(on) {
    S.dicas = !!on; su('ux_set', JSON.stringify({ dicas: S.dicas })); renderAll(); toast(S.dicas ? 'Dicas ligadas' : 'Dicas escondidas');
  }

  document.addEventListener('keydown', function (e) {
    if (S.tomada) return;   // com a ferramenta de tomada ativa, as teclas são dela
    var t = e.target;
    if (t && /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName)) { if (e.key === 'Escape') t.blur(); return; }
    if (e.key === '?') { e.preventDefault(); setDicas(!S.dicas); return; }
    if (e.key === '/') { var f = $('#flt'); if (f) { e.preventDefault(); f.focus(); } return; }
    if (e.key === 'n' || e.key === 'N') { e.preventDefault(); abrirNovo(); return; }
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      var l = ambs().filter(function (a) { return !S.filter || a.nome.toLowerCase().indexOf(S.filter.toLowerCase()) >= 0; });
      if (!l.length) return;
      var i = -1; l.forEach(function (a, k) { if (a.chave === S.amb) i = k; });
      if (S.view !== 'amb') i = -1;
      var n = l[Math.max(0, Math.min(l.length - 1, i + (e.key === 'ArrowDown' ? 1 : -1)))];
      if (n) { e.preventDefault(); irPara(n.chave); }
    }
    if (e.key === 'Escape') { S.sb = false; S.log = false; S.novo = false; renderAll(); }
  });

  /* ---------- chamadas que o Ruby faz na página ---------- */
  window.uxConfig = function (c) {
    if (!c) return;
    S.tema = c.tema === 'light' ? 'light' : 'dark';
    S.dicas = c.dicas !== false;
    document.documentElement.setAttribute('data-theme', S.tema);
    renderAll();
  };

  window.kitEstado = function (r) {
    var primeira = !S.ks;
    S.ks = r || { ambientes: [], cenas: [] };
    if (r && r.projeto) S.projeto = r.projeto;
    if (r && r.versao) S.versao = r.versao;
    if (r && r.foco && ambPorId(r.foco)) { S.amb = r.foco; if (S.pend && /^Ambiente criado/.test(S.pend)) { S.view = 'amb'; S.tab = 'cenas'; } }
    if (!curAmb()) { var l = ambs(); S.amb = l.length ? l[0].chave : null; S.ren = false; S.conf = false; }
    var vivas = {}; todas().forEach(function (c) { vivas[c.sid] = true; });
    Object.keys(S.pick).forEach(function (s) { if (!vivas[s]) delete S.pick[s]; });
    if (S.pend) { log('ok', S.pend); S.pend = null; }
    else if (r && r.aviso) { log('ok', r.aviso); toast(r.aviso); }
    else if (primeira) { log('info', todas().length + ' cenas no modelo · ' + ambs().length + ' ambientes'); }
    renderAll();
  };
  window.kitErro = function (msg) { log('err', 'Erro: ' + msg); S.act = { run: false, txt: '', pct: 0 }; toast('Erro: ' + msg); renderAll(); };

  window.mostrarUpdate = function (info) {
    S.upd = { versao: info.versao, notas: info.notas, rbz: info.rbz, estado: 'novo' };
    log('info', 'Atualização ' + info.versao + ' disponível'); renderAll();
  };
  window.semUpdate = function (v) { toast('Você já está na versão mais recente' + (v ? ' (' + v + ')' : '')); };
  window.updateErro = function () { toast('Não foi possível procurar atualização'); };
  window.updateInstalado = function () { if (S.upd) S.upd.estado = 'ok'; log('ok', 'Atualização instalada. Reinicie o SketchUp.'); renderAll(); };
  window.updateFalhou = function () { if (S.upd) S.upd.estado = 'falhou'; log('warn', 'A atualização não instalou'); renderAll(); };

  // Atalhos da barra de ferramentas do SketchUp (mostrar_aba) e mudanças no modelo.
  window.switchTab = function (t) {
    if (t === 'logos') { S.view = 'proj'; S.ptab = 'logos'; }
    else if (t === 'mapa') { S.view = 'amb'; S.tab = 'artes'; }
    else if (t === 'render') { S.view = 'amb'; S.tab = 'render'; }
    else if (t === 'pres') { S.view = 'proj'; S.ptab = 'pre'; }
    renderAll();
  };
  window.plantaCfg = function (c) { S.pl = c || {}; renderAll(); };
  window.plantaStatus = function (t, ok) { S.plMsg = { ok: !!ok, t: t }; log(ok ? 'ok' : 'warn', t); renderAll(); };
  window.plantaTomadaAtiva = function (on) { S.tomada = !!on; if (on) { S.plMsg = { ok: true, t: 'Tomada: clique no piso · ↑↓ troca o tipo · + − tamanho · ←→ gira · F8 ortogonal · Esc sai' }; } renderAll(); };
  document.addEventListener('keydown', function (e) {
    if (!S.tomada) return;
    var mapa = { ArrowUp: 38, ArrowDown: 40, ArrowLeft: 37, ArrowRight: 39, Escape: 27, Tab: 9, '+': 107, '=': 107, '-': 109, PageUp: 33, PageDown: 34, F8: 119 };
    if (mapa[e.key] === undefined) return;
    e.preventDefault(); su('planta_tecla', String(mapa[e.key]));
  });
  window.kitPasta = function (p) { S.pasta = p || ''; renderAll(); };
  // O Ruby confirma o plano (nomes finais dos arquivos) antes de começar.
  window.kitPlano = function (pl) {
    if (!pl || !pl.arquivos) return;
    S.fila = pl.arquivos.map(function (x) { return { sid: x.sid, cena: x.cena, pasta: x.pasta, arq: x.arquivo, estado: 'espera' }; });
    (pl.avisos || []).forEach(function (a) { log('warn', a); });
    renderAll();
  };
  // Chamado a cada cena gravada: feito = quantas já saíram, nome = a cena que acabou.
  window.exportProgress = function (feito, nome, erro) {
    var tot = S.fila.length || feito, achou = false;
    S.fila.forEach(function (x) { if (!achou && x.cena === nome && x.estado === 'espera') { x.estado = erro ? 'erro' : 'ok'; achou = true; } });
    S.act = { run: true, txt: 'Exportando ' + feito + '/' + tot + ' · ' + nome, pct: Math.min(100, Math.round(feito * 100 / tot)) };
    if (erro) log('err', 'Falhou: ' + nome);
    renderAll();
  };
  window.exportDone = function (r) {
    S.act = { run: false, txt: '', pct: 0 }; S.expo = r;
    (r.failed || []).forEach(function (f) { S.fila.forEach(function (x) { if (x.cena === f.name) { x.estado = 'erro'; x.msg = f.error; } }); });
    var feitas = {}; (r.exported || []).forEach(function (n) { feitas[n] = true; });
    S.fila.forEach(function (x) {
      if (x.estado !== 'espera') return;
      if (r.ok !== false && feitas[x.cena]) x.estado = 'ok';
      else { x.estado = 'erro'; x.msg = x.msg || (r.ok === false ? r.error : 'não gravada'); }
    });
    if (r.ok === false) log('err', 'Exportação não feita: ' + r.error);
    else {
      (r.avisos || []).forEach(function (a) { log('warn', a); });
      log((r.failed && r.failed.length) ? 'warn' : 'ok', r.exported.length + ' imagens gravadas em ' + r.folder + ((r.failed && r.failed.length) ? ' · ' + r.failed.length + ' falharam' : ''));
    }
    renderAll();
  };
  var sujoT = null;
  window.setScenes = function () {};
  window.mapaSujo = function () { if (window.EVAX) window.EVAX.sujo(); clearTimeout(sujoT); sujoT = setTimeout(function () { su('kit_estado'); }, 900); };

  window.EVA = { S: S, su: su, esc: esc, I: I, $: $, $$: $$, q: q, renderAll: renderAll, toast: toast, log: log, opt: opt, sw: sw, cor: cor,
                 tira: tira, ambs: ambs, todas: todas, curAmb: curAmb, TIPO: TIPO };

  /* ---------- início ---------- */
  document.documentElement.setAttribute('data-theme', S.tema);
  renderAll();
  su('ux_get');
  su('kit_estado');
  su('kit_pasta');
  su('planta_get_cfg');
})();
