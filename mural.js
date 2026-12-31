// ============================================================
// MURAL DOS GESTORES
// Carregado depois do script principal do index.html — usa os globais de lá
// (r$, authFetch, SUPA_URL, session, profile, toast, escHtml, initials).
//
// Os marcos da "Minha história" (trajetoria_marcos com compartilhado = true)
// aparecem aqui pra todos os gestores, do mais novo pro mais antigo.
// Gestor: curte e comenta. RH/admin: só vê e modera (apaga comentário,
// tira post do mural). O banco é que garante isso (mural_schema.sql).
// ============================================================

const MURAL_PAGINA = 20;
let muralPosts = [];          // posts carregados, mais novo primeiro
let muralCarregado = false;   // já buscou a primeira página?
let muralFim = false;         // não tem mais post pra trás
let muralOk = true;           // false se o mural_schema.sql ainda não foi rodado
let muralBuscando = false;
const muralComents = {};      // marco_id -> lista de comentários (quando aberto)

function muralSouGestor() { return !!(profile && profile.role === 'gestor'); }
function muralChaveVisto() { return 'mural_visto_' + (session && session.user ? session.user.id : ''); }

// Só aceita link https (as fotos vêm do Storage); o resto vira vazio.
function muralUrl(u) { return typeof u === 'string' && /^https:\/\//i.test(u) ? escHtml(u) : ''; }

async function muralRpc(fn, args) {
  const r = await authFetch(`${SUPA_URL}/rpc/${fn}`, { method: 'POST', body: JSON.stringify(args || {}) });
  if (!r.ok) { const e = new Error(await r.text()); e.status = r.status; throw e; }
  return r.json();
}

async function muralBuscar(antes) {
  const lote = await muralRpc('mural_feed', { p_limite: MURAL_PAGINA, p_antes: antes || null });
  if (lote.length < MURAL_PAGINA) muralFim = true;
  return lote;
}

// Chamado no login: busca a primeira página e acende o selo de novidades.
async function muralIniciar() {
  if (!profile || profile.role === 'participante') return;
  try {
    muralPosts = await muralBuscar(null);
    muralCarregado = true; muralOk = true;
  } catch (e) {
    muralOk = false;
    console.warn('Mural: rode o mural_schema.sql no Supabase.', e.message);
    return;
  }
  muralAtualizarSelo();
  if (r$('page-mural') && r$('page-mural').classList.contains('active')) muralRender();
}

function muralAtualizarSelo() {
  const nav = r$('navItemMural'); if (!nav) return;
  let visto = localStorage.getItem(muralChaveVisto());
  if (!visto) {
    // Primeira vez neste navegador: conta o que entrou nos últimos 7 dias.
    visto = new Date(Date.now() - 7 * 864e5).toISOString();
  }
  const novos = muralPosts.filter(p => !p.meu && p.created_at > visto).length;
  let b = nav.querySelector('.nav-badge');
  if (novos) {
    if (!b) { b = document.createElement('span'); b.className = 'nav-badge'; nav.appendChild(b); }
    b.textContent = novos > 9 ? '9+' : novos;
    b.title = `${novos} post(s) novo(s) no mural`;
  } else if (b) b.remove();
}

function muralMarcarVisto() {
  const maisNovo = muralPosts.length ? muralPosts[0].created_at : null;
  const agora = new Date().toISOString();
  localStorage.setItem(muralChaveVisto(), maisNovo && maisNovo > agora ? maisNovo : agora);
  muralAtualizarSelo();
}

// Ao abrir a aba
async function muralAbrir() {
  const el = r$('muralLista'); if (!el) return;
  if (!muralCarregado) {
    el.innerHTML = '<div class="loading">Carregando...</div>';
    await muralIniciar();
  } else {
    // recarrega a primeira página pra pegar posts, curtidas e comentários novos
    try { muralFim = false; muralPosts = await muralBuscar(null); } catch (e) { /* mostra o que já tinha */ }
  }
  muralRender();
  muralMarcarVisto();
}

// Depois que o gestor salva/edita/exclui um marco, o mural recarrega na próxima abertura.
function muralInvalidar() { muralCarregado = false; }

function muralQuando(iso) {
  const d = new Date(iso), seg = (Date.now() - d) / 1000;
  if (seg < 60) return 'agora';
  if (seg < 3600) return `há ${Math.floor(seg / 60)} min`;
  if (seg < 86400) return `há ${Math.floor(seg / 3600)} h`;
  const dias = Math.floor(seg / 86400);
  if (dias < 7) return dias === 1 ? 'ontem' : `há ${dias} dias`;
  return d.toLocaleDateString('pt-BR', { day: 'numeric', month: 'short', year: d.getFullYear() === new Date().getFullYear() ? undefined : 'numeric' }).replace('.', '');
}

function muralAvatar(nome, foto, cls) {
  const u = muralUrl(foto);
  return `<div class="avatar ${cls || ''}">${u ? `<img src="${u}" loading="lazy" decoding="async" alt="">` : escHtml(initials(nome || '?'))}</div>`;
}

function muralRender() {
  const el = r$('muralLista'); if (!el) return;
  const intro = r$('muralIntro');
  if (intro) intro.innerHTML = muralSouGestor()
    ? 'Os marcos que os gestores adicionam na <b>Minha história</b> aparecem aqui. Curta, comente e celebre as conquistas dos colegas. 🎉'
    : 'Você está vendo o mural como RH: só gestores curtem e comentam. Você pode apagar comentários e tirar um post do mural.';
  if (!muralOk) {
    el.innerHTML = '<div class="empty"><i class="ti ti-database-off" style="font-size:28px;display:block;margin-bottom:8px"></i>O mural ainda não foi ativado no banco (falta rodar o mural_schema.sql no Supabase).</div>';
    return;
  }
  if (!muralPosts.length) {
    el.innerHTML = `<div class="empty"><i class="ti ti-photo-heart" style="font-size:28px;display:block;margin-bottom:8px"></i>Nenhum post no mural ainda.${muralSouGestor() ? '<br>Adicione um marco em <b>Meu perfil → Minha história</b> e ele aparece aqui.' : ''}</div>`;
    return;
  }
  el.innerHTML = muralPosts.map(muralPostHtml).join('')
    + (muralFim ? '' : `<div style="text-align:center"><button class="btn" id="muralMaisBtn" onclick="muralCarregarMais()"><i class="ti ti-chevron-down"></i> Ver posts mais antigos</button></div>`);
  Object.keys(muralComents).forEach(id => { if (r$('mc-' + id)) muralPintarComentarios(id); });
}

function muralFotosHtml(p) {
  const fotos = (p.fotos || []).map(muralUrl).filter(Boolean);
  if (!fotos.length) return '';
  const mostra = fotos.slice(0, 4), resto = fotos.length - mostra.length;
  return `<div class="mural-fotos n${mostra.length}">${mostra.map((u, i) => `
    <button class="mural-foto" onclick="window.open('${u}','_blank')" title="Abrir foto">
      <img src="${u}" loading="lazy" decoding="async" alt="">
      ${i === mostra.length - 1 && resto > 0 ? `<span class="mais">+${resto}</span>` : ''}
    </button>`).join('')}</div>`;
}

function muralPostHtml(p) {
  const d = p.data ? new Date(p.data + 'T00:00') : null;
  const gestor = muralSouGestor();
  const resumo = [
    p.curtidas ? `<span><i class="ti ti-heart-filled"></i> ${p.curtidas}</span>` : '',
    p.comentarios ? `<button class="mural-link" onclick="muralToggleComentarios('${p.id}')">${p.comentarios} comentário${p.comentarios !== 1 ? 's' : ''}</button>` : ''
  ].filter(Boolean).join('');
  return `
  <article class="card mural-post" id="mp-${p.id}">
    <header class="mural-head">
      ${muralAvatar(p.autor, p.autor_foto)}
      <div class="mural-quem">
        <b>${escHtml(p.autor)}</b>${p.meu ? ' <span class="mural-tag">você</span>' : ''}
        <span>${muralQuando(p.created_at)}${d ? ' · marco de ' + d.toLocaleDateString('pt-BR', { day: 'numeric', month: 'long', year: 'numeric' }) : ''}</span>
      </div>
      ${!gestor ? `<button class="btn mural-ocultar" onclick="muralOcultar('${p.id}')" title="Tirar este post do mural (continua na trajetória do gestor)"><i class="ti ti-eye-off"></i> Tirar do mural</button>` : ''}
    </header>
    <div class="mural-titulo">${escHtml(p.titulo || 'Marco')}</div>
    ${p.descricao ? `<div class="mural-desc">${escHtml(p.descricao)}</div>` : ''}
    ${muralFotosHtml(p)}
    ${resumo ? `<div class="mural-resumo">${resumo}</div>` : ''}
    ${gestor ? `
    <footer class="mural-acoes">
      <button class="mural-acao${p.curti ? ' on' : ''}" onclick="muralCurtir('${p.id}', this)"><i class="ti ${p.curti ? 'ti-heart-filled' : 'ti-heart'}"></i> Gostei</button>
      <button class="mural-acao" onclick="muralToggleComentarios('${p.id}', true)"><i class="ti ti-message-circle"></i> Comentar</button>
    </footer>` : ''}
    <div class="mural-coments" id="mc-${p.id}" style="display:none"></div>
  </article>`;
}

async function muralCarregarMais() {
  if (muralBuscando || muralFim || !muralPosts.length) return;
  muralBuscando = true;
  const btn = r$('muralMaisBtn'); if (btn) btn.disabled = true;
  try {
    const lote = await muralBuscar(muralPosts[muralPosts.length - 1].created_at);
    muralPosts = muralPosts.concat(lote);
    muralRender();
  } catch (e) { toast('Não consegui carregar: ' + e.message, true); if (btn) btn.disabled = false; }
  muralBuscando = false;
}

function muralRepintarPost(id) {
  const p = muralPosts.find(x => x.id === id), el = r$('mp-' + id);
  if (!p || !el) return;
  const aberto = el.querySelector('.mural-coments').style.display !== 'none';
  el.outerHTML = muralPostHtml(p);
  if (aberto) { r$('mc-' + id).style.display = ''; muralPintarComentarios(id); }
}

// ---------- Gostei ----------
async function muralCurtir(id, btn) {
  const p = muralPosts.find(x => x.id === id); if (!p || !muralSouGestor()) return;
  if (btn) btn.disabled = true;
  const curtir = !p.curti;
  try {
    const r = curtir
      ? await authFetch(`${SUPA_URL}/mural_curtidas`, { method: 'POST', body: JSON.stringify({ marco_id: id, pessoa_id: profile.pessoa_id }) })
      : await authFetch(`${SUPA_URL}/mural_curtidas?marco_id=eq.${id}&pessoa_id=eq.${profile.pessoa_id}`, { method: 'DELETE' });
    // 409 = já tinha curtido (outra aba aberta): trata como curtido.
    if (!r.ok && !(curtir && r.status === 409)) throw new Error(await r.text());
    p.curti = curtir;
    p.curtidas = Math.max(0, (p.curtidas || 0) + (curtir ? 1 : -1));
    muralRepintarPost(id);
  } catch (e) {
    toast('Não consegui registrar: ' + e.message, true);
    if (btn) btn.disabled = false;
  }
}

// ---------- Comentários ----------
async function muralToggleComentarios(id, focar) {
  const box = r$('mc-' + id); if (!box) return;
  const abrir = box.style.display === 'none';
  if (!abrir && !focar) { box.style.display = 'none'; delete muralComents[id]; return; }
  box.style.display = '';
  if (abrir) {
    box.innerHTML = '<div class="mural-coment-vazio">Carregando...</div>';
    try { muralComents[id] = await muralRpc('mural_comentarios_de', { p_marco: id }); }
    catch (e) { box.innerHTML = `<div class="mural-coment-vazio">Não consegui carregar os comentários.</div>`; return; }
    muralPintarComentarios(id);
  }
  if (focar) { const inp = r$('mci-' + id); if (inp) inp.focus(); }
}

function muralPintarComentarios(id) {
  const box = r$('mc-' + id), lista = muralComents[id]; if (!box || !lista) return;
  const rascunho = r$('mci-' + id) ? r$('mci-' + id).value : '';
  box.innerHTML = `
    ${lista.length ? lista.map(c => `
      <div class="mural-coment">
        ${muralAvatar(c.autor, c.autor_foto, 'pq')}
        <div class="mural-coment-corpo">
          <div class="mural-coment-bolha"><b>${escHtml(c.autor)}</b><span>${escHtml(c.texto)}</span></div>
          <div class="mural-coment-meta">${muralQuando(c.created_at)}${c.pode_apagar ? ` · <button class="mural-link" onclick="muralApagarComentario('${id}','${c.id}')">apagar</button>` : ''}</div>
        </div>
      </div>`).join('') : (muralSouGestor() ? '' : '<div class="mural-coment-vazio">Sem comentários.</div>')}
    ${muralSouGestor() ? `
      <div class="mural-coment-novo">
        ${muralAvatar(profile.gestor_nome, profile.foto_url, 'pq')}
        <textarea id="mci-${id}" rows="1" maxlength="500" placeholder="Escreva um comentário..."
          oninput="this.style.height='auto';this.style.height=this.scrollHeight+'px'"
          onkeydown="if(event.key==='Enter'&&!event.shiftKey){event.preventDefault();muralComentar('${id}')}"></textarea>
        <button class="btn btn-primary" id="mcb-${id}" onclick="muralComentar('${id}')" title="Enviar"><i class="ti ti-send"></i></button>
      </div>` : ''}`;
  if (rascunho && r$('mci-' + id)) r$('mci-' + id).value = rascunho;
}

async function muralComentar(id) {
  const inp = r$('mci-' + id), btn = r$('mcb-' + id);
  const texto = (inp && inp.value || '').trim();
  if (!texto) return;
  if (texto.length > 500) { toast('Comentário muito longo (máximo 500 caracteres).', true); return; }
  btn.disabled = true; inp.disabled = true;
  try {
    const r = await authFetch(`${SUPA_URL}/mural_comentarios`, { method: 'POST', body: JSON.stringify({ marco_id: id, pessoa_id: profile.pessoa_id, texto }) });
    if (!r.ok) throw new Error(await r.text());
    inp.value = '';
    muralComents[id] = await muralRpc('mural_comentarios_de', { p_marco: id });
    const p = muralPosts.find(x => x.id === id);
    if (p) { p.comentarios = muralComents[id].length; muralRepintarPost(id); }
    const novo = r$('mci-' + id); if (novo) novo.focus();
  } catch (e) {
    toast('Não consegui comentar: ' + e.message, true);
    btn.disabled = false; inp.disabled = false;
  }
}

async function muralApagarComentario(marcoId, comentId) {
  if (!confirm('Apagar este comentário?')) return;
  try {
    const r = await authFetch(`${SUPA_URL}/mural_comentarios?id=eq.${comentId}`, { method: 'DELETE' });
    if (!r.ok) throw new Error(await r.text());
    const rows = await r.json().catch(() => []);
    if (Array.isArray(rows) && !rows.length) throw new Error('sem permissão pra apagar este comentário');
    muralComents[marcoId] = (muralComents[marcoId] || []).filter(c => c.id !== comentId);
    const p = muralPosts.find(x => x.id === marcoId);
    if (p) { p.comentarios = muralComents[marcoId].length; muralRepintarPost(marcoId); }
    toast('Comentário apagado.');
  } catch (e) { toast('Não consegui apagar: ' + e.message, true); }
}

// ---------- Moderação (RH) ----------
async function muralOcultar(id) {
  if (muralSouGestor()) return;
  if (!confirm('Tirar este post do mural? Ele continua na "Minha história" do gestor, só deixa de aparecer pros outros.')) return;
  try {
    const r = await authFetch(`${SUPA_URL}/trajetoria_marcos?id=eq.${id}`, { method: 'PATCH', body: JSON.stringify({ compartilhado: false }) });
    if (!r.ok) throw new Error(await r.text());
    muralPosts = muralPosts.filter(p => p.id !== id);
    delete muralComents[id];
    muralRender();
    toast('Post retirado do mural.');
  } catch (e) { toast('Não consegui: ' + e.message, true); }
}
