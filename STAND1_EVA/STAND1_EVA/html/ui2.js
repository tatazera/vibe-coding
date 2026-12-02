/* EVA Stand1 — interface nova (casca da fase 2).
   Ambiente no centro. Dados reais vêm do Ruby por window.kitEstado; ações voltam por
   window.sketchup.<callback>(json). Áreas ainda não migradas (Artes, Render IA, Exportar,
   Predefinição, Logos) abrem a interface clássica na aba certa. */
(function () {
  'use strict';

  var TIPO = { iso: 'ISO', planta: 'PLANTA', vista: 'VISTA' };
  var CAM  = { iso: 'Câmera paralela · isométrica', planta: 'Câmera paralela · topo', vista: 'Câmera paralela · frontal' };

  var S = {
    view: 'amb', amb: null, tab: 'cenas', ptab: 'kit', sel: null, filter: '',
    tema: 'dark', dicas: true, sb: false, dt: false, log: false, ren: false, conf: false,
    ks: null, projeto: '', versao: '', upd: null,
    act: { run: false, txt: '', pct: 0 }, hist: [], pend: null,
    pasta: '', larg: 3840, cotas: true, cotasP: true, niveis: false, expo: null,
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
  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function hora() { var d = new Date(); return pad(d.getHours()) + ':' + pad(d.getMinutes()); }
  function log(k, t) { S.hist.unshift({ k: k, t: t, s: hora() }); if (S.hist.length > 40) S.hist.pop(); }
  var toastT = null;
  function toast(msg) {
    var t = $('#toast'); if (!t) return;
    t.textContent = msg; t.classList.add('on');
    clearTimeout(toastT); toastT = setTimeout(function () { t.classList.remove('on'); }, 2600);
  }

  /* ---------- dados ---------- */
  function ambs() { return (S.ks && S.ks.ambientes) || []; }
  function existe(ch) { var l = ambs(); for (var i = 0; i < l.length; i++) { if (l[i].chave === ch) return true; } return false; }
  function curAmb() { var l = ambs(); for (var i = 0; i < l.length; i++) { if (l[i].chave === S.amb) return l[i]; } return null; }
  function tem(a, t) { return a.cenas.some(function (c) { return c.tipo_sym === t; }); }

  // Os avisos chegam do Ruby como texto curto; aqui ganham tipo e explicação.
  function avs(a) {
    var out = [];
    (a.avisos || []).forEach(function (t) {
      var k = 'info', d = '', tt = t;
      if (t === 'sem planta') { k = 'warn'; tt = 'Sem planta'; d = 'O piso (largura, profundidade e m²) do kit vem da planta de topo. Sem ela, essas células ficam vazias.'; }
      else if (t === 'sem ISO') { k = 'warn'; tt = 'Sem ISO'; d = 'A altura geral do kit vem da ISO. Sem ela, essa célula fica vazia.'; }
      else if (/saem numeradas/.test(t)) { tt = t.replace(/\s*\(saem numeradas\)/, ''); d = 'Saem todas no kit, numeradas.'; }
      else if (/inclinada/.test(t)) { k = 'warn'; d = 'Ajuste a câmera para a vista reta: o corte e as medidas dependem disso.'; }
      else if (/nome de ambiente vazio/.test(t)) { k = 'warn'; tt = 'Cena sem ambiente'; d = 'Escolha um ambiente para ela na lista ao lado da cena.'; }
      out.push({ k: k, t: tt, d: d });
    });
    (a.sugestoes || []).forEach(function (s) { out.push({ k: 'info', t: 'Parece o mesmo ambiente que ' + s, d: '', sug: s }); });
    return out;
  }
  function pronto(a) { return avs(a).filter(function (x) { return x.k === 'warn'; }).length === 0; }
  function totalCenas() { return ambs().reduce(function (s, a) { return s + a.cenas.length; }, 0); }

  /* ---------- renderização ---------- */
  function renderAll() {
    var app = $('#app');
    var foco = document.activeElement && document.activeElement.id === 'flt';
    var pane = $('.pane'), navs = $('.navs');
    var sp = pane ? pane.scrollTop : 0, sn = navs ? navs.scrollTop : 0;
    var a = curAmb(), P = S.view === 'proj';
    app.className = 'app' + (S.dicas ? '' : ' no-tips');
    app.innerHTML =
      '<header class="top">' +
        '<button class="ib menu-btn" id="menuBtn" aria-label="Abrir ambientes">' + I('menu') + '</button>' +
        '<div class="logo">' + I('cube') + '</div><div class="brand">EVA <span>Stand1</span></div>' +
        (S.projeto ? '<div class="proj" title="' + esc(S.projeto) + '">' + I('folder') + '<span>' + esc(S.projeto) + '</span></div>' : '') +
        '<div class="sp"></div>' +
        '<button class="ib dt-btn" id="dtBtn" aria-label="Detalhes" title="Detalhes">' + I('panel') + '</button>' +
        '<button class="tipbtn" id="tipBtn" aria-pressed="' + S.dicas + '" title="Mostrar ou esconder as dicas (?)">' + I('bulb') + '<span>Dicas</span></button>' +
        '<button class="ib" id="themeBtn" aria-label="Alternar tema" title="Alternar tema">' + I(S.tema === 'dark' ? 'sun' : 'moon') + '</button>' +
        (S.versao ? '<button class="ver" id="verBtn" title="Procurar atualização">v' + esc(S.versao) + '</button>' : '') +
      '</header>' + banner() +
      '<div class="body">' +
        '<div class="scrim' + ((S.sb || S.dt) ? ' on' : '') + '" id="scrim"></div>' +
        '<aside class="sidebar' + (S.sb ? ' open' : '') + '">' + sidebar() + '</aside>' +
        '<main class="main">' + (P ? projMain() : (a ? ambMain(a) : vazio())) + '</main>' +
        '<aside class="details' + (S.dt ? ' open' : '') + '">' + (P ? projDetails() : (a ? details(a) : '')) + '</aside>' +
      '</div>' + activity() + '<div class="toast" id="toast"></div>';
    bind();
    var np = $('.pane'), nn = $('.navs');
    if (np) np.scrollTop = sp;
    if (nn) nn.scrollTop = sn;
    if (foco) { var f = $('#flt'); if (f) { f.focus(); try { f.setSelectionRange(f.value.length, f.value.length); } catch (e) {} } }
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
    return '<div class="pane"><div class="empty">' + I('layers') + '<b>' + (S.ks ? 'Nenhuma cena no modelo' : 'Lendo as cenas…') +
           '</b><span>' + (S.ks ? 'Salve cenas no SketchUp e volte aqui.' : '') + '</span></div></div>';
  }

  function sidebar() {
    var l = ambs(), pr = l.filter(pronto).length, f = S.filter.toLowerCase();
    var comSug = l.filter(function (a) { return a.sugestoes && a.sugestoes.length; }).length;
    var itens = l.filter(function (a) { return !f || a.nome.toLowerCase().indexOf(f) >= 0; }).map(function (a) {
      var tip = a.nome + (pronto(a) ? '' : ' · ' + avs(a).filter(function (x) { return x.k === 'warn'; }).map(function (x) { return x.t.toLowerCase(); }).join(', '));
      return '<button class="nav' + (S.view === 'amb' && S.amb === a.chave ? ' on' : '') + '" data-amb="' + esc(a.chave) + '" title="' + esc(tip) + '">' +
        '<span class="nm">' + esc(a.nome) + '</span>' +
        '<span class="st" aria-hidden="true"><i class="dot iso' + (tem(a, 'iso') ? ' on' : ' need') + '"></i><i class="dot planta' + (tem(a, 'planta') ? ' on' : ' need') + '"></i><i class="dot vista' + (tem(a, 'vista') ? ' on' : '') + '"></i></span></button>';
    }).join('') || '<p class="hint" style="padding:8px 10px">' + (l.length ? 'Nenhum ambiente com esse nome.' : 'Sem ambientes ainda.') + '</p>';
    return '<div class="search">' + I('search') + '<input id="flt" type="search" placeholder="Filtrar ambientes" value="' + esc(S.filter) + '" aria-label="Filtrar ambientes"></div>' +
      '<div class="navs">' +
        '<button class="nav' + (S.view === 'proj' ? ' on' : '') + '" data-go="proj">' + I('cube') + '<span class="nm">Projeto</span>' +
          (l.length ? '<span class="chip nrm ' + (pr === l.length ? 'ok' : 'warn') + '">' + pr + '/' + l.length + '</span>' : '') + '</button>' +
        '<div class="sec"><span class="ov">Ambientes</span><span class="ov num">' + l.length + '</span></div>' + itens +
      '</div>' +
      '<div class="side-f"><button id="revBtn">' + I('merge') + '<span style="flex:1;text-align:left;white-space:nowrap">Revisar grupos</span>' +
        (comSug ? '<span class="badge warn">' + comSug + '</span>' : '') + '</button></div>';
  }

  /* ----- ambiente ----- */
  function ambMain(a) {
    var av = avs(a), nw = av.filter(function (x) { return x.k === 'warn'; }).length;
    var tabs = [['cenas', 'layers', 'Cenas', a.cenas.length, nw], ['artes', 'image', 'Artes', null, 0], ['render', 'spark', 'Render IA', null, 0], ['exp', 'export', 'Exportar', null, 0]];
    var sem = a.chave === '';
    var titulo = S.ren && !sem ? '<input class="inp" id="renIn" value="' + esc(a.nome) + '" aria-label="Novo nome do ambiente" style="font-size:22px;font-weight:700;height:42px;max-width:100%">'
                              : '<h1>' + esc(a.nome) + '</h1>';
    return '<div class="mh"><div class="crumb"><span>Projeto</span>' + I('chev') + '<span>Ambientes</span></div>' +
      '<div class="mh-r"><div style="min-width:0">' + titulo +
        '<div class="meta"><span><b class="num">' + a.cenas.length + '</b> ' + (a.cenas.length === 1 ? 'cena' : 'cenas') + '</span>' +
        '<span class="hint tip">Piso e altura são lidos na exportação do kit.</span></div></div>' +
      '<div class="acts">' + (sem ? '' : '<button class="btn" id="renBtn">Renomear</button>') +
        '<button class="btn" id="goBtn"' + (a.cenas.length ? '' : ' disabled') + '>' + I('target') + 'Ir para a cena</button></div></div></div>' +
      '<nav class="tabs" role="tablist">' + tabs.map(function (t) {
        var b = t[4] ? '<span class="badge warn">' + t[4] + '</span>' : (t[3] != null ? '<span class="badge num">' + t[3] + '</span>' : '');
        return '<button class="tab' + (S.tab === t[0] ? ' on' : '') + '" role="tab" aria-selected="' + (S.tab === t[0]) + '" data-tab="' + t[0] + '">' + I(t[1]) + t[2] + b + '</button>';
      }).join('') + '</nav><div class="pane">' + ({ cenas: tabCenas, artes: tabArtes, render: tabRender, exp: tabExp }[S.tab])(a, av) + '</div>';
  }

  function tabCenas(a, av) {
    var h = '<div class="stack">';
    av.forEach(function (x) {
      h += '<div class="callout ' + (x.k === 'info' ? 'info' : '') + '">' + I(x.k === 'warn' ? 'alert' : 'info') +
        '<div class="grow"><b>' + esc(x.t) + '</b>' + (x.d ? '<p class="tip">' + esc(x.d) + '</p>' : '') + '</div>' +
        (x.sug ? '<button class="btn sm" data-merge="' + esc(x.sug) + '" data-de="' + esc(a.nome) + '">' + I('merge') + 'Juntar</button>' : '') + '</div>';
    });
    h += '<section class="card"><div class="card-h"><h3>Cenas do kit</h3><span class="hint tip">Um clique seleciona · duplo clique vai para a cena</span></div><div class="list">';
    a.cenas.forEach(function (c) {
      h += '<div class="row' + (S.sel === c.sid ? ' sel' : '') + '" data-scene="' + esc(c.sid) + '" tabindex="0">' +
        '<span class="chip ' + c.tipo_sym + '">' + esc(c.tipo || '?') + '</span>' +
        '<div style="min-width:0"><div class="t1" title="' + esc(c.nome) + '">' + esc(c.nome) + (c.manual ? ' *' : '') + '</div>' +
        '<div class="t2">' + (CAM[c.tipo_sym] || '') + (c.inclinada ? ' · inclinada ' + c.inclinada + '°' : '') + '</div></div>' +
        '<div class="end"><select data-mover="' + esc(c.sid) + '" aria-label="Mover cena para outro ambiente">' +
        ambs().filter(function (o) { return o.chave !== ''; }).map(function (o) { return '<option value="' + esc(o.nome) + '"' + (o.chave === a.chave ? ' selected' : '') + '>' + esc(o.nome) + '</option>'; }).join('') +
        (a.chave === '' ? '<option value="" selected>(sem ambiente)</option>' : '') +
        '<option value="__novo__">— novo ambiente… —</option></select>' +
        '<button class="ib" data-ignorar="' + esc(c.sid) + '" title="Tirar do kit" aria-label="Tirar do kit">' + I('x') + '</button></div></div>';
    });
    h += '</div></section>';
    var fora = (S.ks && S.ks.fora) || [];
    if (fora.length) {
      h += '<section class="card"><div class="card-h"><h3>Fora do kit</h3><span class="hint tip">Perspectivas são render e não entram</span></div><div class="list muted-row">';
      fora.forEach(function (f) {
        h += '<div class="row"><span class="chip">' + (f.motivo === 'render' ? 'RENDER' : 'FORA') + '</span><div class="t1" title="' + esc(f.nome) + '">' + esc(f.nome) + '</div>' +
          (f.motivo === 'ignorada por você' ? '<button class="btn sm" data-devolver="' + esc(f.sid) + '">Devolver</button>' : '<span class="hint">' + esc(f.motivo) + '</span>') + '</div>';
      });
      h += '</div></section>';
    }
    return h + '</div>';
  }

  function legado(titulo, aba, texto) {
    return '<section class="card legado">' + I('sliders') + '<h3>' + esc(titulo) + '</h3>' +
      '<p>Esta área ainda funciona na interface clássica. ' + esc(texto) + '</p>' +
      '<button class="btn" data-legado="' + aba + '">Abrir na interface clássica</button></section>';
  }
  function tabArtes() { return legado('Mapa de Artes', 'mapa', 'Peças, revisões (R00, R01) e o PDF continuam lá, com tudo o que você já usa.'); }
  function tabRender() { return legado('Render IA', 'render', 'Os prompts por cena e o arquivo .txt continuam lá.'); }
  function tabExp() {
    var a = curAmb(); if (!a) return '';
    var arq = arquivosKit().filter(function (x) { return x.pasta === a.nome.replace(/[\\\/:*?"<>|]/g, '_'); });
    var run = S.act.run, extra = (S.cotas ? arq.filter(function (x) { return x.tipo === 'iso'; }).length : 0) + (S.cotasP ? arq.filter(function (x) { return x.tipo === 'planta'; }).length : 0);
    return '<div class="stack"><section class="card"><div class="card-h"><h3>Neste ambiente</h3><span class="hint">' + (arq.length + extra) + ' imagens</span></div><div class="card-b">' +
      (arq.length ? '<div class="hint" style="margin-bottom:8px">Pasta: <b style="font-weight:600;color:var(--fg)">' + esc(a.nome.replace(/[\\\/:*?"<>|]/g, '_')) + '</b> em ' + esc(S.pasta || 'nenhuma pasta escolhida') + '</div>' +
        '<div class="hint">' + esc(arq.map(function (x) { return x.arq; }).join(' · ')) + (extra ? ' · + ' + extra + ' com cotas' : '') + '</div>' : '<p class="hint" style="margin:0">Este ambiente não tem cenas para exportar.</p>') +
      '</div></section><div style="display:flex;gap:8px;flex-wrap:wrap"><button class="btn pri" id="expAmb"' + (run || !arq.length ? ' disabled' : '') + '>' + I('export') + 'Exportar este ambiente</button>' +
      '<button class="btn ghost" id="expCfg">Pasta, largura e cotas</button></div></div>';
  }

  function details(a) {
    var c = null; a.cenas.forEach(function (x) { if (x.sid === S.sel) c = x; });
    var h = '';
    if (c) {
      h += '<div><div class="ov" style="margin-bottom:10px">Cena selecionada</div>' +
        '<div style="font-weight:600;font-size:16px;margin-bottom:10px;overflow-wrap:anywhere">' + esc(c.nome) + '</div>' +
        '<dl class="kv"><dt>Tipo</dt><dd><span class="chip ' + c.tipo_sym + '">' + esc(c.tipo || '?') + '</span></dd>' +
        '<dt>Câmera</dt><dd>Paralela</dd><dt>Inclinação</dt><dd>' + (c.inclinada ? c.inclinada + '°' : 'reta') + '</dd>' +
        '<dt>Ambiente</dt><dd>' + esc(a.nome) + '</dd></dl>' +
        '<div class="acts" style="margin-top:14px"><button class="btn sm" data-goscene="' + esc(c.sid) + '">' + I('target') + 'Ir para a cena</button></div></div>';
    }
    h += '<div><div class="ov" style="margin-bottom:10px">Neste ambiente</div><dl class="kv">' +
      ['iso', 'planta', 'vista'].map(function (t) {
        var n = a.cenas.filter(function (x) { return x.tipo_sym === t; }).length;
        return '<dt>' + TIPO[t] + '</dt><dd class="num">' + (n ? n : '<span class="hint">—</span>') + '</dd>';
      }).join('') + '</dl></div>';
    h += '<div class="tip"><div class="ov" style="margin-bottom:10px">Atalhos</div><dl class="kv"><dt>Seleciona a cena</dt><dd>clique</dd><dt>Vai para a cena</dt><dd>duplo clique</dd>' +
      '<dt>Filtrar ambientes</dt><dd>/</dd><dt>Próximo ambiente</dt><dd>↓</dd><dt>Mostrar ou esconder dicas</dt><dd>?</dd></dl></div>';
    return h;
  }

  /* ----- projeto ----- */
  function projMain() {
    var l = ambs(), pr = l.filter(pronto).length;
    var tabs = [['kit', 'Kit', l.length], ['planta', 'Planta e elétrica', null], ['pre', 'Predefinição', null], ['logos', 'Logos', null], ['exp', 'Exportar kit', null], ['ui', 'Interface', null]];
    return '<div class="mh"><div class="crumb"><span>Projeto</span></div>' +
      '<div class="mh-r"><div style="min-width:0"><h1>' + esc(S.projeto || 'Projeto') + '</h1><div class="meta">' +
        '<span><b class="num">' + l.length + '</b> ambientes</span><span><b class="num">' + totalCenas() + '</b> cenas no kit</span>' +
        (l.length ? (pr === l.length ? '<span class="chip ok nrm">' + I('check') + 'Tudo pronto</span>' : '<span class="chip warn nrm">' + I('alert') + (l.length - pr) + ' com aviso</span>') : '') +
      '</div></div><div class="acts"><button class="btn pri" id="expKit">' + I('export') + 'Exportar kit completo</button></div></div></div>' +
      '<nav class="tabs">' + tabs.map(function (t) {
        return '<button class="tab' + (S.ptab === t[0] ? ' on' : '') + '" data-ptab="' + t[0] + '">' + t[1] + (t[2] != null ? '<span class="badge num">' + t[2] + '</span>' : '') + '</button>';
      }).join('') + '</nav><div class="pane">' + ({ kit: projKit, pre: projPre, logos: projLogos, exp: projExp, planta: projPlanta, ui: projUi }[S.ptab])() + '</div>';
  }
  function projKit() {
    var l = ambs();
    if (!l.length) return '<div class="empty">' + I('layers') + '<b>Nenhum ambiente ainda</b><span>As cenas do modelo viram ambientes aqui.</span></div>';
    return '<div class="stack"><div class="cta"><div><b>Kit para o Canva</b><span class="tip">Uma pasta por ambiente e um dados.csv para o Criar em massa. Na aba Exportar kit você escolhe a pasta e gera as imagens.</span></div></div>' +
      '<section class="card tw"><table class="tbl"><thead><tr><th>Ambiente</th><th>Cenas</th><th></th></tr></thead><tbody>' +
      l.map(function (a) {
        var ch = '<div style="display:flex;gap:4px">' + ['iso', 'planta', 'vista'].filter(function (t) { return tem(a, t); }).map(function (t) { return '<span class="chip ' + t + '">' + TIPO[t] + '</span>'; }).join('') + '</div>';
        return '<tr style="cursor:pointer" data-amb="' + esc(a.chave) + '"><td><b style="font-weight:600">' + esc(a.nome) + '</b></td><td class="nw">' + ch + '</td>' +
          '<td>' + (pronto(a) ? '<span class="chip ok nrm">' + I('check') + 'Pronto</span>' : '<span class="chip warn nrm">' + I('alert') + 'Atenção</span>') + '</td></tr>';
      }).join('') + '</tbody></table></section>' +
      '<div><button class="btn ghost sm" id="refazer">' + (S.conf ? 'Confirmar: descartar as minhas correções' : 'Voltar ao agrupamento automático') + '</button></div></div>';
  }
  // Nome de arquivo no kit: ISO/PLANTA sem número quando há uma só; várias (e VISTA) numeradas.
  // Tem que ficar igual a Kit.plano_exportacao (kit.rb).
  function arquivosKit() {
    var out = [];
    ambs().forEach(function (a) {
      if (!a.chave) return;
      ['iso', 'planta', 'vista'].forEach(function (t) {
        var cs = a.cenas.filter(function (c) { return c.tipo_sym === t; });
        cs.forEach(function (c, i) {
          var rot = TIPO[t].toUpperCase();
          out.push({ pasta: a.nome.replace(/[\\\/:*?"<>|]/g, '_'), arq: ((cs.length > 1 || t === 'vista') ? rot + ' ' + pad(i + 1) : rot) + '.png', tipo: t });
        });
      });
    });
    return out;
  }
  function projExp() {
    var arq = arquivosKit(), pastas = {}, ordem = [];
    arq.forEach(function (x) { if (!pastas[x.pasta]) { pastas[x.pasta] = []; ordem.push(x.pasta); } pastas[x.pasta].push(x.arq); });
    var cotasN = (S.cotas ? arq.filter(function (x) { return x.tipo === 'iso'; }).length : 0) + (S.cotasP ? arq.filter(function (x) { return x.tipo === 'planta'; }).length : 0);
    var run = S.act.run, e = S.expo;
    function opt(l, d, ctl) { return '<div class="opt"><div class="l"><b>' + l + '</b><span class="tip">' + d + '</span></div>' + ctl + '</div>'; }
    var res = '';
    if (e && !run) {
      var falhas = (e.failed || []).map(function (f) { return f.name; }).join(', ');
      res = e.ok === false ? '<div class="callout warn">' + I('alert') + '<div><b>Não exportou</b><br>' + esc(e.error || '') + '</div></div>'
        : '<div class="callout ' + (falhas ? 'warn' : 'ok') + '">' + I(falhas ? 'alert' : 'check') + '<div><b>' + e.exported.length + ' imagens gravadas</b><br>' + esc(e.folder || '') +
          (falhas ? '<br>Falharam: ' + esc(falhas) : '') + ((e.avisos || []).length ? '<br>' + esc(e.avisos.join(' · ')) : '') + '</div></div>';
    }
    return '<div class="stack">' + res +
      '<section class="card"><div class="card-b">' +
      opt('Pasta do kit', 'Cada ambiente vira uma subpasta com o nome completo.', '<div style="display:flex;gap:8px;align-items:center;min-width:0"><span class="hint" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;max-width:260px" title="' + esc(S.pasta) + '">' + esc(S.pasta || 'Nenhuma escolhida') + '</span><button class="btn sm" id="pastaBtn">' + I('folder') + 'Escolher</button></div>') +
      opt('Largura das imagens', 'A altura segue a proporção de cada cena.', '<select id="largSel">' + [[3840, '3840 px (4K)'], [2560, '2560 px'], [1920, '1920 px']].map(function (r) { return '<option value="' + r[0] + '"' + (S.larg === r[0] ? ' selected' : '') + '>' + r[1] + '</option>'; }).join('') + '</select>') +
      opt('ISO também com cotas', 'Gera a ISO limpa e uma segunda "ISO - cotas" com largura, profundidade e altura.', '<label class="sw"><input type="checkbox" id="cotasSw"' + (S.cotas ? ' checked' : '') + '><i></i></label>') +
      opt('Cotas parciais de altura na ISO', 'Além da altura geral, cota cada nível: parede até a testeira (ex.: 2,50 m + 0,70 m). Só aparece na ISO com cotas.', '<label class="sw"><input type="checkbox" id="niveisSw"' + (S.niveis ? ' checked' : '') + '><i></i></label>') +
      opt('Planta também com cotas', 'Gera a planta limpa e uma segunda "PLANTA - cotas" com largura, profundidade e a área do piso.', '<label class="sw"><input type="checkbox" id="cotasPSw"' + (S.cotasP ? ' checked' : '') + '><i></i></label>') +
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
    function opt(l, d, ctl) { return '<div class="opt"><div class="l"><b>' + l + '</b><span class="tip">' + d + '</span></div>' + ctl + '</div>'; }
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
  function projPre() { return legado('Predefinição de exportação', 'pres', 'Fundo, resolução, corte automático, cotas e planta continuam lá.'); }
  function projLogos() { return legado('Logos', 'logos', 'Remover fundo, recolorir e exportar o PNG continuam lá.'); }
  function projUi() {
    function opt(l, d, ctl) { return '<div class="opt"><div class="l"><b>' + l + '</b><span class="tip">' + d + '</span></div>' + ctl + '</div>'; }
    return '<div class="stack"><section class="card"><div class="card-b">' +
      opt('Tema', 'Escuro é o padrão; o claro serve para sala bem iluminada.', '<div class="seg"><button data-tema="dark" class="' + (S.tema === 'dark' ? 'on' : '') + '">Escuro</button><button data-tema="light" class="' + (S.tema === 'light' ? 'on' : '') + '">Claro</button></div>') +
      opt('Dicas', 'Textos que explicam como usar cada tela. Também no botão do cabeçalho e na tecla ?.', '<label class="sw"><input type="checkbox" id="dicasSw"' + (S.dicas ? ' checked' : '') + '><i></i></label>') +
      opt('Interface clássica', 'A tela anterior continua disponível por um tempo, com todas as funções.', '<button class="btn" data-legado="">Abrir a clássica</button>') +
      '</div></section></div>';
  }
  function projDetails() {
    var l = ambs(), com = l.filter(function (a) { return !pronto(a); });
    return '<div><div class="ov" style="margin-bottom:10px">Precisa de atenção · ' + com.length + '</div>' +
      (com.length ? com.map(function (a) {
        var w = avs(a).filter(function (x) { return x.k === 'warn'; })[0];
        return '<button class="nav" data-amb="' + esc(a.chave) + '" style="padding:8px 4px;flex-direction:column;align-items:flex-start;gap:1px;height:auto"><span style="color:var(--fg);font-weight:600">' + esc(a.nome) + '</span><span class="hint">' + esc(w ? w.t : '') + '</span></button>';
      }).join('') : '<p class="hint" style="margin:0">Nenhum ambiente com aviso.</p>') + '</div>' +
      '<div><div class="ov" style="margin-bottom:10px">Resumo</div><dl class="kv"><dt>Ambientes</dt><dd class="num">' + l.length + '</dd><dt>Cenas no kit</dt><dd class="num">' + totalCenas() + '</dd>' +
      '<dt>Fora do kit</dt><dd class="num">' + (((S.ks && S.ks.fora) || []).length) + '</dd></dl></div>';
  }

  /* ----- atividade ----- */
  function activity() {
    var run = S.act.run, ic = { ok: 'check', warn: 'alert', info: 'info', err: 'alert' };
    var texto = run ? '<b>' + esc(S.act.txt) + '</b>' : (S.ks ? '<b>Pronto</b> · ' + ambs().length + ' ambientes · ' + totalCenas() + ' cenas no kit' : '<b>Lendo as cenas…</b>');
    return '<footer class="act"><div class="pg"><i style="width:' + (run ? S.act.pct : 0) + '%"></i></div>' +
      '<div class="act-bar"><span class="led' + (run ? ' run' : '') + '"></span><span class="tx">' + texto + '</span>' +
      '<button class="btn sm ghost" id="logBtn" aria-expanded="' + S.log + '">' + I('hist') + 'Atividade<span class="badge">' + S.hist.length + '</span></button></div>' +
      (S.log ? '<div class="act-log">' + (S.hist.length ? S.hist.map(function (h) {
        return '<div class="lg">' + I(ic[h.k] || 'info', h.k) + '<span>' + esc(h.t) + '</span><small>' + h.s + '</small></div>';
      }).join('') : '<div class="lg"><span class="hint">Nada por aqui ainda.</span></div>') + '</div>' : '') + '</footer>';
  }

  /* ---------- eventos ---------- */
  function irPara(chave) { S.view = 'amb'; S.amb = chave; S.sel = null; S.sb = false; S.dt = false; S.ren = false; renderAll(); }
  function q(id, fn) { var el = $(id); if (el) el.onclick = fn; }

  function bind() {
    $$('[data-amb]').forEach(function (b) { b.onclick = function () { irPara(b.getAttribute('data-amb')); }; });
    $$('[data-go="proj"]').forEach(function (b) { b.onclick = function () { S.view = 'proj'; S.sb = false; S.dt = false; renderAll(); }; });
    $$('[data-tab]').forEach(function (b) { b.onclick = function () { S.tab = b.getAttribute('data-tab'); renderAll(); }; });
    $$('[data-ptab]').forEach(function (b) { b.onclick = function () { S.ptab = b.getAttribute('data-ptab'); renderAll(); }; });
    $$('[data-scene]').forEach(function (r) {
      r.onclick = function (e) { if (e.target.closest('select,button,input')) return; S.sel = r.getAttribute('data-scene'); S.dt = false; renderAll(); };
      r.ondblclick = function (e) { if (e.target.closest('select,button,input')) return; su('ir_para_cena', r.getAttribute('data-scene')); toast('Indo para a cena'); };
      r.onkeydown = function (e) { if (e.key === 'Enter') r.click(); };
    });
    $$('[data-goscene]').forEach(function (b) { b.onclick = function () { su('ir_para_cena', b.getAttribute('data-goscene')); toast('Indo para a cena'); }; });
    $$('[data-merge]').forEach(function (b) {
      b.onclick = function () { S.pend = 'Ambientes juntados: ' + b.getAttribute('data-de') + ' → ' + b.getAttribute('data-merge'); su('kit_juntar', JSON.stringify({ de: b.getAttribute('data-de'), para: b.getAttribute('data-merge') })); };
    });
    $$('[data-ignorar]').forEach(function (b) { b.onclick = function () { S.pend = 'Cena tirada do kit'; su('kit_ignorar', JSON.stringify({ sid: b.getAttribute('data-ignorar'), ignorar: true })); }; });
    $$('[data-devolver]').forEach(function (b) { b.onclick = function () { S.pend = 'Cena devolvida ao kit'; su('kit_ignorar', JSON.stringify({ sid: b.getAttribute('data-devolver'), ignorar: false })); }; });
    $$('[data-mover]').forEach(function (sel) {
      sel.onchange = function () {
        var sid = sel.getAttribute('data-mover');
        if (sel.value === '__novo__') {
          var inp = document.createElement('input'); inp.type = 'text'; inp.className = 'novo'; inp.placeholder = 'nome do ambiente (Enter)';
          var feito = false;
          var enviar = function () {
            if (feito) return; feito = true;
            var nome = inp.value.replace(/^\s+|\s+$/g, '');
            if (nome) { S.pend = 'Cena movida para ' + nome; su('kit_mover', JSON.stringify({ sid: sid, amb: nome })); } else { renderAll(); }
          };
          inp.onkeydown = function (e) { if (e.key === 'Enter') enviar(); if (e.key === 'Escape') { feito = true; renderAll(); } };
          inp.onblur = enviar;
          sel.parentNode.replaceChild(inp, sel); inp.focus();
        } else {
          S.pend = 'Cena movida para ' + (sel.value || '(sem ambiente)'); su('kit_mover', JSON.stringify({ sid: sid, amb: sel.value }));
        }
      };
    });
    $$('[data-legado]').forEach(function (b) {
      b.onclick = function () { su('ui_trocar', JSON.stringify({ modo: 'classica', aba: b.getAttribute('data-legado') })); };
    });
    $$('[data-tema]').forEach(function (b) { b.onclick = function () { setTema(b.getAttribute('data-tema')); }; });
    var sw = $('#dicasSw'); if (sw) sw.onchange = function () { setDicas(sw.checked); };
    q('#tipBtn', function () { setDicas(!S.dicas); });
    q('#themeBtn', function () { setTema(S.tema === 'dark' ? 'light' : 'dark'); });
    q('#verBtn', function () { su('check_update'); toast('Procurando atualização…'); });
    q('#menuBtn', function () { S.sb = !S.sb; S.dt = false; renderAll(); });
    q('#dtBtn', function () { S.dt = !S.dt; S.sb = false; renderAll(); });
    q('#scrim', function () { S.sb = false; S.dt = false; renderAll(); });
    q('#logBtn', function () { S.log = !S.log; renderAll(); });
    q('#goBtn', function () { var a = curAmb(); if (a && a.cenas.length) { su('ir_para_cena', (S.sel && a.cenas.some(function (c) { return c.sid === S.sel; })) ? S.sel : a.cenas[0].sid); toast('Indo para a cena'); } });
    q('#revBtn', function () {
      var a = ambs().filter(function (x) { return x.sugestoes && x.sugestoes.length; })[0];
      if (a) { S.tab = 'cenas'; irPara(a.chave); } else { toast('Nenhuma sugestão de junção.'); }
    });
    q('#updGo', function () { S.upd.estado = 'baixando'; renderAll(); su('install_update', S.upd.rbz); });
    q('#updNo', function () { S.upd = null; renderAll(); });
    q('#refazer', function () {
      if (!S.conf) { S.conf = true; renderAll(); setTimeout(function () { if (S.conf) { S.conf = false; renderAll(); } }, 4000); }
      else { S.conf = false; S.pend = 'Correções descartadas: voltou ao agrupamento automático'; su('kit_refazer'); }
    });
    bindPlanta();
    q('#expKit', function () { S.view = 'proj'; S.ptab = 'exp'; renderAll(); });
    q('#expCfg', function () { S.view = 'proj'; S.ptab = 'exp'; renderAll(); });
    q('#expAmb', function () {
      if (!S.pasta) { toast('Escolha a pasta do kit primeiro'); S.view = 'proj'; S.ptab = 'exp'; renderAll(); return; }
      S.expo = null; S.act = { run: true, txt: 'Preparando a exportação…', pct: 0 }; log('info', 'Exportando o ambiente ' + (curAmb() ? curAmb().nome : '')); renderAll();
      su('kit_exportar', JSON.stringify({ pasta: S.pasta, largura: S.larg, cotas: S.cotas, cotas_planta: S.cotasP, cotas_niveis: S.niveis, ambientes: [S.amb] }));
    });
    q('#pastaBtn', function () { su('kit_pasta_escolher'); });
    var ls = $('#largSel'); if (ls) ls.onchange = function () { S.larg = parseInt(ls.value, 10) || 3840; };
    var cs = $('#cotasSw'); if (cs) cs.onchange = function () { S.cotas = cs.checked; renderAll(); };
    var nv = $('#niveisSw'); if (nv) nv.onchange = function () { S.niveis = nv.checked; };
    var cp = $('#cotasPSw'); if (cp) cp.onchange = function () { S.cotasP = cp.checked; renderAll(); };
    q('#goExp', function () {
      if (!S.pasta) { toast('Escolha a pasta do kit primeiro'); return; }
      S.expo = null; S.act = { run: true, txt: 'Preparando a exportação…', pct: 0 };
      log('info', 'Exportação do kit iniciada'); renderAll();
      su('kit_exportar', JSON.stringify({ pasta: S.pasta, largura: S.larg, cotas: S.cotas, cotas_planta: S.cotasP, cotas_niveis: S.niveis }));
    });
    q('#renBtn', function () { S.ren = true; renderAll(); var i = $('#renIn'); if (i) { i.focus(); i.select(); } });
    var ri = $('#renIn');
    if (ri) {
      var antigo = curAmb() ? curAmb().nome : '', ok = false;
      var fim = function () {
        if (ok) return; ok = true; S.ren = false;
        var nome = ri.value.replace(/^\s+|\s+$/g, '');
        if (nome && nome !== antigo) { S.pend = 'Ambiente renomeado: ' + antigo + ' → ' + nome; su('kit_renomear', JSON.stringify({ de: antigo, para: nome })); } else { renderAll(); }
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
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      var l = ambs().filter(function (a) { return !S.filter || a.nome.toLowerCase().indexOf(S.filter.toLowerCase()) >= 0; });
      if (!l.length) return;
      var i = -1; l.forEach(function (a, k) { if (a.chave === S.amb) i = k; });
      if (S.view !== 'amb') i = -1;
      var n = l[Math.max(0, Math.min(l.length - 1, i + (e.key === 'ArrowDown' ? 1 : -1)))];
      if (n) { e.preventDefault(); irPara(n.chave); }
    }
    if (e.key === 'Escape') { S.sb = false; S.dt = false; S.log = false; renderAll(); }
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
    S.ks = r || { ambientes: [], fora: [] };
    if (r && r.projeto) S.projeto = r.projeto;
    if (r && r.versao) S.versao = r.versao;
    if (!existe(S.amb)) {                                   // o ambiente atual sumiu (juntou, renomeou)
      var l = ambs();
      S.amb = (r && r.foco !== undefined && existe(r.foco)) ? r.foco : (l.length ? l[0].chave : null);
      S.ren = false;
    }
    var achou = false;
    ambs().forEach(function (a) { a.cenas.forEach(function (c) { if (c.sid === S.sel) achou = true; }); });
    if (!achou) S.sel = null;
    if (S.pend) { log('ok', S.pend); S.pend = null; }
    else if (primeira) { log('info', totalCenas() + ' cenas lidas em ' + ambs().length + ' ambientes'); }
    renderAll();
  };
  window.kitErro = function (msg) { log('err', 'Erro ao ler as cenas: ' + msg); S.act = { run: false, txt: '', pct: 0 }; toast('Erro ao ler as cenas'); renderAll(); };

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
    else if (t === 'pres') { S.view = 'amb'; S.tab = 'exp'; }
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
  window.kitPlano = function (pl) { S.plano = pl; };
  window.exportProgress = function (feito, nome, erro) {
    var tot = arquivosKit().length || feito;
    S.act = { run: true, txt: 'Exportando ' + feito + '/' + tot + ' · ' + nome, pct: Math.min(100, Math.round(feito * 100 / tot)) };
    if (erro) log('warn', 'Falhou em ' + nome);
    renderAll();
  };
  window.exportDone = function (r) {
    S.act = { run: false, txt: '', pct: 0 }; S.expo = r;
    if (r.ok === false) log('err', 'Exportação: ' + r.error);
    else log((r.failed && r.failed.length) ? 'warn' : 'ok', r.exported.length + ' imagens gravadas em ' + r.folder);
    renderAll();
  };
  var sujoT = null;
  window.mapaSujo = function () { clearTimeout(sujoT); sujoT = setTimeout(function () { su('kit_estado'); }, 900); };

  /* ---------- início ---------- */
  document.documentElement.setAttribute('data-theme', S.tema);
  renderAll();
  su('ux_get');
  su('kit_estado');
  su('kit_pasta');
  su('planta_get_cfg');
})();
