/* EVA Stand1 — interface nova: Predefinição, Render IA, Logos e Mapa de Artes.
   Usa os mesmos callbacks do Ruby da interface clássica (nada muda no lado do SketchUp).
   Carrega depois do ui2.js, que expõe window.EVA. Os cliques e campos desta parte são tratados
   por delegação (data-x / data-xi), então sobrevivem a cada redesenho da tela. */
(function () {
  'use strict';
  var E = window.EVA;
  if (!E) return;
  var S = E.S, su = E.su, esc = E.esc, I = E.I, $ = E.$, $$ = E.$$, opt = E.opt, sw = E.sw, cor = E.cor, tira = E.tira;
  var X = window.EVAX = {};

  /* ---------- estado ---------- */
  var VOCAB_PADRAO = ['TESTEIRA FRONTAL', 'TESTEIRA LATERAL', 'PAREDE FUNDO', 'PAREDE LATERAL', 'BACKDROP', 'LOGO PVC',
                      'SETA PVC', 'GRAFISMO PVC', 'PLACA ADESIVADA', 'MOLDURA P/ PORTA', 'FRENTE BALCÃO', 'LATERAL BALCÃO'];
  S.cfg = {}; S.cfgOk = false;
  S.rd = { tipo: 'estande', luz: 'frio', pub: true, crit: '', store: {}, prompts: {} };
  S.lg = { file: '', base: '', result: '', name: '', orig: '', res: '', msg: null, key: '', keyShow: false, keyOpen: true, hex: '#1A2DB8', eye: false, busy: false };
  S.mp = { amb: [], pecas: [], ativo: '', sel: null, sujo: false, ocupado: false, carregado: false, ligado: false,
           rev: { n: null, rotulo: null, proxima: 'R00', pendentes: 0, texto: null, removidas: 0, hist: [] },
           cap: { nome: '', qtd: 1, fv: false, obs: '', junto: false, sec: false }, flash: {}, vocab: VOCAB_PADRAO.slice(),
           modal: null, emitida: false, undo: null, cenas: true, destaque: true, etiquetas: true };
  var removidos = [];

  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  function fm(v) { return Number(v).toFixed(2).replace('.', ','); }
  function norm(s) { return String(s || '').replace(/\s+/g, ' ').replace(/^ | $/g, '').toUpperCase(); }
  function ui(texto, k) { E.log(k || 'info', texto); }

  /* ======================================================================
     PREFERÊNCIAS (mesmo arquivo da interface clássica)
     ====================================================================== */
  window.applySettings = function (s) {
    if (!s) return;
    S.cfg = s;
    if (s.pBg) S.fundo = s.pBg;
    if (s.lighting) S.rd.luz = s.lighting;
    if (typeof s.people === 'boolean') S.rd.pub = s.people;
    if (s.tipo) S.rd.tipo = s.tipo;
    if (typeof s.pIA === 'boolean') S.ia = s.pIA;
    if (s.pLinhas) S.linhas = s.pLinhas;
    if (s.pRes && s.pRes.w) S.larg = parseInt(s.pRes.w, 10) || S.larg;
    if (typeof s.pCorte === 'boolean') S.corte = s.pCorte;
    if (typeof s.pCortePct === 'number') S.cortePct = s.pCortePct;
    if (typeof s.pCotasIso === 'boolean') S.cotas = s.pCotasIso;
    if (typeof s.pCotasPlanta === 'boolean') S.cotasP = s.pCotasPlanta;
    if (typeof s.pCotasNiveis === 'boolean') S.niveis = s.pCotasNiveis;
    if (Array.isArray(s.mapaNomes) && s.mapaNomes.length) S.mp.vocab = s.mapaNomes.slice(0, 40).map(String);
    if (typeof s.criticals === 'string') S.rd.crit = s.criticals;
    if (typeof s.rbgApiKey === 'string' && s.rbgApiKey) { S.lg.key = s.rbgApiKey; S.lg.keyOpen = false; }
    if (s.sceneStore && typeof s.sceneStore === 'object') S.rd.store = s.sceneStore;
    S.cfgOk = true;
    E.renderAll();
  };

  // Grava tudo de uma vez (o Ruby troca o arquivo inteiro): parte do que veio e muda só o que a tela controla.
  X.salvar = function () {
    if (!S.cfgOk) return;       // nunca grava antes de ler: apagaria as preferências
    var o = {}, k;
    for (k in S.cfg) { if (S.cfg.hasOwnProperty(k) && !/^(sceneStore|rbgApiKey|ux|criticals)$/.test(k)) o[k] = S.cfg[k]; }
    o.pBg = S.fundo; o.lighting = S.rd.luz; o.people = S.rd.pub; o.tipo = S.rd.tipo; o.pIA = S.ia; o.pLinhas = S.linhas;
    o.mapaNomes = S.mp.vocab; o.pRes = { w: S.larg, h: Math.round(S.larg * 9 / 16) };
    o.pCorte = S.corte; o.pCortePct = S.cortePct; o.pCotasIso = S.cotas; o.pCotasPlanta = S.cotasP; o.pCotasNiveis = S.niveis;
    o.criticals = S.rd.crit;
    su('save_settings', JSON.stringify(o));
  };

  function seg(attr, lista, atual) {
    return '<div class="seg">' + lista.map(function (r) {
      return '<button data-x="' + attr + '" data-v="' + esc(r[0]) + '" class="' + (String(r[0]) === String(atual) ? 'on' : '') + '">' + r[1] + '</button>';
    }).join('') + '</div>';
  }
  function sel(field, lista, atual, extra) {
    return '<select data-xi="' + field + '"' + (extra || '') + '>' + lista.map(function (r) {
      return '<option value="' + esc(r[0]) + '"' + (String(r[0]) === String(atual) ? ' selected' : '') + '>' + r[1] + '</option>';
    }).join('') + '</select>';
  }

  /* ----- aba Predefinição ----- */
  X.pre = function () {
    return '<div class="stack">' +
      '<section class="card"><div class="card-b">' +
      opt('Pasta do kit', '', '<div style="display:flex;gap:8px;align-items:center;min-width:0"><span class="hint" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;max-width:260px" title="' + esc(S.pasta) + '">' + esc(S.pasta || 'Nenhuma escolhida') + '</span><button class="btn sm" id="pastaBtn">' + I('folder') + 'Escolher</button></div>') +
      opt('Estilo do print', 'Como está na cena: sai exatamente como no SketchUp. Otimizado para IA: muda o estilo só durante a exportação e devolve ao fim.',
        seg('pre-ia', [['0', 'Como está na cena'], ['1', 'Otimizado para IA']], S.ia ? '1' : '0')) +
      (S.ia ? opt('Linhas das arestas', 'Finas mantêm as arestas (separam planos de mesma cor). Sem linhas esconde todas.', sel('pre-linhas', [['finas', 'Finas (recomendado)'], ['sem', 'Sem linhas']], S.linhas)) : '') +
      opt('Fundo', 'Cor do fundo das imagens.', seg('pre-fundo', [['white', 'Branco'], ['black', 'Preto'], ['transparent', 'Transparente']], S.fundo)) +
      opt('Largura das imagens', 'A altura segue a proporção do que a cena enquadra.', sel('pre-larg', [[3840, '3840 px (4K)'], [2560, '2560 px (2K)'], [1920, '1920 px (FHD)'], [1280, '1280 px (HD)']], S.larg)) +
      opt('Corte automático', 'Corta ISO e planta no desenho, com a mesma margem nos quatro lados. Vistas e renders saem como a cena está.',
        '<div style="display:flex;gap:10px;align-items:center"><span class="hint">margem</span><input type="number" class="inp sm" data-xi="pre-pct" min="0" max="20" step="0.5" value="' + esc(S.cortePct) + '" style="width:64px"' + (S.corte ? '' : ' disabled') + '><span class="hint">%</span>' + sw('preCorte', S.corte) + '</div>') +
      '</div></section>' +
      '<section class="card"><div class="card-h"><h3>Detalhamento</h3></div><div class="card-b">' +
      opt('Cotas parciais de altura na ISO', 'Cota cada nível: parede até a testeira. Só aparece na ISO com cotas.', sw('preNiveis', S.niveis)) +
      '</div></section>' +
      '</div>';
  };

  /* ======================================================================
     RENDER IA (por ambiente)
     ====================================================================== */
  var TIPOS_PROJ = [['estande', 'Estande'], ['interna', 'Interna de estande'], ['externo', 'Estande externo'], ['cenografia', 'Cenografia']];
  function subsDe(sid) { return (S.rd.store[sid] && S.rd.store[sid].subs) || []; }
  // Cenas do Render IA: as do ambiente + outras que você incluir (vistas, renders, qualquer cena do modelo).
  function extrasLer() { try { return JSON.parse(localStorage.getItem('eva_rd_extra') || '{}'); } catch (e) { return {}; } }
  function extrasGravar(o) { try { localStorage.setItem('eva_rd_extra', JSON.stringify(o)); } catch (e) {} }
  function extrasChave(a) { return (S.projeto || '') + '|' + a.chave; }
  function extrasDe(a) {
    var ids = extrasLer()[extrasChave(a)] || [], vivas = {};
    E.todas().forEach(function (c) { vivas[c.sid] = c; });
    return ids.map(function (id) { return vivas[id]; }).filter(function (c) { return c && c.amb !== a.chave; });
  }
  function cenasRender(a) { return a.cenas.concat(extrasDe(a)); }
  function linhasGerais() { return String(S.rd.crit || '').split('\n').map(tira).filter(function (c) { return c !== ''; }); }

  X.render = function (a) {
    var lista = cenasRender(a);
    var gerais = '<section class="card"><div class="card-h"><h3>Ajustes do projeto</h3></div><div class="card-b">' +
      opt('Tipo de projeto', 'Muda o texto de base do prompt.', seg('rd-tipo', TIPOS_PROJ, S.rd.tipo)) +
      opt('Iluminação', '', seg('rd-luz', [['frio', 'Branco frio'], ['quente', 'Branco quente']], S.rd.luz)) +
      opt('Pessoas', '', seg('rd-pub', [['1', 'Com público'], ['0', 'Sem público']], S.rd.pub ? '1' : '0')) +
      '<div style="padding-top:12px;border-top:1px solid var(--line)"><b class="leg" style="margin-bottom:8px">Ajustes gerais</b>' +
      '<textarea class="inp area" data-xi="rd-crit" data-fid="rd-crit" rows="3" placeholder="Uma frase por linha">' + esc(S.rd.crit) + '</textarea></div></div></section>';
    var extras = extrasDe(a);
    var cartas = lista.map(function (c) {
      var subs = subsDe(c.sid), fora = !a.cenas.some(function (x) { return x.sid === c.sid; });
      var linhas = subs.map(function (it, i) {
        return '<div class="sub"><input class="inp" data-xi="rd-de" data-sid="' + esc(c.sid) + '" data-i="' + i + '" data-fid="de_' + esc(c.sid) + '_' + i + '" placeholder="Elemento (ex.: linhas amarelas das colunas)" value="' + esc(it.de) + '">' +
          '<span class="seta">→</span><input class="inp" data-xi="rd-para" data-sid="' + esc(c.sid) + '" data-i="' + i + '" data-fid="pa_' + esc(c.sid) + '_' + i + '" placeholder="Por / fica assim (ex.: fita LED branco frio)" value="' + esc(it.para) + '">' +
          '<button class="ib sm" data-x="rd-del" data-sid="' + esc(c.sid) + '" data-i="' + i + '" title="Remover ajuste" aria-label="Remover ajuste">' + I('x') + '</button></div>';
      }).join('');
      return '<section class="card"><div class="card-h"><div style="display:flex;gap:10px;align-items:center;min-width:0"><span class="chip ' + c.tipo_sym + '">' + esc(E.TIPO[c.tipo_sym]) + '</span><h3 style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap">' + esc(c.nome) + '</h3>' + (fora ? '<span class="hint">' + (c.amb ? 'de outro conjunto' : 'fora dos conjuntos') + '</span>' : '') + '</div>' +
        '<div style="display:flex;gap:8px">' + (fora ? '<button class="btn ghost sm" data-x="rd-tirar" data-sid="' + esc(c.sid) + '" title="Tirar esta cena do Render IA (ela continua no modelo)">Tirar</button>' : '') +
        '<button class="btn sm" data-x="rd-copy" data-nome="' + esc(c.nome) + '">Copiar prompt</button></div></div><div class="card-b">' +
        '<pre class="prompt" data-prompt="' + esc(c.nome) + '" data-x="rd-copy" data-nome="' + esc(c.nome) + '" title="Clique para copiar">' + esc(S.rd.prompts[c.nome] || 'Gerando…') + '</pre>' +
        '<div class="leg" style="margin:12px 0 6px">Ajustes da cena</div>' +
        linhas + '<button class="btn ghost sm" data-x="rd-add" data-sid="' + esc(c.sid) + '">＋ Adicionar ajuste</button></div></section>';
    }).join('');
    var jaTem = {}; lista.forEach(function (c) { jaTem[c.sid] = true; });
    var outras = E.todas().filter(function (c) { return !jaTem[c.sid]; });
    var seletor = outras.length ? '<section class="card"><div class="card-h"><h3>Incluir outra cena</h3></div><div class="card-b" style="padding:6px 8px">' +
      outras.map(function (c) {
        return '<div class="row pick" style="cursor:pointer;grid-template-columns:auto minmax(0,1fr) auto auto" data-x="rd-incluir" data-sid="' + esc(c.sid) + '" role="button" tabindex="0"><span class="chip ' + c.tipo_sym + '">' + esc(E.TIPO[c.tipo_sym]) + '</span><span class="t1">' + esc(c.nome) + '</span>' +
          '<span class="hint">' + (c.amb ? 'em outro conjunto' : 'fora dos conjuntos') + '</span><span class="hint">＋ incluir</span></div>';
      }).join('') + '</div></section>' : '';
    if (!lista.length) cartas = '<div class="empty" style="padding:20px 0">' + I('spark') + '<b>Sem cenas</b></div>';
    return '<div class="stack">' + gerais + cartas + seletor +
      '<div style="display:flex;gap:8px;flex-wrap:wrap"><button class="btn" data-x="rd-copyall">Copiar todos</button><button class="btn ghost" data-x="rd-txt">Salvar .txt</button></div></div>';
  };

  var buildT = null;
  X.build = function () {
    clearTimeout(buildT);
    buildT = setTimeout(function () {
      var a = E.curAmb();
      if (!a || S.view !== 'amb' || S.tab !== 'render' || !cenasRender(a).length) return;
      su('build_prompts', JSON.stringify({ scenes: cenasRender(a).map(function (c) { return c.nome; }), lighting: S.rd.luz, tipo: S.rd.tipo, people: S.rd.pub, general: linhasGerais() }));
    }, 300);
  };
  window.promptsDone = function (res) {
    (res || []).forEach(function (r) { S.rd.prompts[r.scene] = r.prompt; });
    $$('[data-prompt]').forEach(function (el) { el.textContent = S.rd.prompts[el.getAttribute('data-prompt')] || 'Gerando…'; });
  };
  window.buildError = function (m) { ui('Erro ao gerar prompt: ' + (m || 'falha'), 'err'); E.toast('Erro: ' + (m || 'falha ao gerar')); };
  window.promptsTxtDone = function (r) {
    if (r && r.error) { ui('Erro ao salvar o .txt: ' + r.error, 'err'); E.toast('Erro ao salvar: ' + r.error); }
    else if (r) { ui('Prompts salvos em ' + r, 'ok'); E.toast('Prompts salvos'); }
  };
  function copiar(texto, msg) {
    var ta = document.createElement('textarea');
    ta.value = texto; document.body.appendChild(ta); ta.select();
    try { document.execCommand('copy'); E.toast(msg); } catch (e) { E.toast('Não foi possível copiar'); }
    document.body.removeChild(ta);
  }
  var subsT = {};
  function salvarSubs(sid) {
    clearTimeout(subsT[sid]);
    subsT[sid] = setTimeout(function () {
      su('save_scene_subs', JSON.stringify({ sid: sid, subs: subsDe(sid) }));
      X.build();
    }, 450);
  }
  function garanteStore(sid) { if (!S.rd.store[sid]) S.rd.store[sid] = {}; if (!S.rd.store[sid].subs) S.rd.store[sid].subs = []; return S.rd.store[sid].subs; }

  /* ======================================================================
     LOGOS
     ====================================================================== */
  function lgMsg(k, t) { S.lg.msg = t ? { k: k, t: String(t).replace(/^[✓✗]\s*/, '') } : null; }
  function validHex(h) { return /^#[0-9a-fA-F]{6}$/.test(h); }

  X.logos = function () {
    var L = S.lg, tem = !!L.file;
    var chave = '<section class="card"><div class="card-h"><h3>Chave da API remove.bg</h3><div style="display:flex;gap:8px;align-items:center">' +
      '<span class="chip ' + (L.key ? 'ok' : 'warn') + ' nrm" id="apiBadge">' + (L.key ? '✓ Conectada' : 'Sem chave') + '</span>' +
      '<button class="btn ghost sm" data-x="lg-keytoggle">' + (L.keyOpen ? 'Recolher' : 'Editar') + '</button></div></div>' +
      (L.keyOpen ? '<div class="card-b"><div style="display:flex;gap:8px;align-items:center"><input class="inp" style="flex:1" type="' + (L.keyShow ? 'text' : 'password') + '" data-xi="lg-key" data-fid="lg-key" placeholder="Cole sua API key aqui…" value="' + esc(L.key) + '">' +
        '<button class="btn sm" data-x="lg-keyvis">' + (L.keyShow ? 'Ocultar' : 'Mostrar') + '</button></div>' +
        '<a href="#" data-x="lg-getkey" style="display:inline-block;margin-top:8px;font-size:12.5px">Obter key gratuita →</a></div>' : '') + '</section>';
    var arq = '<section class="card"><div class="card-h"><h3>Imagem da logo</h3></div><div class="card-b">' +
      '<div style="display:flex;gap:8px;align-items:center"><input class="inp" style="flex:1" readonly placeholder="Nenhum arquivo selecionado" value="' + esc(L.file ? L.file.replace(/.*[\\/]/, '') : '') + '"><button class="btn" data-x="lg-choose">Selecionar…</button></div>' +
      '<div class="drop" id="logoDrop">' + I('export') + ' Arraste um PNG ou JPEG aqui</div></div></section>';
    var prev = tem ? '<div class="logo-grid"><div><div class="leg" style="margin-bottom:6px">Original</div><div class="logo-box">' + (L.orig ? '<img alt="" src="' + esc(L.orig) + '">' : '<span class="hint">Sem prévia</span>') + '</div></div>' +
      '<div><div class="leg" style="margin-bottom:6px">Resultado</div><div class="logo-box res">' + (L.res ? '<img alt="" src="' + esc(L.res) + '">' : '<span class="hint">Aguardando processamento</span>') + '</div></div></div>' : '';
    var tint = tem ? '<section class="card"><div class="card-h"><h3>Recolorir logo</h3></div><div class="card-b"><div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap">' +
      '<input type="color" data-xi="lg-color" value="' + esc(validHex(L.hex) ? L.hex : '#1A2DB8') + '" style="width:40px;height:34px;padding:0;border:1px solid var(--line2);border-radius:8px;background:none;cursor:pointer">' +
      '<input class="inp" style="width:110px" data-xi="lg-hex" data-fid="lg-hex" maxlength="7" placeholder="#RRGGBB" value="' + esc(L.hex) + '">' +
      '<button class="btn sm' + (L.eye ? ' pri' : '') + '" data-x="lg-eye" title="Captura a cor de uma face do modelo">⊙ Conta-gotas</button>' +
      '<button class="btn sm" data-x="lg-tint">Aplicar cor</button></div>' +
      '</div></section>' : '';
    var st = L.msg ? '<div class="callout ' + (L.msg.k === 'ok' ? 'ok' : (L.msg.k === 'err' ? '' : 'info')) + '">' + I(L.msg.k === 'ok' ? 'check' : (L.msg.k === 'err' ? 'alert' : 'info')) + '<div class="grow">' + esc(L.msg.t) + '</div></div>' : '';
    return '<div class="stack">' + chave + arq + prev + tint + st +
      '<div style="display:flex;gap:8px;flex-wrap:wrap"><button class="btn pri" data-x="lg-rembg"' + (tem && !L.busy ? '' : ' disabled') + '>' + I('wand') + (L.busy ? 'Processando…' : 'Remover fundo') + '</button>' +
      '<button class="btn" data-x="lg-save"' + (tem ? '' : ' disabled') + '>' + I('export') + 'Salvar PNG…</button></div></div>';
  };

  window.setLogoFile = function (path, dataUrl) {
    var L = S.lg;
    L.file = path; L.base = path; L.result = ''; L.res = ''; L.orig = dataUrl || '';
    L.name = String(path).replace(/.*[\\/]/, '').replace(/\.[^.]+$/, '');
    lgMsg('', ''); E.renderAll();
  };
  window.dropError = function (m) { lgMsg('err', '✗ ' + m); E.renderAll(); };
  window.setPickedColor = function (hex) {
    S.lg.eye = false;
    if (hex && validHex(hex)) { S.lg.hex = hex.toUpperCase(); lgMsg('ok', '✓ Cor capturada: ' + hex.toUpperCase()); }
    else lgMsg('', 'Conta-gotas cancelado.');
    E.renderAll();
  };
  window.tintDone = function (r) {
    if (r.ok) { S.lg.result = r.path; S.lg.res = r.data || ''; lgMsg('ok', '✓ Cor aplicada. Pode trocar a cor quantas vezes quiser.'); ui('Logo recolorida', 'ok'); }
    else lgMsg('err', '✗ ' + r.error);
    E.renderAll();
  };
  window.removeBgDone = function (r) {
    S.lg.busy = false;
    if (r.ok) { S.lg.result = r.path; S.lg.base = r.path; S.lg.res = r.data || ''; lgMsg('ok', '✓ Fundo removido com sucesso.'); ui('Fundo da logo removido', 'ok'); }
    else { lgMsg('err', '✗ ' + r.error); ui('Remover fundo falhou: ' + r.error, 'err'); }
    E.renderAll();
  };
  window.saveLogoDone = function (r) {
    if (r.ok) { lgMsg('ok', '✓ PNG salvo em: ' + r.path); ui('Logo salva em ' + r.path, 'ok'); }
    else lgMsg('err', '✗ ' + r.error);
    E.renderAll();
  };
  window.apiKeySaved = function (ok, tem) {
    var b = $('#apiBadge'); if (!b || !tem) return;
    b.className = 'chip ' + (ok ? 'ok' : 'warn') + ' nrm'; b.textContent = ok ? '✓ Salva' : '✗ Falha ao salvar';
  };
  function soltouArquivo(f) {
    if (!f) { lgMsg('err', 'Não consegui ler o arquivo arrastado.'); E.renderAll(); return; }
    if (!/image\/(png|jpeg)/.test(f.type) && !/\.(png|jpe?g)$/i.test(f.name)) { lgMsg('err', 'Arraste um arquivo PNG ou JPEG.'); E.renderAll(); return; }
    lgMsg('', 'Carregando ' + f.name + '…'); E.renderAll();
    var r = new FileReader();
    r.onload = function () { su('load_logo_data', JSON.stringify({ name: f.name, data: r.result })); };
    r.onerror = function () { lgMsg('err', 'Falha ao ler o arquivo.'); E.renderAll(); };
    r.readAsDataURL(f);
  }
  // Soltar um arquivo fora da área não pode fazer o navegador do SketchUp abrir a imagem.
  window.addEventListener('dragover', function (e) { e.preventDefault(); var d = e.target.closest && e.target.closest('#logoDrop'); if (d) d.classList.add('drag'); }, false);
  window.addEventListener('dragleave', function (e) { var d = $('#logoDrop'); if (d) d.classList.remove('drag'); }, false);
  window.addEventListener('drop', function (e) {
    e.preventDefault();
    var d = e.target.closest && e.target.closest('#logoDrop');
    if (d) { d.classList.remove('drag'); soltouArquivo(e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]); }
  }, false);

  /* ======================================================================
     MAPA DE ARTES
     ====================================================================== */
  var M = S.mp, salvaT = null;
  function pecasDe(id) { return M.pecas.filter(function (p) { return p.amb === id; }); }
  function peca(id) { return M.pecas.filter(function (p) { return p.id === id; })[0]; }
  function mapaAmbDe(a) { if (!a) return null; var n = norm(a.nome); return M.amb.filter(function (x) { return norm(x.nome) === n; })[0] || null; }
  function ambValido(id) { return M.amb.some(function (a) { return a.id === id; }); }

  function mpSalvar() { clearTimeout(salvaT); salvaT = setTimeout(mpSalvarAgora, 350); }
  function mpSalvarAgora() {
    clearTimeout(salvaT); salvaT = null;
    su('mapa_salvar', JSON.stringify({
      ambientes: M.amb.map(function (a) { return { id: a.id, nome: a.nome }; }), ativo: M.ativo,
      ordem: M.pecas.map(function (p) { return p.id; }),
      pecas: M.pecas.map(function (p) { return { id: p.id, amb: p.amb, nome: p.nome, qtd: p.qtd, fv: p.fv, obs: p.obs }; }),
      removidos: removidos
    }));
    removidos = [];
  }
  function mpFlush() { if (salvaT) mpSalvarAgora(); }

  // Cada ambiente do kit tem o seu ambiente no Mapa (pelo nome): criado na primeira vez que a aba abre.
  function garantirAmb(a) {
    var x = mapaAmbDe(a); if (x) return x;
    if (M.amb.length === 1 && /^AMBIENTE \d+$/.test(M.amb[0].nome) && !pecasDe(M.amb[0].id).length) {
      M.amb[0].nome = norm(a.nome); mpSalvarAgora(); return M.amb[0];
    }
    var n = 0; M.amb.forEach(function (z) { var k = parseInt(String(z.id).replace(/\D/g, ''), 10) || 0; if (k > n) n = k; });
    x = { id: 'a' + (n + 1), nome: norm(a.nome) };
    M.amb.push(x); mpSalvarAgora(); return x;
  }
  X.renomeou = function (antigo, novo) {
    if (!M.carregado) return;
    var n = norm(antigo), x = M.amb.filter(function (z) { return norm(z.nome) === n; })[0];
    if (x) { x.nome = norm(novo); mpSalvarAgora(); }
  };

  window.mapaEstado = function (s) {
    M.amb = s.ambientes || []; M.pecas = s.pecas || []; M.rev = s.rev || M.rev; M.ativo = s.ativo;
    M.carregado = true; M.sujo = false;
    M.flash = {}; (s.novos || []).forEach(function (id) { M.flash[id] = true; });
    if (s.emitida) { M.modal = 'rev'; M.emitida = true; }
    E.renderAll();
    if (s.novos && s.novos.length) {
      var el = $('.mp-card[data-id="' + s.novos[0] + '"]');
      if (el && el.scrollIntoView) el.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
    }
  };
  window.mapaSelecao = function (sl) {
    M.sel = sl;
    var box = $('#mpCapBox'); if (box) box.innerHTML = capHtml();
  };
  window.mapaProgresso = function (feitos, total) {
    M.ocupado = true;
    S.act = { run: true, txt: 'Desenhando ' + feitos + '/' + total + ' peça(s)…', pct: total ? Math.round(feitos * 100 / total) : 0 };
    E.renderAll();
  };
  window.mapaStatus = function (msg, ok) {
    M.ocupado = false; S.act = { run: false, txt: '', pct: 0 };
    ui(msg, ok ? 'ok' : 'warn'); E.toast(msg); E.renderAll();
  };
  X.sujo = function () { M.sujo = true; var b = $('#mpSujo'); if (b) b.style.display = ''; };

  function svgPeca(prev, w, h, bw, bh) {
    var pd = Math.max(w, h) * 0.04, W = w + 2 * pd, H = h + 2 * pd, d = '';
    function poly(pts) { return pts.map(function (p, i) { return (i ? 'L' : 'M') + (p[0] + pd).toFixed(3) + ' ' + (h - p[1] + pd).toFixed(3); }).join('') + 'Z'; }
    (prev || []).forEach(function (f) { d += poly(f.o); (f.h || []).forEach(function (hh) { d += poly(hh); }); });
    return '<svg viewBox="0 0 ' + W.toFixed(3) + ' ' + H.toFixed(3) + '" width="' + bw + '" height="' + bh + '" preserveAspectRatio="xMidYMid meet"><path class="mp-shape" fill-rule="evenodd" stroke-width="' +
      (Math.max(W, H) * 0.007).toFixed(4) + '" d="' + d + '"/></svg>';
  }
  function medida(p) { return fm(p.w_m) + ' × ' + fm(p.h_m) + ' m'; }

  function recentes() { try { return JSON.parse(localStorage.getItem('eva_mapa_nomes') || '[]'); } catch (e) { return []; } }
  function lembrarNome(n) {
    if (!n) return;
    try { var r = recentes().filter(function (x) { return x !== n; }); r.unshift(n); localStorage.setItem('eva_mapa_nomes', JSON.stringify(r.slice(0, 8))); } catch (e) {}
  }
  function limparNomes(txt) {
    var vis = {}, out = [];
    String(txt || '').split('\n').forEach(function (l) {
      var n = l.replace(/\s+/g, ' ').replace(/^ | $/g, '').slice(0, 60), k = n.toLowerCase();
      if (n && !vis[k] && out.length < 40) { vis[k] = 1; out.push(n); }
    });
    return out;
  }

  // Captura ao vivo da seleção do SketchUp (redesenhada à parte, para não perder o que você digita).
  function capHtml() {
    var sl = M.sel, c = M.cap, a = E.curAmb(), x = mapaAmbDe(a);
    if (!sl || !sl.n) return '<div class="cap-empty">' + I('target') + '<div><b>Selecione a arte no SketchUp</b></div></div>';
    if (!sl.pecas || !sl.pecas.length) return '<div class="cap-empty">' + I('alert') + '<div><b>A seleção não tem arte para medir</b></div></div>';
    var ps = sl.pecas, um = ps.length === 1, dup = ps.filter(function (p) { return p.dup; })[0];
    var prev = um ? svgPeca(ps[0].prev, ps[0].w_m, ps[0].h_m, 150, 104)
                  : ps.slice(0, 8).map(function (p) { return p.prev ? svgPeca(p.prev, p.w_m, p.h_m, 62, 46) : ''; }).join('');
    var sub = um ? (ps[0].furos ? ps[0].furos + ' recorte(s) · ' : '') + (ps[0].material || '') + (ps[0].bbox ? ' · caixa envolvente do item' : '')
                 : '';
    var aviso = '';
    if (sl.grande) aviso = '⚠ Seleção grande (' + sl.total + ' peças): selecione só a arte.';
    else if (sl.parcial) aviso = '⚠ Seleção muito grande para pré-visualizar por inteiro (' + sl.parcial + ').';
    else if (dup) aviso = '⚠ ' + (um ? 'Já está na lista como «' + dup.dup + '».' : 'Parte da seleção já está na lista («' + dup.dup + '»).');
    var ph = um ? (ps[0].sugerido ? 'Nome da peça (padrão: ' + ps[0].sugerido + ')' : 'Nome da peça (ex.: TESTEIRA FRONTAL)') : 'Nome base (opcional): vira «NOME 1», «NOME 2»…';
    var rec = recentes().slice(0, 6), vis = {};
    var chips = '<span class="mp-chip act" data-x="mp-editnomes" title="Editar a lista de nomes rápidos">✎ Nomes</span><span class="mp-chip act" data-x="mp-addnome" title="Salvar o nome digitado nos nomes rápidos">＋ Salvar nome</span>';
    rec.forEach(function (n) { vis[n] = 1; chips += '<span class="mp-chip rec" data-x="mp-chip" data-n="' + esc(n) + '">' + esc(n) + '</span>'; });
    M.vocab.forEach(function (n) { if (!vis[n]) chips += '<span class="mp-chip" data-x="mp-chip" data-n="' + esc(n) + '">' + esc(n) + '</span>'; });
    return '<div class="cap-form"><div class="cap-prev">' + prev + '</div><div class="cap-fields">' +
      '<div class="cap-title">' + (um ? medida(ps[0]) : sl.total + ' peças na seleção') + (x ? '<span class="chip ok nrm" style="margin-left:10px">→ ' + esc(x.nome) + '</span>' : '') + '</div>' +
      '<div class="hint">' + esc(sub) + '</div>' + (aviso ? '<div class="cap-warn">' + esc(aviso) + '</div>' : '') +
      '<input class="inp" data-xi="mp-nome" data-fid="mp-nome" maxlength="90" autocomplete="off" placeholder="' + esc(ph) + '" value="' + esc(c.nome) + '">' +
      '<div class="mp-chips">' + chips + '</div>' +
      '<div class="cap-opts"><div class="stepper"><button data-x="mp-qm" aria-label="Menos">−</button><input type="number" min="1" data-xi="mp-qtd" data-fid="mp-qtd" value="' + c.qtd + '"><button data-x="mp-qp" aria-label="Mais">+</button><span>und.</span></div>' +
      '<button class="tog' + (c.fv ? ' on' : '') + '" data-x="mp-fv" title="A arte é impressa dos dois lados">Frente e verso</button>' +
      '<label class="chk" title="Junta TUDO o que está selecionado numa peça só (largura total × altura máxima). Útil para uma frase com várias letras soltas."><input type="checkbox" data-xi="mp-junto"' + (c.junto ? ' checked' : '') + '> Juntar seleção</label>' +
      '<label class="chk" title="Painel modulado (ex.: parede de vidro em octanorm): junta as seções numa peça só com a medida total, desenha cada seção no lugar e cota seção por seção."><input type="checkbox" data-xi="mp-sec"' + (c.sec ? ' checked' : '') + '> Seccionado</label></div>' +
      '<div class="cap-row2"><input class="inp" style="flex:1;min-width:160px" data-xi="mp-obs" data-fid="mp-obs" maxlength="140" autocomplete="off" placeholder="Observação (sai em vermelho)" value="' + esc(c.obs) + '">' +
      '<button class="btn pri" data-x="mp-add"' + (sl.grande ? ' disabled' : '') + '>' + (dup ? '＋ Adicionar mesmo assim' : (um ? '＋ Adicionar' : '＋ Adicionar ' + ps.length + ' peças')) + '</button></div></div></div>';
  }

  function bannerRev() {
    var r = M.rev;
    if (!M.pecas.length) return '';
    if (r.n === null) return '<div class="callout info">' + I('info') + '<div class="grow">Nenhuma revisão emitida.</div><button class="btn sm" data-x="mp-rev">Emitir R00</button></div>';
    if (r.pendentes > 0) return '<div class="callout">' + I('alert') + '<div class="grow"><b>' + r.pendentes + ' alteração(ões)</b> desde a ' + esc(r.rotulo) + '.</div><button class="btn sm" data-x="mp-rev">Ver lista e emitir ' + esc(r.proxima) + '</button></div>';
    return '<div class="callout ok">' + I('check') + '<div class="grow">Em dia com a <b>' + esc(r.rotulo) + '</b>.</div><button class="btn sm" data-x="mp-rev">Ver revisões</button></div>';
  }

  function cartaoPeca(p) {
    var cls = p.st === 'perdida' ? ' perd' : (p.dif ? (p.dif.tipo === 'nova' ? ' nova' : ' alt') : '');
    var dif = p.dif ? '<div class="mp-dif ' + (p.dif.tipo === 'nova' ? 'nova' : 'alt') + '">● ' + (p.dif.tipo === 'nova' ? '' : 'ALTERADA desde ' + esc(M.rev.rotulo || '') + ': ') + esc(p.dif.itens.join(' · ')) + '</div>' : '';
    var av = '';
    if (p.st === 'perdida') av = '<div class="mp-aviso perd">⚠ ' + esc(p.aviso || 'Origem perdida.') + '</div>';
    else if (p.st === 'parcial') av = '<div class="mp-aviso parc">⚠ ' + esc(p.aviso || '') + '</div>';
    else if (p.aviso) av = '<div class="mp-aviso">ℹ ' + esc(p.aviso) + '</div>';
    var opts = M.amb.map(function (z) { return '<option value="' + esc(z.id) + '"' + (z.id === p.amb ? ' selected' : '') + '>' + esc(z.nome) + '</option>'; }).join('');
    return '<div class="mp-card' + cls + (M.flash[p.id] ? ' flash' : '') + '" data-id="' + esc(p.id) + '">' +
      '<div class="mp-top"><div class="mp-thumb">' + svgPeca(p.prev, p.w_m, p.h_m, 76, 56) + '</div><div class="mp-main">' +
      '<input class="inp bare" data-xi="mp-pnome" data-pid="' + esc(p.id) + '" data-fid="pn_' + esc(p.id) + '" maxlength="90" value="' + esc(p.nome) + '" title="Clique para renomear">' +
      '<div class="mp-med" title="' + (p.modo === 'bbox' ? 'Caixa envolvente do item: largura total × altura máxima' : 'Medida das faces selecionadas') + '">' + medida(p) +
      (p.furos ? ' <span class="hint">· ' + p.furos + ' recorte(s)</span>' : '') + (p.sec ? ' <span class="chip nrm">seccionado</span>' : '') + '</div>' + dif + '</div>' +
      '<button class="ib sm" data-x="mp-del" data-pid="' + esc(p.id) + '" title="Remover peça" aria-label="Remover peça">' + I('x') + '</button></div>' +
      '<div class="mp-row"><div class="stepper"><button data-x="mp-pqm" data-pid="' + esc(p.id) + '" aria-label="Menos">−</button><input type="number" min="1" data-xi="mp-pqtd" data-pid="' + esc(p.id) + '" data-fid="pq_' + esc(p.id) + '" value="' + p.qtd + '"><button data-x="mp-pqp" data-pid="' + esc(p.id) + '" aria-label="Mais">+</button></div>' +
      '<button class="tog' + (p.fv ? ' on' : '') + '" data-x="mp-pfv" data-pid="' + esc(p.id) + '">Frente e verso</button><span style="flex:1"></span>' +
      '<button class="btn ghost sm" data-x="mp-trocar" data-pid="' + esc(p.id) + '" title="Selecione a nova arte no SketchUp e clique: troca a ORIGEM mantendo nome, quantidade e conjunto">⟳ Trocar origem</button></div>' +
      '<div class="mp-row"><input class="inp" style="flex:1;min-width:140px" data-xi="mp-pobs" data-pid="' + esc(p.id) + '" data-fid="po_' + esc(p.id) + '" maxlength="140" placeholder="Observação (sai em vermelho)" value="' + esc(p.obs || '') + '">' +
      '<select data-xi="mp-pamb" data-pid="' + esc(p.id) + '" title="Mover para outro ambiente">' + opts + '</select></div>' + av + '</div>';
  }

  X.artes = function (a) {
    if (!M.carregado) return '<div class="empty">' + I('image') + '<b>Lendo o Mapa de Artes…</b></div>';
    var x = mapaAmbDe(a);
    if (!x) return '<div class="empty">' + I('image') + '<b>Preparando o conjunto no Mapa…</b></div>';
    var ps = pecasDe(x.id);
    var desfazer = M.undo ? '<div class="callout info">' + I('info') + '<div class="grow">Peça «' + esc(M.undo.nome) + '» removida.</div><button class="btn sm" data-x="mp-undo">Desfazer</button></div>' : '';
    return '<div class="stack"><section class="card"><div class="card-h"><h3>Adicionar peça</h3></div><div class="card-b" id="mpCapBox">' + capHtml() + '</div></section>' +
      bannerRev() + desfazer +
      '<div style="display:flex;align-items:center;gap:10px;flex-wrap:wrap"><b style="font-weight:600">' + ps.length + ' ' + (ps.length === 1 ? 'peça' : 'peças') + ' neste conjunto</b>' +
      '<span class="hint" id="mpSujo" style="display:' + (M.sujo ? '' : 'none') + ';color:var(--warn)">● Modelo alterado</span><span style="flex:1"></span>' +
      '<button class="btn ghost sm" data-x="mp-atualizar" title="Relê do modelo a medida de todas as peças">' + I('refresh') + 'Atualizar do modelo</button>' +
      '<button class="btn pri sm" data-x="mp-gerar-um"' + (M.ocupado || !ps.length ? ' disabled' : '') + '>Gerar mapa deste conjunto</button></div>' +
      (ps.length ? '<div class="mp-grid">' + ps.map(cartaoPeca).join('') + '</div>' : '<div class="empty" style="padding:28px 0">' + I('image') + '<b>Nenhuma peça neste conjunto</b></div>') + '</div>';
  };

  // Projeto: revisões, geração do mapa de todos os ambientes, PDF, nomes rápidos.
  X.mapa = function () {
    if (!M.carregado) return '<div class="empty">' + I('image') + '<b>Lendo o Mapa de Artes…</b></div>';
    var kit = E.ambs(), total = M.pecas.length;
    var linhas = M.amb.filter(function (z) { return pecasDe(z.id).length || kit.some(function (a) { return norm(a.nome) === norm(z.nome); }); }).map(function (z) {
      var n = pecasDe(z.id).length, noKit = kit.some(function (a) { return norm(a.nome) === norm(z.nome); });
      return '<tr><td><b style="font-weight:600">' + esc(z.nome) + '</b></td><td class="num">' + n + '</td><td>' + (noKit ? '<span class="chip ok nrm">' + I('check') + 'No kit</span>' : '<span class="chip warn nrm">' + I('alert') + 'Sem conjunto no kit</span>') + '</td></tr>';
    }).join('');
    var comPecas = M.amb.filter(function (z) { return pecasDe(z.id).length; }).length;
    return '<div class="stack">' + bannerRev() +
      '<section class="card"><div class="card-b">' +
      opt('Cena 16:9', 'Cria (ou atualiza no lugar) uma cena enquadrando cada prancha.', sw('mpCenas', M.cenas)) +
      opt('Destacar alterações', 'Marca na prancha o que mudou desde a última revisão.', sw('mpDest', M.destaque)) +
      opt('Etiquetas', 'Nome e medida ao lado de cada peça.', sw('mpEtiq', M.etiquetas)) +
      opt('Nomes rápidos', 'Botões de nome no painel de captura. Valem para todos os projetos.', '<button class="btn sm" data-x="mp-editnomes">✎ Editar lista</button>') +
      '</div></section>' +
      '<section class="card"><div class="card-h"><h3>Conjuntos do mapa</h3><span class="hint">' + total + ' peça(s)' + (M.rev.rotulo ? ' · última revisão ' + esc(M.rev.rotulo) : ' · nenhuma revisão emitida') + '</span></div>' +
      (linhas ? '<table class="tbl"><thead><tr><th>Conjunto</th><th class="num">Peças</th><th></th></tr></thead><tbody>' + linhas + '</tbody></table>' : '<div class="card-b"><span class="hint">Nenhuma peça ainda.</span></div>') + '</section>' +
      '<div style="display:flex;gap:8px;flex-wrap:wrap">' +
      '<button class="btn pri" data-x="mp-gerar-todos"' + (M.ocupado || !comPecas ? ' disabled' : '') + '>Gerar mapa · ' + comPecas + ' conjunto(s) · ' + total + ' peça(s)</button>' +
      '<button class="btn" data-x="mp-pdf"' + (M.ocupado || !comPecas ? ' disabled' : '') + ' title="Gera (ou atualiza) as pranchas e salva um PDF: página de resumo com todas as peças + uma prancha 16:9 por conjunto">📄 PDF</button>' +
      (M.ocupado ? '<button class="btn ghost" data-x="mp-cancelar">✕ Cancelar</button>' : '') +
      '<button class="btn ghost" data-x="mp-atualizar">' + I('refresh') + 'Atualizar do modelo</button></div></div>';
  };

  function gerar(ids, pdf) {
    mpFlush();
    if (!ids.length) { E.toast('Adicione peças a um conjunto primeiro'); return; }
    M.ocupado = true;
    S.act = { run: true, txt: pdf ? 'Escolha onde salvar o PDF…' : 'Atualizando as medidas do modelo…', pct: 0 };
    ui(pdf ? 'Gerando mapa e PDF' : 'Gerando o mapa de artes', 'info');
    S.log = true; S.logTab = 'hist';
    su('mapa_gerar', JSON.stringify({ ambientes: ids, cenas: M.cenas, labels: M.etiquetas, destaque: M.destaque, pdf: !!pdf }));
    E.renderAll();
  }

  X.overlay = function () {
    if (M.modal === 'nomes') {
      return '<div class="modal-back" data-x="mp-fechar"><div class="modal" role="dialog" aria-label="Nomes rápidos"><div class="modal-h"><b>Nomes rápidos</b><button class="ib sm" data-x="mp-fechar" aria-label="Fechar">' + I('x') + '</button></div>' +
        '' +
        '<textarea class="inp area" id="mpNomesTxt" data-fid="mp-nomestxt" spellcheck="false" rows="10">' + esc(M.vocab.join('\n')) + '</textarea>' +
        '<div class="modal-f"><button class="btn ghost sm" data-x="mp-nomespadrao">Restaurar padrão</button><span style="flex:1"></span><button class="btn" data-x="mp-fechar">Cancelar</button><button class="btn pri" data-x="mp-nomessalvar">Salvar</button></div></div></div>';
    }
    if (M.modal === 'rev') {
      var r = M.rev, ult = r.hist && r.hist.length ? r.hist[r.hist.length - 1] : null, t, p, txt, btn = '';
      if (M.emitida && ult) { t = 'Revisão ' + r.rotulo + ' emitida'; p = 'Esta é a nova referência. Copie o texto abaixo para enviar à produção.'; txt = ult.texto; }
      else if (r.n === null) { t = 'Emitir R00'; p = 'Registra as peças e medidas atuais como a primeira revisão. Dali em diante, tudo o que mudar aparece como alteração.'; txt = 'Peças e medidas que serão registradas na R00: ' + M.pecas.length + ' peça(s).'; btn = 'Emitir R00'; }
      else { t = 'Alterações desde a ' + r.rotulo; p = r.pendentes ? 'Copie para enviar à produção. Ao emitir a ' + r.proxima + ', estas alterações viram a nova referência.' : 'Nenhuma alteração pendente.'; txt = r.texto || ''; btn = 'Emitir ' + r.proxima; }
      var hist = (r.hist || []).slice().reverse().map(function (h) {
        return '<details style="margin:4px 0"><summary class="hint">R' + pad2(h.n) + ' · ' + esc(h.em) + ' · ' + h.alteracoes + ' alteração(ões)</summary><pre class="prompt" style="margin-top:6px">' + esc(h.texto) + '</pre></details>';
      }).join('');
      return '<div class="modal-back" data-x="mp-fechar"><div class="modal" role="dialog" aria-label="' + esc(t) + '"><div class="modal-h"><b>' + esc(t) + '</b><button class="ib sm" data-x="mp-fechar" aria-label="Fechar">' + I('x') + '</button></div>' +
        '<textarea class="inp area" id="mpRevTxt" readonly spellcheck="false" rows="10">' + esc(txt) + '</textarea>' +
        (hist ? '<div style="margin-top:10px"><div class="leg" style="margin-bottom:4px">Revisões anteriores</div>' + hist + '</div>' : '') +
        '<div class="modal-f"><button class="btn sm" data-x="mp-copiar">Copiar texto</button><span style="flex:1"></span><button class="btn" data-x="mp-fechar">Fechar</button>' + (btn ? '<button class="btn pri" data-x="mp-emitir">' + esc(btn) + '</button>' : '') + '</div></div></div>';
    }
    return '';
  };

  /* ======================================================================
     SINCRONIA COM A TELA
     ====================================================================== */
  var garantindo = false;
  X.after = function () {
    var a = E.curAmb();
    var querMapa = (S.view === 'amb' && S.tab === 'artes' && !!a) || (S.view === 'proj' && S.ptab === 'mapa');
    if (querMapa !== M.ligado) {
      M.ligado = querMapa;
      su('mapa_ativo', querMapa ? '1' : '0');
      if (querMapa) su('mapa_estado', JSON.stringify({ atualizar: true }));
    }
    // ambiente do kit sem par no Mapa: cria (uma vez) e redesenha
    if (S.view === 'amb' && S.tab === 'artes' && a && M.carregado && !mapaAmbDe(a) && !garantindo) {
      garantindo = true; garantirAmb(a); garantindo = false; E.renderAll(); return;
    }
    if (S.view === 'amb' && S.tab === 'artes' && a && M.carregado) { var x = mapaAmbDe(a); if (x && M.ativo !== x.id) { M.ativo = x.id; mpSalvar(); } }
    if (S.view === 'amb' && S.tab === 'render' && a && cenasRender(a).some(function (c) { return !S.rd.prompts[c.nome]; })) X.build();
  };

  X.init = function () {
    su('get_settings');
    su('mapa_estado', JSON.stringify({}));
  };

  /* ======================================================================
     CLIQUES E CAMPOS (delegados)
     ====================================================================== */
  var AC = {
    'pre-ia': function (t) { S.ia = t.getAttribute('data-v') === '1'; X.salvar(); E.renderAll(); },
    'pre-fundo': function (t) { S.fundo = t.getAttribute('data-v'); X.salvar(); E.renderAll(); },
    'rd-tipo': function (t) { S.rd.tipo = t.getAttribute('data-v'); X.salvar(); S.rd.prompts = {}; E.renderAll(); X.build(); },
    'rd-luz': function (t) { S.rd.luz = t.getAttribute('data-v'); X.salvar(); S.rd.prompts = {}; E.renderAll(); X.build(); },
    'rd-pub': function (t) { S.rd.pub = t.getAttribute('data-v') === '1'; X.salvar(); S.rd.prompts = {}; E.renderAll(); X.build(); },
    'rd-incluir': function (t) { var a = E.curAmb(); if (!a) return; var o = extrasLer(), k = extrasChave(a); o[k] = o[k] || []; var id = t.getAttribute('data-sid'); if (o[k].indexOf(id) < 0) o[k].push(id); extrasGravar(o); E.renderAll(); X.build(); },
    'rd-tirar': function (t) { var a = E.curAmb(); if (!a) return; var o = extrasLer(), k = extrasChave(a), id = t.getAttribute('data-sid'); o[k] = (o[k] || []).filter(function (x) { return x !== id; }); extrasGravar(o); E.renderAll(); },
    'rd-copy': function (t) { var n = t.getAttribute('data-nome'), p = S.rd.prompts[n]; if (p) copiar(p, 'Prompt "' + n + '" copiado'); },
    'rd-copyall': function () {
      var a = E.curAmb(); if (!a) return;
      var txt = cenasRender(a).filter(function (c) { return S.rd.prompts[c.nome]; }).map(function (c) { return c.nome + '\n' + S.rd.prompts[c.nome]; }).join('\n\n');
      if (txt) copiar(txt, 'Prompts do conjunto copiados'); else E.toast('Ainda não há prompt');
    },
    'rd-txt': function () {
      var a = E.curAmb(); if (!a) return;
      var l = cenasRender(a).filter(function (c) { return S.rd.prompts[c.nome]; }).map(function (c) { return { scene: c.nome, prompt: S.rd.prompts[c.nome] }; });
      if (!l.length) { E.toast('Não há prompt para salvar'); return; }
      su('export_prompts_txt', JSON.stringify({ prompts: l, name: 'prompts_' + a.nome }));
    },
    'rd-add': function (t) { var sid = t.getAttribute('data-sid'), s = garanteStore(sid); s.push({ de: '', para: '' }); E.renderAll(); var i = $('[data-fid="de_' + sid + '_' + (s.length - 1) + '"]'); if (i) i.focus(); },
    'rd-del': function (t) { var sid = t.getAttribute('data-sid'); garanteStore(sid).splice(parseInt(t.getAttribute('data-i'), 10), 1); salvarSubs(sid); E.renderAll(); },
    'lg-keytoggle': function () { S.lg.keyOpen = !S.lg.keyOpen; E.renderAll(); },
    'lg-keyvis': function () { S.lg.keyShow = !S.lg.keyShow; E.renderAll(); },
    'lg-getkey': function () { su('open_url', 'https://www.remove.bg/api'); },
    'lg-choose': function () { su('choose_logo_file', ''); },
    'lg-eye': function () { S.lg.eye = true; lgMsg('', 'Conta-gotas ativo: clique em qualquer lugar da tela (dentro ou fora do SketchUp). Esc cancela.'); E.renderAll(); su('pick_color', ''); },
    'lg-tint': function () {
      var L = S.lg, fonte = L.base || L.file;
      if (!validHex(L.hex)) { lgMsg('err', 'Cor inválida. Use #RRGGBB.'); E.renderAll(); return; }
      if (!fonte) { lgMsg('err', 'Selecione uma imagem primeiro.'); E.renderAll(); return; }
      lgMsg('', 'Aplicando cor…'); E.renderAll();
      su('tint_logo', JSON.stringify({ path: fonte, hex: L.hex, name: L.name }));
    },
    'lg-rembg': function () {
      var L = S.lg;
      if (!tira(L.key)) { lgMsg('err', 'Informe a API key do remove.bg.'); L.keyOpen = true; E.renderAll(); return; }
      if (!L.file) { lgMsg('err', 'Selecione uma imagem.'); E.renderAll(); return; }
      L.busy = true; lgMsg('', 'Processando — aguarde…'); E.renderAll();
      su('remove_bg', JSON.stringify({ path: L.file, apikey: tira(L.key), name: L.name }));
    },
    'lg-save': function () {
      var L = S.lg, img = L.result || L.file;
      if (!img) { lgMsg('err', 'Selecione ou processe uma imagem primeiro.'); E.renderAll(); return; }
      lgMsg('', 'Escolha a pasta e o nome do arquivo…'); E.renderAll();
      su('save_logo_png', JSON.stringify({ path: img, name: L.name || 'logo' }));
    },
    'mp-chip': function (t) { M.cap.nome = t.getAttribute('data-n'); var i = $('[data-xi="mp-nome"]'); if (i) { i.value = M.cap.nome; i.focus(); } },
    'mp-editnomes': function () { M.modal = 'nomes'; E.renderAll(); var t = $('#mpNomesTxt'); if (t) t.focus(); },
    'mp-addnome': function () {
      var n = limparNomes(M.cap.nome)[0];
      if (!n) { E.toast('Digite um nome no campo para salvá-lo'); return; }
      if (M.vocab.some(function (z) { return z.toLowerCase() === n.toLowerCase(); })) { E.toast('«' + n + '» já está nos nomes rápidos'); return; }
      M.vocab = [n].concat(M.vocab); X.salvar(); var b = $('#mpCapBox'); if (b) b.innerHTML = capHtml(); E.toast('«' + n + '» salvo nos nomes rápidos');
    },
    'mp-nomespadrao': function () { var t = $('#mpNomesTxt'); if (t) t.value = VOCAB_PADRAO.join('\n'); },
    'mp-nomessalvar': function () { var t = $('#mpNomesTxt'); var l = limparNomes(t ? t.value : ''); M.vocab = l.length ? l : VOCAB_PADRAO.slice(); X.salvar(); M.modal = null; E.renderAll(); E.toast('Nomes rápidos salvos'); },
    'mp-fechar': function (t, e) { if (e.target !== t && t.classList.contains('modal-back')) return; M.modal = null; M.emitida = false; E.renderAll(); },
    'mp-rev': function () { M.modal = 'rev'; M.emitida = false; E.renderAll(); },
    'mp-copiar': function () { var t = $('#mpRevTxt'); if (t) { t.select(); try { document.execCommand('copy'); E.toast('Texto da revisão copiado'); } catch (e) {} } },
    'mp-emitir': function () { mpFlush(); M.modal = null; ui('Emitindo a revisão', 'info'); E.renderAll(); su('mapa_emitir'); },
    'mp-qm': function () { M.cap.qtd = Math.max(1, (parseInt(M.cap.qtd, 10) || 1) - 1); var i = $('[data-xi="mp-qtd"]'); if (i) i.value = M.cap.qtd; },
    'mp-qp': function () { M.cap.qtd = (parseInt(M.cap.qtd, 10) || 0) + 1; var i = $('[data-xi="mp-qtd"]'); if (i) i.value = M.cap.qtd; },
    'mp-fv': function (t) { M.cap.fv = !M.cap.fv; t.classList.toggle('on', M.cap.fv); },
    'mp-add': function () {
      var sl = M.sel, a = E.curAmb(), x = mapaAmbDe(a), c = M.cap;
      if (!sl || !sl.pecas || !sl.pecas.length || !x) return;
      mpFlush();
      var nome = tira(c.nome); lembrarNome(nome);
      su('mapa_add', JSON.stringify({ amb: x.id, nome: nome, qtd: Math.max(1, parseInt(c.qtd, 10) || 1), fv: !!c.fv, obs: tira(c.obs), junto: !!(c.junto || c.sec), sec: !!c.sec }));
      var tinhaJunto = c.junto;
      M.cap = { nome: '', qtd: 1, fv: false, obs: '', junto: false, sec: false };
      if (tinhaJunto || c.sec) su('mapa_junto', '0');       // não fica ligado sem querer
      var b = $('#mpCapBox'); if (b) b.innerHTML = capHtml();
    },
    'mp-del': function (t) {
      var id = t.getAttribute('data-pid'), p = peca(id); if (!p) return;
      M.pecas = M.pecas.filter(function (z) { return z.id !== id; });
      removidos.push(id); mpSalvarAgora(); M.undo = { id: id, nome: p.nome }; ui('Peça «' + p.nome + '» removida', 'info'); E.renderAll();
    },
    'mp-undo': function () { if (!M.undo) return; var id = M.undo.id; M.undo = null; su('mapa_restaurar', JSON.stringify({ id: id })); },
    'mp-pqm': function (t) { var p = peca(t.getAttribute('data-pid')); if (!p) return; p.qtd = Math.max(1, p.qtd - 1); mpSalvar(); E.renderAll(); },
    'mp-pqp': function (t) { var p = peca(t.getAttribute('data-pid')); if (!p) return; p.qtd = p.qtd + 1; mpSalvar(); E.renderAll(); },
    'mp-pfv': function (t) { var p = peca(t.getAttribute('data-pid')); if (!p) return; p.fv = !p.fv; mpSalvar(); E.renderAll(); },
    'mp-trocar': function (t) { mpFlush(); ui('Trocando a origem da peça', 'info'); su('mapa_trocar', JSON.stringify({ id: t.getAttribute('data-pid'), junto: !!M.cap.junto })); },
    'mp-atualizar': function () { mpFlush(); ui('Lendo o modelo…', 'info'); su('mapa_atualizar'); },
    'mp-gerar-um': function () { var x = mapaAmbDe(E.curAmb()); gerar(x ? [x.id] : [], false); },
    'mp-gerar-todos': function () { gerar(M.amb.filter(function (z) { return pecasDe(z.id).length; }).map(function (z) { return z.id; }), false); },
    'mp-pdf': function () { gerar(M.amb.filter(function (z) { return pecasDe(z.id).length; }).map(function (z) { return z.id; }), true); },
    'mp-cancelar': function () { su('mapa_cancelar'); }
  };

  document.addEventListener('click', function (e) {
    var t = e.target.closest ? e.target.closest('[data-x]') : null;
    if (!t) return;
    var fn = AC[t.getAttribute('data-x')];
    if (!fn) return;
    e.preventDefault();
    fn(t, e);
  });

  document.addEventListener('input', function (e) {
    var t = e.target, f = t.getAttribute && t.getAttribute('data-xi'); if (!f) return;
    var pid = t.getAttribute('data-pid'), p;
    if (f === 'rd-crit') { S.rd.crit = t.value; S.rd.prompts = {}; clearTimeout(critT); critT = setTimeout(function () { X.salvar(); X.build(); }, 450); }
    else if (f === 'rd-de' || f === 'rd-para') {
      var sid = t.getAttribute('data-sid'), s = garanteStore(sid), i = parseInt(t.getAttribute('data-i'), 10);
      if (!s[i]) s[i] = { de: '', para: '' };
      s[i][f === 'rd-de' ? 'de' : 'para'] = t.value; salvarSubs(sid);
    }
    else if (f === 'lg-key') { S.lg.key = t.value; var b = $('#apiBadge'); if (b) { b.className = 'chip ' + (tira(t.value) ? 'ok' : 'warn') + ' nrm'; b.textContent = tira(t.value) ? '✓ Conectada' : 'Sem chave'; } su('save_api_key', t.value); }
    else if (f === 'lg-hex') { S.lg.hex = t.value; }
    else if (f === 'pre-pct') { S.cortePct = parseFloat(t.value) || 0; X.salvar(); }
    else if (f === 'mp-nome') M.cap.nome = t.value;
    else if (f === 'mp-obs') M.cap.obs = t.value;
    else if (f === 'mp-qtd') M.cap.qtd = Math.max(1, parseInt(t.value, 10) || 1);
    else if ((p = pid && peca(pid))) {
      if (f === 'mp-pnome') p.nome = t.value;
      else if (f === 'mp-pobs') p.obs = t.value;
      else if (f === 'mp-pqtd') p.qtd = Math.max(1, parseInt(t.value, 10) || 1);
      mpSalvar();
    }
  });
  var critT = null;

  document.addEventListener('change', function (e) {
    var t = e.target, f = (t.getAttribute && t.getAttribute('data-xi')) || t.id;
    if (!f) return;
    if (f === 'preCorte') { S.corte = t.checked; X.salvar(); E.renderAll(); }
    else if (f === 'preCotas') { S.cotas = t.checked; X.salvar(); }
    else if (f === 'preNiveis') { S.niveis = t.checked; X.salvar(); }
    else if (f === 'preCotasP') { S.cotasP = t.checked; X.salvar(); }
    else if (f === 'pre-larg') { S.larg = parseInt(t.value, 10) || 3840; X.salvar(); }
    else if (f === 'pre-linhas') { S.linhas = t.value; X.salvar(); }
    else if (f === 'lg-color') { S.lg.hex = t.value.toUpperCase(); var h = $('[data-xi="lg-hex"]'); if (h) h.value = S.lg.hex; }
    else if (f === 'lg-hex') { if (validHex(t.value)) { S.lg.hex = t.value.toUpperCase(); E.renderAll(); } }
    else if (f === 'mpCenas') M.cenas = t.checked;
    else if (f === 'mpDest') M.destaque = t.checked;
    else if (f === 'mpEtiq') M.etiquetas = t.checked;
    else if (f === 'mp-junto') { M.cap.junto = t.checked; if (!t.checked) { M.cap.sec = false; var s2 = $('[data-xi="mp-sec"]'); if (s2) s2.checked = false; } su('mapa_junto', t.checked ? '1' : '0'); }
    else if (f === 'mp-sec') {
      M.cap.sec = t.checked;
      if (t.checked && !M.cap.junto) { M.cap.junto = true; var j = $('[data-xi="mp-junto"]'); if (j) j.checked = true; su('mapa_junto', '1'); }
    }
    else if (f === 'mp-pamb') {
      var p = peca(t.getAttribute('data-pid')); if (!p) return;
      p.amb = t.value; mpSalvarAgora(); E.renderAll();
      var z = M.amb.filter(function (y) { return y.id === p.amb; })[0]; E.toast('Movida para «' + (z ? z.nome : '') + '»');
    }
  });

  // Teclas: Enter adiciona a peça, a partir dos campos de captura.
  document.addEventListener('keydown', function (e) {
    var t = e.target, f = t.getAttribute && t.getAttribute('data-xi');
    if (e.key === 'Enter' && (f === 'mp-nome' || f === 'mp-obs')) { e.preventDefault(); AC['mp-add'](); }
  });

  // O que o ui2.js não conhece: arquivos e chaves que chegam depois de começar.
  E.renderAll();
  X.init();
})();
