/* Case Link front end: original five tabs plus multimodal Evidence and AI Investigator.
   No build step and no external JS libraries. */
(function () {
  'use strict';

  const $ = (sel, root) => (root || document).querySelector(sel);
  const $$ = (sel, root) => Array.from((root || document).querySelectorAll(sel));

  const TABS = [
    { id: 'overview', label: 'Overview', icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="3" width="7" height="7"/><rect x="14" y="3" width="7" height="7"/><rect x="3" y="14" width="7" height="7"/><rect x="14" y="14" width="7" height="7"/></svg>' },
    { id: 'networks', label: 'Networks', icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="12" cy="5" r="2.3"/><circle cx="5" cy="18" r="2.3"/><circle cx="19" cy="18" r="2.3"/><path d="M12 7.3 6 15.7M12 7.3l6 8.4M7.3 18h9.4"/></svg>' },
    { id: 'case', label: 'Case file', icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M9 12h6M9 16h6"/></svg>' },
    { id: 'leads', label: 'Leads', icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M9 15l6-6M8 7l-2 2a3.5 3.5 0 0 0 5 5l1-1M16 17l2-2a3.5 3.5 0 0 0-5-5l-1 1" stroke-dasharray="3 2"/></svg>' },
    { id: 'custody', label: 'Custody', icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M12 3 4.5 6v6c0 4.2 3.2 7.5 7.5 9 4.3-1.5 7.5-4.8 7.5-9V6z"/><path d="m8.7 12 2.2 2.2 4.4-4.6"/></svg>' },
    { id: 'evidence', label: 'Evidence', icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="4" width="18" height="16"/><circle cx="8.5" cy="9.5" r="1.5"/><path d="m3 17 5-5 4 4 3-3 6 6"/></svg>' },
    { id: 'ai', label: 'AI Investigator', icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M12 3v4M12 17v4M3 12h4M17 12h4M5.6 5.6l2.8 2.8M15.6 15.6l2.8 2.8M18.4 5.6l-2.8 2.8M8.4 15.6l-2.8 2.8"/><circle cx="12" cy="12" r="3"/></svg>', ai: true },
  ];
  const TAB_IDS = new Set(TABS.map((t) => t.id));
  const KIND_LABEL = { image: 'Image', audio: 'Audio', video: 'Video', document: 'PDF', text: 'Text' };
  const KIND_ICON = {
    image: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="3" y="4" width="18" height="16"/><circle cx="8.5" cy="9.5" r="1.6"/><path d="m3 17 5-5 4 4 3-3 6 6"/></svg>',
    audio: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M4 10v4m4-8v12m4-15v18m4-12v6m4-9v12"/></svg>',
    video: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="3" y="5" width="13" height="14"/><path d="m16 10 5-3v10l-5-3z"/></svg>',
    document: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M9 12h6M9 16h6"/></svg>',
    text: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M5 6h14M5 10h14M5 14h9M5 18h11"/></svg>',
  };
  const CASE_KIND_LABEL = {
    link_phone: 'Link · phone', link_upi: 'Link · UPI ID', link_account: 'Link · account',
    link_wallet: 'Link · wallet', link_domain: 'Link · website', link_ip: 'Link · IP address',
    money_flow: 'Money flow',
  };

  const state = {
    core: null,
    lab: null,
    tab: 'overview',
    selectedNetworkId: 'NET-A',
    selectedEvidence: null,
    query: '',
    askPending: false,
    busy: false,
    openAccounts: {},
    modalCitation: null,
  };

  function esc(value) {
    return String(value == null ? '' : value)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  }
  function fmtBytes(n) {
    n = Number(n) || 0;
    if (n < 1024) return n + ' B';
    if (n < 1024 * 1024) return (n / 1024).toFixed(n < 10240 ? 1 : 0) + ' KB';
    return (n / 1024 / 1024).toFixed(1) + ' MB';
  }
  function fmtInr(n) {
    const v = Math.abs(Math.round(Number(n) || 0));
    try { return (Number(n) < 0 ? '-Rs ' : 'Rs ') + v.toLocaleString('en-IN'); }
    catch (e) { return 'Rs ' + v; }
  }
  function fmtTime(iso) {
    if (!iso) return '';
    const d = new Date(iso);
    if (isNaN(d.getTime())) return String(iso);
    const p = (x) => String(x).padStart(2, '0');
    return `${p(d.getDate())}-${p(d.getMonth() + 1)} ${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`;
  }
  function shortHash(h, n) {
    h = String(h || ''); n = n || 12;
    return h.length > n ? h.slice(0, n) + '…' : h;
  }
  function pct(score) {
    const v = Number(score) || 0;
    return Math.round(v <= 1 ? v * 100 : v);
  }
  function highlight(text, query) {
    const source = String(text == null ? '' : text);
    const q = (query || '').trim();
    if (!q) return esc(source);
    const re = new RegExp(q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'ig');
    let out = '', last = 0, m;
    while ((m = re.exec(source)) !== null) {
      if (m[0].length === 0) { re.lastIndex++; continue; }
      out += esc(source.slice(last, m.index)) + '<mark>' + esc(m[0]) + '</mark>';
      last = m.index + m[0].length;
    }
    return out + esc(source.slice(last));
  }
  function toast(msg, isErr) {
    const el = $('#toast');
    if (!el) return;
    el.textContent = msg;
    el.className = 'toast show' + (isErr ? ' err' : '');
    clearTimeout(toast._t);
    toast._t = setTimeout(() => el.classList.remove('show'), isErr ? 5600 : 3600);
  }
  function getApprover() {
    const el = $('.approver-input');
    if (el && el.value.trim()) return el.value.trim();
    try { return (window.localStorage.getItem('caseLinkApprover') || '').trim(); } catch (e) { return ''; }
  }
  function storeApprover(value) {
    try { window.localStorage.setItem('caseLinkApprover', value); } catch (e) { /* ignore */ }
    $$('.approver-input').forEach((i) => { if (i.value !== value) i.value = value; });
  }
  function askApprover() {
    let name = getApprover();
    if (!name) {
      toast('Enter the investigator name first. Approvals need a named person.', true);
      const el = $('.approver-input');
      if (el) { el.focus(); el.scrollIntoView({ behavior: 'smooth', block: 'center' }); }
    }
    return name;
  }

  async function api(path, opts) {
    opts = opts || {};
    const init = { method: opts.method || 'GET', headers: { 'Content-Type': 'application/json' } };
    if (opts.body !== undefined) init.body = JSON.stringify(opts.body);
    let res;
    try { res = await fetch(path, init); }
    catch (err) { throw new Error('Cannot reach the Case Link server. Is it still running?'); }
    let data = null;
    try { data = await res.json(); }
    catch (err) { throw new Error('The server sent an unreadable response.'); }
    if (!res.ok) throw new Error((data && data.error) || ('Request failed with status ' + res.status));
    return data;
  }

  function core() { return state.core || {}; }
  function lab() { return state.lab || {}; }
  function cs() { return core().summary || {}; }
  function ls() { return lab().summary || {}; }
  function isLinked() { return core().status === 'linked'; }
  function currentNetworks() { return core().networks || []; }
  function currentEvidence() { return lab().evidence || []; }
  function evidenceById(id) { return currentEvidence().find((e) => e.id === id) || null; }

  function ensureSelections() {
    const evs = currentEvidence();
    if (!state.selectedEvidence || !evs.some((e) => e.id === state.selectedEvidence)) {
      state.selectedEvidence = evs.length ? evs[0].id : null;
    }
    const nets = currentNetworks();
    if (nets.length && !nets.some((n) => n.id === state.selectedNetworkId)) {
      state.selectedNetworkId = nets[0].id;
    }
  }

  // ------------------------------------------------------------ tab + boot
  function tabFromHash() {
    const h = (window.location.hash || '').replace('#', '').toLowerCase();
    if (h === 'ask') return 'ai';
    return TAB_IDS.has(h) ? h : 'overview';
  }
  function activateTab(tabId, scroll) {
    if (!TAB_IDS.has(tabId)) tabId = 'overview';
    state.tab = tabId;
    try { window.history.replaceState(null, '', '#' + tabId); } catch (e) { /* ignore */ }
    renderAll(false);
    if (scroll !== false) window.scrollTo(0, 0);
  }
  function renderAll(preserveScroll) {
    if (preserveScroll === undefined) preserveScroll = true;
    if (!state.core || !state.lab) return;
    const y = window.scrollY;
    renderTop();
    renderTabbar();
    renderPage();
    renderModal();
    if (preserveScroll) window.scrollTo(0, y);
  }
  async function loadAll() {
    try {
      const [c, l] = await Promise.all([api('/api/state'), api('/api/multimodal/state')]);
      state.core = c;
      state.lab = l;
      ensureSelections();
      renderAll(false);
    } catch (err) {
      toast(err.message, true);
      const page = $('#page');
      if (page) page.innerHTML = `<section class="panel"><div class="empty"><div class="empty-title">Cannot load Case Link</div><p>${esc(err.message)}</p><button class="btn solid small" type="button" onclick="location.reload()">TRY AGAIN</button></div></section>`;
    }
  }

  // ---------------------------------------------------------------- header
  function renderTop() {
    const ai = lab().ai || {};
    const pill = $('#aiPill');
    if (pill) {
      pill.textContent = ai.enabled ? ('AI LIVE · ' + String(ai.provider || 'AI').toUpperCase()) : 'AI OFF · RULES';
      pill.className = 'pill ' + (ai.enabled ? 'solid' : 'outline');
      pill.title = ai.enabled ? ('Model: ' + (ai.model || '')) : (ai.reason || 'Offline rules are active.');
    }
    const back = $('#backendPill');
    if (back) back.title = 'Local server: Case Link rules, case files, custody and media analysis are served from this machine.';
  }
  function renderTabbar() {
    const nav = $('#tabbar');
    if (!nav) return;
    const badges = {
      leads: isLinked() ? (cs().leads || 0) : 0,
      evidence: ls().evidence || 0,
    };
    nav.innerHTML = TABS.map((t) => {
      const active = state.tab === t.id ? ' active' : '';
      const ai = t.ai ? ' ai-tab' : '';
      const b = badges[t.id];
      return `<button class="tab-btn${active}${ai}" type="button" data-act="tab" data-tab="${t.id}">${t.icon}<span>${esc(t.label)}</span>${b ? `<span class="badge">${esc(b)}</span>` : ''}</button>`;
    }).join('');
  }
  function renderPage() {
    const page = $('#page');
    if (!page) return;
    switch (state.tab) {
      case 'networks': page.innerHTML = renderNetworks(); break;
      case 'case': page.innerHTML = renderCase(); break;
      case 'leads': page.innerHTML = renderLeads(); break;
      case 'custody': page.innerHTML = renderCustody(); break;
      case 'evidence': page.innerHTML = renderEvidence(); paintEvidenceList(); paintEvidenceDetail(); paintLabLinks(); paintLabRanking(); break;
      case 'ai': page.innerHTML = renderAsk(); break;
      case 'overview':
      default: page.innerHTML = renderOverview(); break;
    }
  }

  // ------------------------------------------------------------- overview
  function guardExamples(list) {
    list = list || [];
    if (!list.length) return '<span class="guard-ex">none found yet</span>';
    return list.slice(0, 3).map((x) => `<span class="guard-ex" title="${esc(x.fileId || '')}">${esc(x.complaintId || '')} · ${esc(x.value || '')}</span>`).join('');
  }
  function renderOverview() {
    const c = core(), l = lab(), s = cs(), ms = ls();
    const complaints = c.complaints || [];
    const nets = currentNetworks();
    const leads = c.leads || [];
    const linked = isLinked();
    const netIndex = {};
    nets.forEach((n, i) => { netIndex[n.id] = i; });
    const leadIds = new Set();
    leads.forEach((ld) => (ld.complaintIds || []).forEach((id) => leadIds.add(id)));
    const netLabels = {};
    nets.forEach((n, i) => { netLabels[n.id] = 'Network ' + String.fromCharCode(65 + i); });

    const dots = complaints.map((cp) => {
      let cls = 'dot';
      if (cp.networkId && netIndex[cp.networkId] !== undefined) cls += ' net-' + (netIndex[cp.networkId] % 5);
      else if (linked && leadIds.has(cp.id)) cls += ' lead-dot';
      const tip = `${cp.id} · ${cp.victim || ''} · ${cp.district || ''} · ${cp.networkId ? (netLabels[cp.networkId] + ' (' + cp.networkId + ')') : 'unlinked'}${leadIds.has(cp.id) ? ' · dashed lead' : ''}`;
      return `<button class="${cls}" type="button" data-act="dot" data-id="${esc(cp.id)}" title="${esc(tip)}">${esc(cp.id.replace('C', ''))}</button>`;
    }).join('');

    const sizes = nets.map((n) => n.size).join(', ');
    const hero = linked
      ? `<div class="eyebrow">LINKED · READY FOR HUMAN REVIEW</div>
         <h1>${esc(s.complaints || 50)} complaints.<br><em>${esc(s.networks || 0)} networks found.</em></h1>
         <p>Graph analysis merged complaints that share phones, UPI IDs, accounts, wallets, sites or IPs into ${esc(s.networks || 0)} networks (${esc(sizes)}). ${esc(s.unlinked || 0)} complaints stay unlinked, and ${esc(s.leads || 0)} dashed leads are flagged for a person. Every network now has a case file with cited claims, waiting for your approval.</p>`
      : `<div class="eyebrow">OBSERVE · LINK · WEAVE · VERIFY · FLAG · HUMAN GATE</div>
         <h1>50 separate complaints.<br><em>One fraud gang.</em></h1>
         <p>Each victim files alone. This system reads complaint text, screenshots, call recordings, video, PDFs and notes. It extracts phones, UPI IDs, accounts, wallets, sites and IPs, links complaints that share them, then weaves one case file where every finding points to a source line.</p>`;
    const heroButtons = linked
      ? `<button class="btn solid" type="button" data-act="tab" data-tab="networks">VIEW NETWORKS</button>
         <button class="btn ghost" type="button" data-act="tab" data-tab="case">OPEN CASE FILE</button>
         <button class="btn ghost" type="button" data-act="verify-all">VERIFY CUSTODY</button>
         <button class="btn ghost" type="button" data-act="tab" data-tab="evidence">ADD MEDIA EVIDENCE</button>`
      : `<button class="btn solid" type="button" data-act="link-core">LINK THE CASES</button>
         <button class="btn ghost" type="button" data-act="demo-media">LOAD DEMO MEDIA</button>
         <button class="btn ghost" type="button" data-act="tab" data-tab="evidence">OPEN EVIDENCE</button>
         <button class="btn ghost" type="button" data-act="tab" data-tab="ai">AI INVESTIGATOR</button>`;

    const stats = [
      [s.complaints || 50, 'Complaints', linked ? `${s.linked || 0} linked · ${s.unlinked || 0} unlinked` : 'Synthetic complaints loaded'],
      [linked ? (s.networks || 0) : 0, 'Networks found', linked ? `Sizes ${sizes || '—'}` : 'Press Link the cases'],
      [linked ? (s.leads || 0) : 0, 'Dashed leads', linked ? `${s.weakBridges || 0} weak bridge · ${s.scriptLeads || 0} script match` : 'Not merged automatically'],
      [linked ? (s.identifierMentions || 0) : 0, 'Identifier mentions', linked ? `${s.usableIdentifiers || 0} usable · ${s.ignoredIdentifiers || 0} ignored` : 'Extracted on link'],
      [s.claims || 0, 'Case claims', `${s.approvedClaims || 0} approved · ${s.selfCorrections || 0} self-corrections`],
      [ms.evidence || 0, 'Media evidence files', `${ms.identifiers || 0} IDs · ${ms.links || 0} links · ${(l.ai && l.ai.enabled) ? 'AI live' : 'rules'}`],
    ].map((x) => `<div class="stat"><div class="stat-num">${esc(x[0])}</div><div class="stat-label">${esc(x[1])}</div><div class="stat-sub">${esc(x[2])}</div></div>`).join('');

    const steps = linked && (c.steps || []).length
      ? `<section class="panel">
          <div class="panel-title-row"><div><h2>Orchestrator loop</h2><p class="sub">Each step is rule-based and logged. Evidence is treated as data only.</p></div><span class="pill solid">${esc((c.steps || []).length)} STEPS</span></div>
          <div class="steps-grid">${(c.steps || []).map((st, i) => `<div class="step-card"><div class="step-no">STEP ${String(i + 1).padStart(2, '0')}</div><div class="step-title">${esc(st.title || st.key)}</div><div class="step-detail">${esc(st.detail || '')}</div><div class="step-ms">${esc(st.ms || 0)} ms</div></div>`).join('')}</div>
        </section>` : '';

    const guards = linked
      ? `<section class="panel">
          <div class="panel-title-row"><div><h2>False-link protection</h2><p class="sub">Helpline numbers, victims' own numbers and official portals never merge complaints. These mentions were ignored.</p></div><span class="pill outline">${esc(s.ignoredIdentifiers || 0)} IGNORED</span></div>
          <div class="guard-grid">
            <div class="guard-card"><b>${esc(s.ignoredHelpline || 0)}</b><div class="guard-label">Helpline numbers</div><div class="guard-examples">${guardExamples((c.guards || {}).helplineExamples)}</div></div>
            <div class="guard-card"><b>${esc(s.ignoredVictimOwn || 0)}</b><div class="guard-label">Victim's own number</div><div class="guard-examples">${guardExamples((c.guards || {}).victimOwnExamples)}</div></div>
            <div class="guard-card"><b>${esc(s.ignoredOfficial || 0)}</b><div class="guard-label">Official portal</div><div class="guard-examples">${guardExamples((c.guards || {}).officialExamples)}</div></div>
          </div>
        </section>` : '';

    return `
      <section class="hero">
        <div class="hero-copy">
          ${hero}
          <div class="hero-buttons">${heroButtons}</div>
        </div>
        <div class="hero-side"><div class="hero-note">
          <span class="mono-label">HOW THIS WORKS</span>
          <ol class="steps">
            <li><b>Link complaints</b> by shared phones, UPI IDs, accounts, wallets, sites and IPs. Weak links stay dashed leads for a person.</li>
            <li><b>Rank accounts</b> by recency, money possibly left, victims and volume, with a reason for every point.</li>
            <li><b>Weave a case file</b> where every claim cites a file, a line and a SHA-256 hash.</li>
            <li><b>Add multimodal evidence</b> — screenshots, calls, video, PDFs and notes — in the Evidence tab, with optional AI reading.</li>
            <li><b>Human gate:</b> a named investigator approves claims before export. The AI has no approve or export tool.</li>
          </ol>
        </div></div>
      </section>

      <section class="stats" aria-label="Summary">${stats}</section>

      <div class="ov-grid">
        <section class="panel">
          <div class="panel-title-row">
            <div><h2>Complaint map</h2><p class="sub">${linked ? 'Colored dots show networks. Dashed rings mark complaints in a dashed lead. Click a dot to inspect.' : '50 separate grey dots, one per complaint. Press "Link the cases" to group them.'}</p></div>
            <span class="pill outline">${linked ? esc(s.networks || 0) + ' NETWORKS' : 'NOT LINKED'}</span>
          </div>
          <div class="dots-grid">${dots}</div>
          <div class="dot-legend">
            ${nets.map((n, i) => `<span class="legend-item"><span class="legend-swatch s${i % 3}"></span>${esc(n.id)} · ${esc(n.name)} (${esc(n.size)})</span>`).join('')}
            <span class="legend-item"><span class="legend-swatch unlinked"></span>Unlinked</span>
            <span class="legend-item"><span class="legend-swatch lead"></span>Dashed lead</span>
          </div>
          <div class="media-strip">
            <div class="ms-cell"><b>${esc(ms.evidence || 0)}</b><span>Media evidence files</span></div>
            <div class="ms-cell"><b>${esc(ms.links || 0)}</b><span>Cross-modal links</span></div>
            <div class="ms-cell"><b>${esc(ms.claims || 0)}</b><span>AI draft claims</span></div>
            <div class="ms-cell"><b>${(l.ai && l.ai.enabled) ? 'LIVE' : 'OFF'}</b><span>Gemini AI reading</span></div>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:12px">
            <button class="btn ghost small" type="button" data-act="demo-media">LOAD DEMO MEDIA</button>
            <button class="btn ghost small" type="button" data-act="tab" data-tab="evidence">OPEN EVIDENCE →</button>
            <button class="btn ghost small" type="button" data-act="tab" data-tab="ai">OPEN AI INVESTIGATOR →</button>
          </div>
        </section>

        <section class="panel">
          <div class="panel-title-row"><div><h2>What the rules do</h2><p class="sub">Why every link can be checked by an officer.</p></div></div>
          <ul class="bullet-list">
            <li><b>Extraction:</b> phones, UPI IDs, account numbers, domains, wallets and IPs, including Hindi digits. Offline, no language model.</li>
            <li><b>Network rule:</b> an identifier in 3 or more complaints merges them. Shared by only 2 is a weak bridge; it merges only if the pair shares a second hard identifier.</li>
            <li><b>Script similarity:</b> matching wording is always a dashed lead, never an automatic merge.</li>
            <li><b>Account ranking:</b> recency (30) + money possibly left (25) + victims (30) + volume (15), with a reason for every point.</li>
            <li><b>Self-correction:</b> a draft money-flow claim cites the wrong ledger line. The verifier rejects it, the scripted agent repairs the citation, and the retry passes.</li>
            <li><b>Multimodal:</b> images, audio, video, PDFs and notes are hashed, read by offline rules or AI, and linked to the same networks.</li>
          </ul>
        </section>
      </div>

      ${guards}
      ${steps}

      <div class="ov-grid">
        <section class="panel">
          <div class="panel-title-row"><div><h2>SDG 16 impact</h2><p class="sub">How a pilot can measure value.</p></div><span class="pill outline">PEACE · JUSTICE · STRONG INSTITUTIONS</span></div>
          <ul class="bullet-list">
            <li><b>16.3 Equal access to justice:</b> a small victim's complaint counts as part of a larger case. Measure the share of complaints joined to a case.</li>
            <li><b>16.4 Illicit flows:</b> trace money to further accounts and rank them for review. Measure value held and time to a freeze request.</li>
            <li><b>16.6 Accountable institutions:</b> cited claims, named approvals and a hash-chained custody log. Measure officer hours per case and claims rejected.</li>
          </ul>
        </section>
        <section class="panel">
          <div class="panel-title-row"><div><h2>Limits and safeguards</h2><p class="sub">Read before using any data.</p></div></div>
          <ul class="bullet-list">
            <li><b>Synthetic data is clean:</b> the 3-network result shows the pipeline works, not its accuracy on real complaints.</li>
            <li><b>Evidence law:</b> the export lists file hashes to help prepare a certificate. It is not a certificate. Section 63(4) BSA needs a hash and an expert's certification.</li>
            <li><b>Fairness:</b> a shared identifier is a lead, not proof of guilt. Mule account holders may also be victims.</li>
            <li><b>AI:</b> AI draft claims and identifiers need a named investigator. AI identifiers are leads. Connect <b>GEMINI_API_KEY</b> for OCR, transcription and AI Q&amp;A.</li>
            <li><b>Local only:</b> no login, roles or encryption. Run it locally and never load real victim data.</li>
          </ul>
        </section>
      </div>`;
  }

  // ------------------------------------------------------------- networks
  function coreComplaintText(cid) {
    const ev = (core().evidence) || {};
    return Object.keys(ev).filter((k) => k === cid || k.startsWith(cid + '/'))
      .map((k) => ((ev[k] && ev[k].lines) || []).join('\n')).join('\n').toLowerCase();
  }
  function identifierInText(ident, text) {
    const value = String(ident.value || '').toLowerCase();
    if (ident.type === 'phone') {
      const digits = value.replace(/\D/g, '');
      return digits.length >= 10 && text.replace(/\D/g, '').includes(digits);
    }
    return value.length > 0 && text.includes(value);
  }
  function networkGraphSvg(net, netIdx) {
    const shared = (net.shared || []).slice(0, 7);
    const complaints = net.complaintIds || [];
    const W = 860, H = 380, cx = W / 2, cy = H / 2;
    const texts = {};
    complaints.forEach((cid) => { texts[cid] = coreComplaintText(cid); });
    const rxOut = Math.min(365, Math.max(250, 210 + complaints.length * 7));
    const ryOut = 148, rxIn = 205, ryIn = 92;
    const fill = netIdx % 3 === 0 ? '#000000' : netIdx % 3 === 1 ? '#4a4a4a' : '#7a7a7a';
    const lines = [], nodes = [];
    const posOut = {};
    complaints.forEach((cid, ci) => {
      const a = -Math.PI / 2 + (ci * 2 * Math.PI) / Math.max(1, complaints.length);
      posOut[cid] = [cx + Math.cos(a) * rxOut, cy + Math.sin(a) * ryOut];
    });
    shared.forEach((s, si) => {
      const a = -Math.PI / 2 + (si * 2 * Math.PI) / Math.max(1, shared.length);
      const ix = cx + Math.cos(a) * rxIn, iy = cy + Math.sin(a) * ryIn;
      complaints.forEach((cid) => {
        if (!identifierInText(s, texts[cid] || '')) return;
        const op = posOut[cid];
        lines.push(`<line x1="${ix.toFixed(1)}" y1="${iy.toFixed(1)}" x2="${op[0].toFixed(1)}" y2="${op[1].toFixed(1)}" stroke="#b5b5b5" stroke-width="0.7"/>`);
      });
      const type = String(s.typeLabel || s.type || 'ID').toUpperCase();
      const label = String(s.display || s.value || '');
      const short = label.length > 18 ? label.slice(0, 8) + '…' + label.slice(-6) : label;
      nodes.push(`<g><title>${esc(type + ' ' + label + ' · in ' + (s.support || 0) + ' complaints: ' + ((s.complaintIds || []).join(', ')))}</title><rect x="${(ix - 63).toFixed(1)}" y="${(iy - 19).toFixed(1)}" width="126" height="38" fill="#ffffff" stroke="#000000" stroke-width="1"/><text x="${ix.toFixed(1)}" y="${(iy - 4).toFixed(1)}" text-anchor="middle" font-family="JetBrains Mono, monospace" font-size="6.6" font-weight="700" fill="#525252">${esc(type)} ×${esc(s.support || (s.complaintIds || []).length)}</text><text x="${ix.toFixed(1)}" y="${(iy + 8).toFixed(1)}" text-anchor="middle" font-family="JetBrains Mono, monospace" font-size="7.4" font-weight="600" fill="#000000">${esc(short)}</text></g>`);
    });
    nodes.push(`<circle cx="${cx}" cy="${cy}" r="3" fill="#000"/>`);
    complaints.forEach((cid) => {
      const p = posOut[cid];
      nodes.push(`<g><title>${esc(cid + ' · complaint')}</title><circle cx="${p[0].toFixed(1)}" cy="${p[1].toFixed(1)}" r="11" fill="${fill}" stroke="#000" stroke-width="0.8"/><text x="${p[0].toFixed(1)}" y="${(p[1] + 0.4).toFixed(1)}" text-anchor="middle" dominant-baseline="middle" font-family="JetBrains Mono, monospace" font-size="6.2" font-weight="700" fill="#ffffff">${esc(cid)}</text></g>`);
    });
    return `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="Link map for ${esc(net.id)}"><rect width="${W}" height="${H}" fill="#f5f5f5"/>${lines.join('')}${nodes.join('')}</svg>`;
  }
  function accountRowHtml(net, a, netIdx) {
    const key = `${net.id}-${a.account}`;
    const open = !!state.openAccounts[key];
    const parts = a.parts || [];
    const score = Number(a.score) || 0;
    const tip = `Score ${score.toFixed(1)} / 100 — ` + parts.map((p) => `${p.label}: ${Number(p.points).toFixed(1)}/${Math.round(Number(p.maxPoints) || 0)} (${p.detail})`).join(' · ');
    const tags = [];
    if (a.citedByVictims) tags.push('<span class="pill solid">NAMED IN COMPLAINTS</span>');
    else tags.push(`<span class="pill outline">REACHED VIA MONEY TRAIL · HOP ${esc(a.hop)}</span>`);
    if (!a.citedByVictims && (a.reachedFrom || []).length) tags.push(`<span class="mono-small">from ${esc((a.reachedFrom || []).join(', '))}</span>`);
    if (Number(a.balanceLeft) < 0) tags.push('<span class="pill soft">OUTFLOW ABOVE RECORDED INFLOW</span>');
    const partsHtml = parts.map((p) => {
      const max = Number(p.maxPoints) || 1;
      const pctW = Math.max(0, Math.min(100, (Number(p.points) / max) * 100));
      return `<div class="part-row"><div class="part-top"><b>${esc(p.label)}</b><span>${Number(p.points).toFixed(1)} / ${Math.round(max)}</span></div><div class="part-bar"><i style="width:${pctW}%"></i></div><div class="part-detail">${esc(p.detail)}</div></div>`;
    }).join('');
    return `<div class="account-row${open ? ' open' : ''}">
      <button class="account-main" type="button" data-act="toggle-account" data-key="${esc(key)}" title="${esc(tip)}">
        <span class="account-rank">${esc(a.rank)}</span>
        <span class="account-body">
          <span class="account-name">${esc(a.account)}</span>
          <span class="account-tags">${tags.join('')}</span>
          <span class="account-line">${esc(a.victims)} victims cite · ${esc(fmtInr(a.inflow))} in · ${esc(fmtInr(a.balanceLeft))} possibly left · ${esc(a.credits)} credits, ${esc(a.debits)} debits · last ${esc(a.lastActivity || '—')}</span>
        </span>
        <span class="account-score"><b>${score.toFixed(1)}</b><span>/ 100</span></span>
      </button>
      <div class="account-parts">${partsHtml}</div>
    </div>`;
  }
  function renderNetworks() {
    if (!isLinked()) {
      return `<section class="panel"><div class="empty"><div class="empty-mark">∅</div><div class="empty-title">No networks yet</div><p>Press "Link the cases" to group complaints that share phones, UPI IDs, accounts, wallets, sites or IPs.</p><button class="btn solid small" type="button" data-act="link-core">LINK THE CASES</button></div></section>`;
    }
    const nets = currentNetworks();
    if (!nets.length) {
      return `<section class="panel"><div class="empty"><div class="empty-title">No networks found</div><p>No group of complaints shares enough identifiers to merge. Dashed leads stay for review.</p></div></section>`;
    }
    let net = nets.find((n) => n.id === state.selectedNetworkId) || nets[0];
    state.selectedNetworkId = net.id;
    const netIdx = nets.indexOf(net);
    const letter = String.fromCharCode(65 + netIdx);
    const shared = net.shared || [];
    const accounts = net.accounts || [];
    const ids = net.complaintIds || [];

    const list = nets.map((n, i) => {
      const sh = n.shared || [], accts = n.accounts || [];
      const top = accts[0];
      const active = n.id === net.id ? ' active' : '';
      const chips = sh.slice(0, 3).map((s) => `<span class="net-mini-chip">${esc(typeShort(s.type))}: ${esc(shortValue(String(s.value || '')))}</span>`).join('')
        + (sh.length > 3 ? `<span class="net-mini-chip">+${sh.length - 3} more</span>` : '');
      return `<button class="net-card${active}" type="button" data-act="select-net" data-id="${esc(n.id)}">
        <div class="net-card-top"><span class="net-dot s${i % 3}"></span>Network ${String.fromCharCode(65 + i)}<span class="spacer"></span>${esc(n.size)} complaints</div>
        <div class="net-card-name">${esc(n.name)}</div>
        <div class="net-card-loss">Reported loss ${esc(fmtInr(n.totalLoss))}</div>
        <div class="net-card-chips">${chips}</div>
        ${top ? `<div class="net-top-account">Top account ${esc(shortValue(String(top.account)))} <b>${esc(Number(top.score).toFixed(1))}</b></div>` : ''}
      </button>`;
    }).join('');

    const netLinks = (lab().links || []).filter((l) => l.networkId === net.id && l.kind === 'evidence_to_network');
    const byEv = {};
    netLinks.forEach((ln) => {
      if (!byEv[ln.evidenceId]) byEv[ln.evidenceId] = { ev: ln, matches: [] };
      byEv[ln.evidenceId].matches.push(ln);
    });
    const mediaCards = Object.keys(byEv).map((evId) => {
      const g = byEv[evId];
      const first = g.ev;
      const idsTxt = g.matches.slice(0, 3).map((m) => esc(m.display || m.identifier)).join(', ') + (g.matches.length > 3 ? ' +' + (g.matches.length - 3) : '');
      return `<button class="link-card" type="button" data-act="open-media" data-ev="${esc(evId)}">
        <div class="link-top"><span class="pill solid">${esc(first.networkId)} MATCH</span><span class="pill outline">${esc(KIND_LABEL[first.evidenceKind] || first.evidenceKind || 'Evidence')}</span></div>
        <div class="link-id">${esc(first.evidenceName || evId)}</div>
        <p class="link-reason">Matches ${idsTxt}</p>
        ${first.quote ? `<div class="link-quote">${esc(first.location || '')}: “${esc(first.quote)}”</div>` : ''}
      </button>`;
    }).join('');

    const sharedChips = shared.map((s) => {
      const idsList = s.complaintIds || [];
      const tip = `${s.typeLabel || s.type} ${s.display}\nNamed in ${s.support || idsList.length} complaints: ${idsList.slice(0, 14).join(', ')}${idsList.length > 14 ? ' …' : ''}`;
      return `<span class="shared-chip" title="${esc(tip)}"><span><span class="sc-type">${esc(String(s.typeLabel || s.type || '').toUpperCase())}</span><span class="sc-val">${esc(s.display || s.value)}</span></span><span class="sc-count">×${esc(s.support || idsList.length)}</span></span>`;
    }).join('');

    return `
      <div class="net-layout">
        <div>
          <div class="panel-title-row" style="margin-bottom:10px"><h2>Networks</h2><span class="pill outline">${esc(nets.length)} FOUND</span></div>
          <div class="net-list">${list}</div>
        </div>
        <div class="net-detail">
          <section class="panel">
            <div class="net-head">
              <div class="letter-circle s${netIdx % 3}">${esc(letter)}</div>
              <div>
                <div class="net-head-title">Network ${esc(letter)} · ${esc(net.name)}</div>
                <div class="net-head-sub">${esc(net.size)} complaints joined by ${esc(shared.length)} shared identifiers · complaints ${esc(ids[0] || '—')}–${esc(ids[ids.length - 1] || '—')}</div>
              </div>
              <div class="net-head-loss"><b>${esc(fmtInr(net.totalLoss))}</b><span>total reported loss</span></div>
            </div>
          </section>

          <section class="panel">
            <div class="panel-title-row"><div><h2>Shared identifiers</h2><p class="sub">An identifier in 3 or more complaints merges them. Support is the number of complaints that name it. Hover a chip to see which complaints.</p></div><span class="pill outline">${esc(shared.length)} SHARED</span></div>
            <div class="shared-chip-list">${sharedChips}</div>
          </section>

          <section class="panel">
            <div class="panel-title-row"><div><h2>Link map</h2><p class="sub">Outer circles are complaints. Boxes are shared identifiers. A line means the complaint names that identifier.</p></div><span class="pill outline">${esc(ids.length)} COMPLAINTS</span></div>
            <div class="graph-box">${networkGraphSvg(net, netIdx)}</div>
          </section>

          <section class="panel">
            <div class="panel-title-row"><div><h2>Account ranking</h2><p class="sub">Rule-based score, not a language model: recency (30) + money possibly left (25) + victims (30) + volume (15). Click a row to see each point.</p></div><span class="pill outline">${esc(accounts.length)} ACCOUNTS</span></div>
            ${accounts.length ? accounts.map((a) => accountRowHtml(net, a, netIdx)).join('') : '<div class="empty-small">No accounts found for this network.</div>'}
            <div class="mini-note">Rank 1 = review first. Rank is a priority for a person to check, not a finding of guilt. Accounts with hop 1 or more were reached by following ledger transfers and are not named in complaints.</div>
          </section>

          <section class="panel">
            <div class="panel-title-row"><div><h2>Media evidence linked to ${esc(net.id)}</h2><p class="sub">Screenshots, calls, video, PDFs and notes from the Evidence tab that share an identifier with this network.</p></div><span class="pill outline">${esc(Object.keys(byEv).length)} FILES</span></div>
            ${mediaCards ? `<div class="link-list" style="max-height:none">${mediaCards}</div>` : `<div class="empty-small">No media evidence links to ${esc(net.id)} yet. Add files in the Evidence tab or load the demo media.</div><div style="margin-top:10px"><button class="btn ghost small" type="button" data-act="tab" data-tab="evidence">OPEN EVIDENCE →</button></div>`}
          </section>
        </div>
      </div>`;
  }
  function shortValue(value) {
    if (value.length <= 18) return value;
    return value.slice(0, 8) + '…' + value.slice(-5);
  }
  function typeShort(t) {
    return ({ phone: 'Phone', upi: 'UPI', account: 'Account', wallet: 'Wallet', domain: 'Site', ip: 'IP' }[t] || 'ID');
  }

  // -------------------------------------------------------------- case file
  function coreCitationChip(c) {
    return `<button class="cite-chip" type="button" data-act="open-core-cite" data-file="${esc(c.fileId)}" data-line="${esc(c.line)}" data-cid="${esc(c.complaintId || '')}">${esc(c.fileLabel || c.fileId)} · line ${esc(c.line)} <small>#${esc(shortHash(c.fileSha256, 8))}</small></button>`;
  }
  function renderCase() {
    if (!isLinked()) {
      return `<section class="panel"><div class="empty"><div class="empty-mark">∅</div><div class="empty-title">No case file yet</div><p>Link the complaints first. Each network then gets a case file with a timeline and cited claims, waiting for your approval.</p><button class="btn solid small" type="button" data-act="link-core">LINK THE CASES</button></div></section>`;
    }
    const c = core();
    const nets = currentNetworks();
    if (!nets.length) return `<section class="panel"><div class="empty"><div class="empty-title">No case files</div><p>No networks were found to weave into case files.</p></div></section>`;
    let selId = nets.some((n) => n.id === state.selectedNetworkId) ? state.selectedNetworkId : nets[0].id;
    state.selectedNetworkId = selId;
    const net = nets.find((n) => n.id === selId);
    const caseMap = (c.cases || {})[selId] || {};
    const claims = caseMap.claims || [];
    const timeline = caseMap.timeline || [];
    const corrections = caseMap.corrections || [];
    const approved = claims.filter((x) => x.status === 'approved').length;
    const rejected = claims.filter((x) => x.status === 'rejected').length;
    const verified = claims.filter((x) => x.verified === true).length;

    const netTabs = nets.map((n, i) => `<button class="net-tab${n.id === selId ? ' active' : ''}" type="button" data-act="select-net" data-id="${esc(n.id)}"><span class="net-dot s${i % 3}"></span>${esc(n.id)} · ${esc(n.name)}</button>`).join('');
    const gateStatus = approved + rejected === 0
      ? 'No claim reviewed yet. Approving needs your name; it is written to the claim and the custody log.'
      : `${approved} approved · ${rejected} rejected · ${claims.length - approved - rejected} waiting`;

    const claimsHtml = claims.length ? claims.map((cl) => {
      const status = cl.status || 'proposed';
      const cls = status === 'approved' ? ' approved' : status === 'rejected' ? ' rejected' : '';
      const pill = status === 'approved' ? '<span class="pill solid">APPROVED</span>'
        : status === 'rejected' ? '<span class="pill lead">REJECTED</span>' : '<span class="pill outline">PROPOSED</span>';
      const cites = (cl.citations || []).map(coreCitationChip).join('');
      const decision = cl.approvedAt ? `${status === 'approved' ? 'Approved' : 'Rejected'} by ${esc(cl.approvedBy || '')} · ${esc(fmtTime(cl.approvedAt))}` : '';
      const canApprove = cl.verified !== false;
      return `<div class="case-claim${cls}">
        <div class="case-claim-top">
          <span class="pill outline">${esc(cl.id)}</span>
          ${pill}
          <span class="case-claim-kind">${esc(CASE_KIND_LABEL[cl.kind] || cl.kind || 'Claim')}${cl.verified === false ? ' · UNVERIFIED' : ''}</span>
        </div>
        <p class="case-claim-text">${esc(cl.text || '')}</p>
        <div class="cite-row">${cites}</div>
        <div class="case-claim-actions">
          ${decision ? `<span class="case-claim-decision">${decision}</span>` : ''}
          ${status !== 'approved' && canApprove ? `<button class="btn solid small" type="button" data-act="decide-core" data-claim="${esc(cl.id)}" data-status="approved">${status === 'rejected' ? 'APPROVE INSTEAD' : 'APPROVE'}</button>` : ''}
          ${status !== 'rejected' ? `<button class="btn ghost small" type="button" data-act="decide-core" data-claim="${esc(cl.id)}" data-status="rejected">${status === 'approved' ? 'REJECT INSTEAD' : 'REJECT'}</button>` : ''}
        </div>
      </div>`;
    }).join('') : '<div class="empty-small">No claims in this case file.</div>';

    const timelineHtml = timeline.length ? `<div class="timeline">${timeline.map((e) => `<div class="timeline-item"><div class="timeline-date">${esc(e.date || '')}</div><div class="timeline-title">${esc(e.title || '')}</div><div class="timeline-detail">${esc(e.detail || '')}</div><div class="cite-row">${(e.citations || []).map(coreCitationChip).join('')}</div></div>`).join('')}</div>` : '<div class="empty-small">No timeline events.</div>';

    const corrHtml = (corrections.length || caseMap.rejectedDrafts) ? `
      <section class="panel">
        <div class="panel-title-row"><div><h2>Self-correction log</h2><p class="sub">The verifier rejected an unsupported draft citation. The scripted agent repaired it and the retry passed. This is not hidden.</p></div><span class="pill outline">${esc(caseMap.rejectedDrafts || corrections.length)} REJECTED DRAFT${(caseMap.rejectedDrafts || corrections.length) === 1 ? '' : 'S'}</span></div>
        ${corrections.map((x) => `<div class="correction-card"><b>${esc(x.claimId || '')}</b><p><b>Rejected because:</b> ${esc(x.rejectedBecause || '')}</p><p><b>Fix:</b> ${esc(x.fix || '')}</p></div>`).join('') || '<div class="empty-small">Draft rejection recorded.</div>'}
      </section>` : '';

    return `
      <section class="panel">
        <div class="panel-title-row">
          <div><h2>Case file</h2><p class="sub">Each claim cites the evidence line it rests on. Enter your name, approve or reject claims, then export the case file.</p></div>
          <span class="pill ${verified === claims.length ? 'solid' : 'outline'}">${esc(verified)} OF ${esc(claims.length)} CLAIMS VERIFIED</span>
        </div>
        <div class="net-tabs">${netTabs}</div>
        <div class="gate-panel">
          <div class="gate-top">
            <div class="gate-name"><label class="mono-label" for="caseApprover">INVESTIGATOR NAME</label><input id="caseApprover" class="input approver-input" type="text" placeholder="e.g. Inspector Rao" value="${esc(getApprover())}" autocomplete="off"></div>
            <div class="gate-status"><b>Human gate.</b> ${esc(gateStatus)}</div>
          </div>
          <div class="gate-bottom">
            <div class="gate-note">Export unlocks after one claim is approved. The file lists every claim, its citations, file hashes and the custody log.</div>
            <button class="btn solid small" type="button" data-act="export-core" data-net="${esc(selId)}">EXPORT CASE FILE</button>
          </div>
        </div>
        <div class="case-metrics">
          <div class="case-metric"><b>${esc(fmtInr(net.totalLoss))}</b><span>Total reported loss</span></div>
          <div class="case-metric"><b>${esc(net.size)}</b><span>Complaints joined</span></div>
          <div class="case-metric"><b>${esc(approved)} / ${esc(claims.length)}</b><span>Claims approved</span></div>
          <div class="case-metric"><b>${esc(caseMap.rejectedDrafts || 0)}</b><span>Self-corrections</span></div>
        </div>
      </section>

      <section class="panel">
        <div class="panel-title-row"><div><h2>Claims · ${esc(selId)} · ${esc(net.name)}</h2><p class="sub">The agent has no approve or export tool. Claims stay proposed until a named investigator decides.</p></div><span class="pill outline">${esc(claims.length)} CLAIMS</span></div>
        ${claimsHtml}
      </section>

      <section class="panel">
        <div class="panel-title-row"><div><h2>Timeline</h2><p class="sub">First and latest complaint, first ledger credit and largest onward transfer. Every event cites its source line.</p></div></div>
        ${timelineHtml}
      </section>

      ${corrHtml}`;
  }

  // ----------------------------------------------------------------- leads
  function renderLeads() {
    if (!isLinked()) {
      return `<section class="panel"><div class="empty"><div class="empty-mark">∅</div><div class="empty-title">No dashed leads yet</div><p>Link the complaints first. Weak bridges and similar scripts are then flagged here as dashed leads. They are never merged automatically.</p><button class="btn solid small" type="button" data-act="link-core">LINK THE CASES</button></div></section>`;
    }
    const c = core(), s = cs();
    const leads = c.leads || [];
    const weak = s.weakBridges || 0, script = s.scriptLeads || 0;
    const networkOf = {};
    (c.complaints || []).forEach((x) => { networkOf[x.id] = x.networkId || null; });
    const cards = leads.map((ld) => {
      const isWeak = ld.kind === 'weak_bridge';
      const ids = ld.complaintIds || [];
      const shared = ld.shared || [];
      const evidence = ld.evidence || [];
      const score = Number(ld.score) || 0;
      const chips = ids.map((id) => `<span class="lead-complaint" title="${networkOf[id] ? 'Member of ' + networkOf[id] : 'Unlinked complaint'}">${esc(id)}${networkOf[id] ? ' (' + esc(networkOf[id]) + ')' : ' (unlinked)'}</span>`).join('');
      const sharedHtml = shared.map((x) => `<span class="net-mini-chip">${esc(x.typeLabel || x.type)}: ${esc(x.display || x.value)} ×${esc(x.support || 0)}</span>`).join('');
      return `<div class="lead-card">
        <div class="lead-top">
          <span class="pill ${isWeak ? 'solid' : 'outline'}">${isWeak ? 'WEAK BRIDGE' : 'SCRIPT SIMILARITY'}</span>
          <span class="pill outline">${esc(ld.id)}</span>
          ${!isWeak ? `<span class="pill soft">WORDING MATCH ${esc(pct(score))}%</span>` : ''}
          ${chips}
        </div>
        <div class="lead-title">${esc(ld.title || '')}</div>
        <p class="lead-explain">${esc(ld.explanation || '')}</p>
        ${sharedHtml ? `<div class="lead-shared">${sharedHtml}</div>` : ''}
        ${evidence.length ? `<div class="cite-row">${evidence.map(coreCitationChip).join('')}</div>` : ''}
      </div>`;
    }).join('');
    return `
      <section class="panel">
        <div class="panel-title-row">
          <div><h2>Dashed leads · not merged</h2><p class="sub">${esc(weak)} weak bridges and ${esc(script)} script matches found. A weak bridge is one identifier shared by only 2 complaints. Script similarity is matching wording with no shared identifier. A person must confirm either one.</p></div>
          <span class="pill outline">${esc(leads.length)} LEADS</span>
        </div>
      </section>
      ${leads.length ? cards : `<section class="panel"><div class="empty-small">No dashed leads. Every complaint is either in a network or fully separate.</div></section>`}
      <section class="panel"><div class="mini-note" style="margin-top:0">Why this matters: a shared identifier is a lead, not proof of guilt. Mule account holders may themselves be victims. A dashed lead becomes a network only after a person checks the source lines and confirms it.</div></section>`;
  }

  // --------------------------------------------------------------- custody
  function reportBoxHtml(report, label) {
    if (!report) return `<div class="report-box">${esc(label)}: not checked yet. Press "Verify custody" to re-hash every file and walk the log hash chain.</div>`;
    const issues = report.issues || [];
    return `<div class="report-box ${report.ok ? 'ok' : 'bad'}">
      <b>${esc(report.ok ? 'Custody verified' : 'Custody check failed')} · ${esc(label)}</b>
      ${esc(report.filesChecked || 0)} files re-hashed · ${esc(report.entriesChecked || 0)} log entries checked · ${esc(issues.length)} issue${issues.length === 1 ? '' : 's'} · ${esc(fmtTime(report.checkedAt))}
      ${issues.length ? `<ul>${issues.map((x) => `<li>${esc(x)}</li>`).join('')}</ul>` : ''}
    </div>`;
  }
  function logHtml(entries) {
    entries = entries || [];
    if (!entries.length) return '<div class="empty-small" style="padding:12px 4px">No log entries yet.</div>';
    return entries.map((e) => `<div class="log-row">
      <div class="log-seq">${esc(e.seq)}</div>
      <div class="log-action">${esc(e.action)}<br>by ${esc(e.actor)}</div>
      <div class="log-detail">${esc(e.detail)}<small>hash ${esc(shortHash(e.hash, 18))} · prev ${esc(shortHash(e.prevHash, 12))}</small></div>
      <div class="log-time">${esc(fmtTime(e.at))}</div>
    </div>`).join('');
  }
  function renderCustody() {
    const c = core(), l = lab();
    const cust = c.custody || {};
    const labCust = l.custody || {};
    const files = cust.files || [];
    const labEv = currentEvidence();
    const labEntries = labCust.entries || [];
    const manifestRows = files.map((f) => {
      const search = `${f.id} ${f.name}`.toLowerCase();
      return `<div class="manifest-row" data-file="${esc(search)}">
        <div class="manifest-file">${esc(f.id)}</div>
        <div class="manifest-num">${esc(f.lines)}</div>
        <div class="manifest-num m-hide">${esc(f.bytes)}</div>
        <div class="manifest-hash m-hash" title="${esc(f.sha256)}">${esc(f.sha256)}</div>
      </div>`;
    }).join('');
    const labManifest = labEv.length ? labEv.map((e) => `<div class="manifest-row">
        <div class="manifest-file">${esc(e.id)} · ${esc(e.name)}</div>
        <div class="manifest-kind">${esc(KIND_LABEL[e.kind] || e.kind || '')}</div>
        <div class="manifest-num m-hide">${esc(fmtBytes(e.size))}</div>
        <div class="manifest-hash m-hash" title="${esc(e.sha256)}">${esc(e.sha256)}</div>
      </div>`).join('') : '<div class="empty-small" style="padding:12px 10px">No media evidence files yet.</div>';

    return `
      <section class="panel">
        <div class="panel-title-row">
          <div><h2>Verify custody</h2><p class="sub">Recomputes the SHA-256 hash of every case evidence file and every media evidence file, and checks both hash-chained custody logs. A changed file or an edited log entry is detected.</p></div>
          <button class="btn solid small" type="button" data-act="verify-all">VERIFY CUSTODY</button>
        </div>
        ${reportBoxHtml(cust.report, 'Case evidence')}
        ${reportBoxHtml(labCust.report, 'Media evidence')}
        <div class="mini-note">The export lists file hashes to help prepare a certificate. It is not a certificate: under section 63(4) of the Bharatiya Sakshya Adhiniyam, a certificate needs a hash and an expert certification.</div>
      </section>

      <section class="panel">
        <div class="panel-title-row">
          <div><h2>Evidence manifest · ${esc(files.length)} files</h2><p class="sub">SHA-256 recorded when the dataset is loaded. ${c.dataset ? 'Dataset: ' + esc(c.dataset.title || '') : ''}</p></div>
          <input id="manifestFilter" class="input" style="max-width:260px" type="search" placeholder="Filter files…">
        </div>
        <div class="manifest-box">
          <div class="manifest-row head"><div>File</div><div class="manifest-num">Lines</div><div class="manifest-num m-hide">Bytes</div><div class="m-hash">SHA-256</div></div>
          ${manifestRows}
        </div>
      </section>

      <section class="panel">
        <div class="panel-title-row"><div><h2>Custody log</h2><p class="sub">Append-only. Each entry carries the previous hash, its own hash, the actor and the time.</p></div><span class="pill outline">${esc((cust.entries || []).length)} ENTRIES</span></div>
        <div class="custody-log" style="max-height:360px">${logHtml(cust.entries || [])}</div>
      </section>

      <section class="panel">
        <div class="sub-section" style="margin-top:0;padding-top:0;border-top:0">
          <h3>Media evidence custody</h3>
          <p class="sub">Files uploaded in the Evidence tab are stored locally and hashed on arrival. AI reading and human decisions are written to this second hash chain.</p>
          <div class="manifest-box" style="margin-bottom:14px">
            <div class="manifest-row head"><div>File</div><div class="manifest-kind">Kind</div><div class="manifest-num m-hide">Size</div><div class="m-hash">SHA-256</div></div>
            ${labManifest}
          </div>
          <div class="custody-log">${logHtml(labEntries)}</div>
        </div>
      </section>`;
  }

  // -------------------------------------------------------------- evidence
  function matchesQuery(ev, q) {
    if (!q) return true;
    const hay = [
      ev.id, ev.name, ev.summary, ev.note, ev.text || '',
      ...(ev.identifiers || []).map((i) => `${i.display || ''} ${i.value || ''} ${i.quote || ''} ${i.typeLabel || ''}`),
      ...(ev.segments || []).map((x) => x.text || ''),
      ...(ev.claims || []).map((x) => `${x.text || ''} ${x.quote || ''}`),
    ].join('\n').toLowerCase();
    return q.toLowerCase().split(/\s+/).filter(Boolean).every((part) => hay.includes(part));
  }
  function queryHits(ev, q) {
    if (!q) return 0;
    const terms = q.toLowerCase().split(/\s+/).filter(Boolean);
    let hits = 0;
    const chunks = [ev.name, ev.summary, ...(ev.segments || []).map((x) => x.text || '')];
    for (const chunk of chunks) {
      const low = String(chunk || '').toLowerCase();
      for (const t of terms) if (low.includes(t)) hits++;
    }
    return hits;
  }
  function evidenceCardHtml(ev) {
    const active = ev.id === state.selectedEvidence ? ' active' : '';
    const q = state.query.trim();
    const hits = queryHits(ev, q);
    const statusClass = ev.status === 'analyzed' ? 'ok' : 'needs';
    const statusText = ev.status === 'analyzed'
      ? (ev.analysisMode === 'ai' ? 'AI READ' : ev.analysisMode === 'demo-rules' ? 'DEMO TEXT' : ev.analysisMode === 'rules' ? 'RULES READ' : 'READ')
      : 'NEEDS AI KEY';
    const claims = (ev.claims || []).length;
    return `<button class="evidence-card${active}" type="button" data-act="select-ev" data-id="${esc(ev.id)}">
      <div class="ev-top">
        <span class="ev-kind">${KIND_ICON[ev.kind] || KIND_ICON.text}${esc(KIND_LABEL[ev.kind] || ev.kind)}</span>
        ${ev.source === 'demo' ? '<span class="pill soft">DEMO</span>' : ''}
        <span class="ev-status ${statusClass}">${statusText}</span>
      </div>
      <div class="ev-name">${highlight(ev.name, q)}</div>
      <div class="ev-summary">${highlight(ev.summary || 'No summary yet.', q)}</div>
      <div class="ev-meta">
        <span><b>${(ev.identifiers || []).length}</b> IDs</span>
        ${claims ? `<span><b>${claims}</b> AI claim${claims === 1 ? '' : 's'}</span>` : ''}
        <span>${esc(fmtBytes(ev.size))}</span>
        <span>#${esc(shortHash(ev.sha256, 10))}</span>
      </div>
      ${q ? `<div class="ev-hits">${hits ? hits + ' text match' + (hits === 1 ? '' : 'es') + ' in this file' : 'match in metadata / IDs'}</div>` : ''}
    </button>`;
  }
  function renderEvidence() {
    const l = lab();
    const ai = l.ai || {};
    const evs = currentEvidence();
    const notice = ai.enabled
      ? `<div class="notice ai"><strong>AI is live (${esc(ai.model || ai.provider)}).</strong> Images and PDFs get OCR / vision reading, audio and video get transcription, and each file gets cited draft claims. Review every quote before you approve.</div>`
      : `<div class="notice"><strong>Offline rules are active.</strong> ${esc(ai.reason || 'Set GEMINI_API_KEY to turn on AI.')}${l.lastAiError ? `<br><strong>Last AI error:</strong> ${esc(l.lastAiError)}` : ''}</div>`;
    return `
      <div class="grid two">
        <section class="panel upload-panel">
          <div class="panel-head">
            <div><h2>Add evidence</h2><p class="sub">Screenshot, call recording, video, bank statement or note. Files stay on this machine.</p></div>
            <span class="pill outline">LOCAL ONLY</span>
          </div>
          <div id="dropzone" class="dropzone" tabindex="0" role="button" aria-label="Upload evidence files" data-act="pick-files">
            <div class="drop-icon"><svg viewBox="0 0 24 24" width="26" height="26" fill="none" stroke="currentColor" stroke-width="1.6"><path d="M12 16V4m0 0L7 9m5-5 5 5"/><path d="M4 16v3a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-3"/></svg></div>
            <div class="drop-title">Drop files here</div>
            <div class="drop-sub">PNG, JPG, WAV, MP3, MP4, MOV, WEBM, PDF, TXT, CSV · up to 24 MB each</div>
            <button class="btn ghost small" type="button" data-act="pick-files">CHOOSE FILES</button>
            <input id="fileInput" type="file" multiple hidden accept="image/*,audio/*,video/*,.pdf,.txt,.csv,.md,application/pdf,text/plain,text/csv">
          </div>
          <div id="uploadProgress" class="progress hidden"><span id="uploadLabel">Reading…</span><div class="bar"><i id="uploadBar"></i></div></div>
          <div class="paste-block">
            <label class="mono-label" for="noteInput">OR PASTE A SHORT TEXT NOTE</label>
            <div class="inline-form">
              <input id="noteInput" class="input" type="text" placeholder="e.g. Follow-up: caller +91 76543 21098 asked me to pay taskearn.pay@okaxis">
              <button class="btn solid small" type="button" data-act="add-note">ADD NOTE</button>
            </div>
          </div>
          ${notice}
        </section>

        <section class="panel">
          <div class="panel-head">
            <div><h2>Multimodal pipeline</h2><p class="sub">The original Case Link rules stay in charge of linking. AI adds reading and draft findings.</p></div>
            <div class="hero-buttons"><button class="btn solid small" type="button" data-act="demo-media">LOAD DEMO MEDIA</button><button class="btn ghost small" type="button" data-act="clear-media">CLEAR MEDIA</button></div>
          </div>
          <div class="media-strip" style="margin-top:0">
            <div class="ms-cell"><b>${esc(ls().evidence || 0)}</b><span>Evidence files</span></div>
            <div class="ms-cell"><b>${esc(ls().identifiers || 0)}</b><span>Identifiers extracted</span></div>
            <div class="ms-cell"><b>${esc(ls().links || 0)}</b><span>Cross-modal links</span></div>
            <div class="ms-cell"><b>${esc(ls().claims || 0)}</b><span>AI draft claims</span></div>
          </div>
          <ol class="steps">
            <li><b>Upload or paste</b> an image, audio, video, PDF, text note or CSV. Each file is stored and hashed (SHA-256).</li>
            <li><b>Read:</b> offline rules read text and PDFs. With GEMINI_API_KEY, AI reads images (OCR), audio/video (transcript) and PDFs, and proposes identifiers and claims with quotes.</li>
            <li><b>Validate:</b> identifiers and citations are checked against the source text. Unsupported ones are dropped.</li>
            <li><b>Link and rank:</b> identifiers link to NET-A, NET-B, NET-C or to other media files. Ranking adds media strength, support, network match and AI discovery.</li>
            <li><b>Human gate:</b> approve or reject each AI draft claim with your name before exporting.</li>
          </ol>
          <div style="margin-top:12px"><button class="btn ghost small" type="button" data-act="tab" data-tab="ai">OPEN AI INVESTIGATOR →</button></div>
        </section>
      </div>

      <div class="grid main-grid">
        <section class="panel evidence-panel">
          <div class="panel-head">
            <div><h2>Evidence <span id="evCount" class="count"></span></h2><p class="sub">Select a card to see OCR, transcript, identifiers and AI draft claims.</p></div>
          </div>
          <div class="search-row">
            <input id="evidenceSearch" class="input" type="search" value="${esc(state.query)}" placeholder="Search evidence, quotes, identifiers…">
            <span id="searchMeta" class="mono-small"></span>
          </div>
          <div class="approver-row">
            <label class="mono-label" for="evidenceApprover">INVESTIGATOR NAME FOR APPROVALS</label>
            <input id="evidenceApprover" class="input approver-input" type="text" placeholder="e.g. Inspector Rao" value="${esc(getApprover())}" autocomplete="off">
          </div>
          <div id="evidenceList" class="evidence-list"></div>
          <div id="evidenceEmpty" class="empty hidden">
            <div class="empty-mark">∅</div>
            <div class="empty-title">No evidence yet</div>
            <p>Load the synthetic demo bundle to see a payment receipt image, a call recording, a bank statement PDF and a follow-up note. Or upload your own files.</p>
            <button class="btn solid small" type="button" data-act="demo-media">LOAD DEMO MEDIA</button>
          </div>
        </section>
        <section class="panel detail-pane" id="evidenceDetailPane" aria-live="polite"><div class="empty-small">Select an evidence card to inspect its content.</div></section>
      </div>

      <div class="grid two">
        <section class="panel">
          <div class="panel-head"><div><h2>Cross-modal links <span id="labLinkCount" class="count"></span></h2><p class="sub">Same identifier, different media. AI-found identifiers stay labelled as leads.</p></div></div>
          <div id="labLinkList" class="link-list"></div>
        </section>
        <section class="panel">
          <div class="panel-head"><div><h2>Media-aware ranking</h2><p class="sub">Score = evidence type strength + cross-file support + known-network match + AI discovery. Every point has a reason.</p></div></div>
          <div id="labRankList" class="rank-list"></div>
        </section>
      </div>`;
  }
  function paintEvidenceList() {
    const list = $('#evidenceList');
    if (!list) return;
    const evs = currentEvidence();
    const q = state.query.trim();
    const shown = evs.filter((ev) => matchesQuery(ev, q));
    const count = $('#evCount');
    if (count) count.textContent = evs.length ? `${shown.length} of ${evs.length}` : '';
    const meta = $('#searchMeta');
    if (meta) meta.textContent = q ? `${shown.length} match${shown.length === 1 ? '' : 'es'}` : '';
    const empty = $('#evidenceEmpty');
    if (!evs.length) {
      list.innerHTML = '';
      if (empty) empty.classList.remove('hidden');
      return;
    }
    if (empty) empty.classList.add('hidden');
    list.innerHTML = shown.length ? shown.map(evidenceCardHtml).join('')
      : `<div class="empty-small">No evidence matches “${esc(q)}”. Clear the search or try an identifier.</div>`;
  }
  function claimHtmlMedia(c) {
    const status = c.status || 'proposed';
    const cls = status === 'approved' ? ' approved' : status === 'rejected' ? ' rejected' : '';
    const conf = Math.round((Number(c.confidence) || 0) * 100);
    const pillCls = status === 'proposed' ? 'solid' : status === 'approved' ? 'solid' : 'lead';
    const pillText = status === 'proposed' ? 'AI DRAFT · PROPOSED' : status === 'approved' ? 'APPROVED' : 'REJECTED';
    const decided = c.decidedAt ? `${status === 'approved' ? 'Approved' : 'Rejected'} by ${esc(c.approver || '')} · ${esc(fmtTime(c.decidedAt))}` : '';
    return `<div class="claim${cls}">
      <div class="claim-top">
        <span class="claim-id">${esc(c.id)}</span>
        <span class="pill ${pillCls} inline-pill">${pillText}</span>
        <span class="claim-conf">confidence ${conf}%</span>
      </div>
      <p class="claim-text">${highlight(c.text, state.query)}</p>
      <div class="claim-quote"><span class="loc">${esc(c.location || 'Source location')}</span>“${highlight(c.quote || '', state.query)}”</div>
      <div class="claim-actions">
        ${decided ? `<span class="claim-decision">${decided}</span>` : ''}
        ${status !== 'approved' ? `<button class="btn solid small" type="button" data-act="decide-media" data-claim="${esc(c.id)}" data-status="approved">${status === 'rejected' ? 'APPROVE INSTEAD' : 'APPROVE'}</button>` : ''}
        ${status !== 'rejected' ? `<button class="btn ghost small" type="button" data-act="decide-media" data-claim="${esc(c.id)}" data-status="rejected">${status === 'approved' ? 'REJECT INSTEAD' : 'REJECT'}</button>` : ''}
      </div>
    </div>`;
  }
  function paintEvidenceDetail() {
    const pane = $('#evidenceDetailPane');
    if (!pane) return;
    const ev = evidenceById(state.selectedEvidence);
    if (!ev) {
      pane.innerHTML = '<div class="empty-small">Select an evidence card to inspect its content.</div>';
      return;
    }
    const ignored = ev.ignoredIdentifiers || [];
    const flags = ev.riskFlags || [];
    const follow = ev.followUps || [];
    let media = '';
    if (ev.kind === 'image') {
      media = `<div class="media-box"><img src="${esc(ev.url)}" alt="Evidence image ${esc(ev.name)}" loading="lazy"></div>`;
    } else if (ev.kind === 'audio') {
      media = `<div class="media-box"><audio controls preload="metadata" src="${esc(ev.url)}">Your browser cannot play this audio file. <a href="${esc(ev.url)}">Download it</a>.</audio></div>`;
    } else if (ev.kind === 'video') {
      media = `<div class="media-box"><video controls preload="metadata" src="${esc(ev.url)}">Your browser cannot play this video file. <a href="${esc(ev.url)}">Download it</a>.</video></div>`;
    } else if (ev.kind === 'document') {
      media = `<div class="media-box"><iframe src="${esc(ev.url)}" title="PDF preview of ${esc(ev.name)}"></iframe><div class="file-bar"><span class="mono-small">PDF preview · ${esc(fmtBytes(ev.size))}</span><a href="${esc(ev.url)}" target="_blank" rel="noopener">OPEN IN NEW TAB →</a></div></div>`;
    }
    let claimsHtml;
    if ((ev.claims || []).length) claimsHtml = ev.claims.map(claimHtmlMedia).join('');
    else if (ev.status === 'needs_ai') claimsHtml = `<div class="claim-empty">No AI draft claims yet. This ${esc(ev.kind)} file needs <b>GEMINI_API_KEY</b> for OCR, transcription and claims. The file is already hashed and stored.</div>`;
    else if (ev.analysisMode === 'demo-rules') claimsHtml = `<div class="claim-empty">Offline rules read the bundled OCR / transcript text and found identifiers. Connect <b>GEMINI_API_KEY</b> to get AI draft claims and a written summary.</div>`;
    else if (ev.analysisMode === 'rules') claimsHtml = `<div class="claim-empty">Offline rules do not write claims. The extracted identifiers and links below come from this file. Connect <b>GEMINI_API_KEY</b> to let the AI draft cited claims from it.</div>`;
    else claimsHtml = `<div class="claim-empty">The AI found no claim with a direct supporting quote in this file.</div>`;

    const segs = ev.segments || [];
    const segmentsHtml = segs.length ? `<div class="seg-list">${segs.map((s) => `<div class="seg" data-seg-label="${esc(s.label || '')}"><div class="seg-label">${esc(s.label || 'Segment')}</div><div>${s.speaker ? `<span class="seg-speaker">${esc(s.speaker)}</span>` : ''}<div class="seg-text">${highlight(s.text || '', state.query)}</div></div></div>`).join('')}</div>`
      : `<div class="empty-small">${ev.status === 'needs_ai' ? 'No text yet. Connect GEMINI_API_KEY so the AI can read this media.' : 'No readable text or transcript.'}</div>`;
    const ids = ev.identifiers || [];
    const idsHtml = ids.length ? `<div class="id-table">
        <div class="id-row head"><div>Type</div><div>Value</div><div>Quote &amp; location</div></div>
        ${ids.map((i) => `<div class="id-row"><div><span class="pill soft">${esc(i.typeLabel || i.type)}</span></div><div class="id-val">${highlight(i.display || i.value || '', state.query)}<small>${i.origin === 'ai' ? 'FOUND BY AI' : i.alsoAi ? 'RULES + AI' : 'FOUND BY RULES'}</small></div><div class="id-quote">“${highlight(i.quote || '', state.query)}”<small>${esc(i.location || '')}</small></div></div>`).join('')}
      </div>` : '<div class="empty-small">No usable identifiers found in this file yet.</div>';
    const segTitle = ev.kind === 'image' ? 'OCR text' : ev.kind === 'audio' ? 'Transcript' : ev.kind === 'video' ? 'Transcript & on-screen text' : ev.kind === 'document' ? 'Document text' : 'Text content';

    pane.innerHTML = `
      <div class="detail-head">
        <div>
          <div class="ev-top" style="margin-bottom:7px">
            <span class="ev-kind">${KIND_ICON[ev.kind] || KIND_ICON.text}${esc(KIND_LABEL[ev.kind] || ev.kind)}</span>
            <span class="pill ${ev.analysisMode === 'ai' ? 'solid' : 'outline'}">${ev.analysisMode === 'ai' ? 'AI READ' : ev.analysisMode === 'demo-rules' ? 'BUNDLED DEMO TEXT' : ev.analysisMode === 'rules' ? 'LOCAL RULES' : 'STORED ONLY'}</span>
            ${ev.source === 'demo' ? '<span class="pill soft">SYNTHETIC DEMO</span>' : ''}
          </div>
          <div class="detail-title">${highlight(ev.name, state.query)}</div>
          <div class="detail-id">${esc(ev.id)} · ${esc(fmtBytes(ev.size))} · added ${esc(fmtTime(ev.addedAt))}</div>
        </div>
      </div>
      <div class="detail-actions">
        <a class="btn ghost small" href="${esc(ev.url)}" target="_blank" rel="noopener">OPEN ORIGINAL</a>
        <a class="btn ghost small" href="${esc(ev.url)}" download="${esc(ev.name)}">DOWNLOAD</a>
      </div>
      ${media}
      <div class="hash-box"><span class="mono-label">SHA-256 OF WHOLE FILE</span><div class="hash">${esc(ev.sha256 || '')}</div></div>
      <p class="detail-summary">${highlight(ev.summary || '', state.query)}</p>
      ${ev.note ? `<p class="detail-note">${esc(ev.note)}</p>` : ''}
      ${ev.aiError ? `<div class="ai-error">AI CALL FAILED · ${esc(ev.aiError)}</div>` : ''}

      <div class="detail-section">
        <div class="section-head"><h3>AI draft claims · human gate</h3><span class="hint">${(ev.claims || []).length ? 'Approve or reject with your name above' : 'No draft claims'}</span></div>
        ${claimsHtml}
      </div>
      <div class="detail-section">
        <div class="section-head"><h3>${esc(segTitle)}</h3><span class="hint">${segs.length} segment${segs.length === 1 ? '' : 's'}</span></div>
        ${segmentsHtml}
      </div>
      <div class="detail-section">
        <div class="section-head"><h3>Identifiers &amp; context</h3><span class="hint">${ids.length} found · rules and AI</span></div>
        ${idsHtml}
        ${ignored.length ? `<details class="ignored-box"><summary>${ignored.length} ignored mention${ignored.length === 1 ? '' : 's'} (helpline, official portal, victim's own number)</summary><ul>${ignored.map((i) => `<li>${esc(i.typeLabel || i.type)} · ${esc(i.display || i.value)} — ${esc(i.reason || 'Ignored')} <span class="mono-small">(${esc(i.location || '')})</span></li>`).join('')}</ul></details>` : ''}
      </div>
      ${flags.length ? `<div class="detail-section"><div class="section-head"><h3>AI risk flags</h3><span class="hint">Leads only · not proof</span></div><div class="flag-list">${flags.map((f) => `<div class="flag"><b>${esc(f.label)}</b><p>${esc(f.detail)}</p>${f.quote ? `<div class="claim-quote" style="margin-top:6px">“${esc(f.quote)}”</div>` : ''}</div>`).join('')}</div></div>` : ''}
      ${follow.length ? `<div class="detail-section"><div class="section-head"><h3>Suggested follow-up questions</h3><span class="hint">From AI</span></div><ul class="ignored-box" style="margin:0;padding-left:18px">${follow.map((q) => `<li style="margin-bottom:4px">${esc(q)}</li>`).join('')}</ul></div>` : ''}`;
  }
  function paintLabLinks() {
    const box = $('#labLinkList');
    if (!box) return;
    const links = lab().links || [];
    const count = $('#labLinkCount');
    if (count) count.textContent = links.length ? String(links.length) : '';
    if (!links.length) {
      box.innerHTML = '<div class="empty-small">No links yet. Load the demo media or add evidence with a phone, UPI ID, account, wallet, site or IP.</div>';
      return;
    }
    box.innerHTML = links.map((l) => {
      const isNet = l.kind === 'evidence_to_network';
      const conf = pct(l.confidence);
      const tags = [];
      if (isNet) tags.push(`<span class="pill solid">${esc(l.networkId)} · ${esc(l.networkName || '')}</span>`);
      tags.push(`<span class="pill outline">${esc(l.identifierLabel || l.identifierType || 'ID')}</span>`);
      tags.push(`<span class="pill soft">${l.origin === 'ai' ? 'AI FOUND · LEAD' : 'RULES MATCH'}</span>`);
      const files = isNet ? `${(l.complaintIds || []).length} complaints in ${l.networkId}` : `${l.evidenceName} + ${l.otherEvidenceName}`;
      return `<button class="link-card" type="button" data-act="open-media" data-ev="${esc(l.evidenceId)}">
        <div class="link-top">${tags.join('')}</div>
        <div class="link-id">${highlight(l.display || l.identifier || '', state.query)}</div>
        <p class="link-reason">${esc(l.basis || '')} · confidence ${conf}%</p>
        ${l.quote ? `<div class="link-quote">${esc(l.evidenceName || '')} · ${esc(l.location || '')}: “${highlight(l.quote, state.query)}”</div>` : ''}
        <div class="link-files">${esc(files)}</div>
      </button>`;
    }).join('');
  }
  function paintLabRanking() {
    const box = $('#labRankList');
    if (!box) return;
    const rows = lab().ranking || [];
    if (!rows.length) {
      box.innerHTML = '<div class="empty-small">The ranking appears after evidence with identifiers is loaded.</div>';
      return;
    }
    box.innerHTML = rows.map((r, idx) => {
      const support = r.evidenceCount || r.support || 0;
      return `<button class="rank-item" type="button" data-act="open-media" data-ev="${esc((r.evidenceIds || [])[0] || '')}">
        <div class="rank-no">${String(idx + 1).padStart(2, '0')}</div>
        <div>
          <div class="rank-val">${highlight(r.display || r.value || '', state.query)}</div>
          <div class="rank-type">${esc(r.typeLabel || r.type)} · seen in ${support} file${support === 1 ? '' : 's'}</div>
          <ul class="rank-reasons">${(r.reasons || []).map((x) => `<li>${esc(x)}</li>`).join('')}</ul>
          <div class="rank-tags">${(r.mediaTypes || []).map((m) => `<span class="rank-tag">${esc(KIND_LABEL[m] || m)}</span>`).join('')}${(r.networkIds || []).map((n) => `<span class="rank-tag" style="border-color:#000;color:#000">${esc(n)}</span>`).join('')}</div>
        </div>
        <div class="rank-score"><b>${Math.round(Number(r.score) || 0)}</b><span>${esc(r.tier || '')}</span><div class="rank-bar"><i style="width:${Math.max(0, Math.min(100, Number(r.score) || 0))}%"></i></div></div>
      </button>`;
    }).join('');
  }

  // -------------------------------------------------------------------- AI
  function citeButtonHtml(c, kind) {
    return `<button class="cite" type="button" data-act="open-media-cite" data-ev="${esc(c.evidenceId)}" data-loc="${esc(c.location || '')}">
      <span class="cite-head"><b>${esc(c.evidenceId)}</b>${c.evidenceName ? ' · ' + esc(c.evidenceName) : ''}${c.location ? ' · ' + esc(c.location) : ''}</span>
      <span class="cite-quote">“${esc(c.quote || '')}”</span>
    </button>`;
  }
  function renderAsk() {
    const l = lab();
    const ai = l.ai || {};
    const ask = l.lastAsk;
    const brief = l.caseBrief;
    const askResult = state.askPending
      ? '<div class="empty-small">Reading all evidence and checking citations…</div>'
      : ask
        ? `<div class="ask-meta"><span class="pill ${ask.mode === 'ai' ? 'solid' : 'outline'}">${ask.mode === 'ai' ? 'AI ANSWER' : 'OFFLINE SEARCH'}</span><span class="mono-small">Q: ${esc(ask.question || '')}</span></div>
           <p class="answer ${ask.mode === 'ai' ? 'ai' : ''}">${esc(ask.answer || '')}</p>
           ${ask.warning ? `<div class="ask-warning">${esc(ask.warning)}</div>` : ''}
           ${(ask.citations || []).length ? `<div class="cite-list">${ask.citations.map((c) => citeButtonHtml(c, 'ask')).join('')}</div>` : (ask.mode !== 'ai' && currentEvidence().length ? '<div class="mono-small">Tip: search an exact ID, file name or word. Offline mode is keyword search.</div>' : '')}`
        : '<div class="empty-small">No question asked yet. The answer will appear here with clickable citations.</div>';

    const briefHtml = brief && currentEvidence().length
      ? `<p class="brief-text">${esc(brief.text || '')}</p>
         ${brief.warning ? `<div class="ask-warning">${esc(brief.warning)}</div>` : ''}
         ${(brief.actions || []).length ? `<div class="brief-actions">${brief.actions.map((a, i) => `<div class="brief-action"><span class="num">${String(i + 1).padStart(2, '0')}</span><span>${esc(a)}</span></div>`).join('')}</div>` : ''}
         ${(brief.citations || []).length ? `<div class="cite-list">${brief.citations.map((c) => citeButtonHtml(c, 'brief')).join('')}</div>` : ''}
         <div class="mono-small" style="margin-top:10px">${brief.mode === 'ai' ? 'Written by AI from the loaded evidence. Check each citation.' : 'Written by offline rules. Connect GEMINI_API_KEY for an AI brief.'}${l.lastBriefAt ? ' · ' + esc(fmtTime(l.lastBriefAt)) : ''}</div>`
      : '<div class="empty-small">No case brief yet. Load the demo media or add evidence, then refresh the brief.</div>';

    const features = [
      ['Image OCR &amp; vision', 'Read payment receipts, chat screenshots and bank SMS. Each identifier cites the OCR line.'],
      ['Audio &amp; video transcription', 'Transcribe scam calls and screen recordings with timestamps and speaker labels.'],
      ['PDF &amp; document reading', 'Read statements and forms, including pages with no text layer when AI vision is on.'],
      ['Cross-modal leads', 'Match the same phone, UPI ID or account across text, image, audio and PDF. AI-found links stay labelled leads.'],
      ['AI investigator &amp; brief', 'Ask questions across every file and get a short case brief with verified, clickable citations.'],
      ['Human gate', 'AI draft claims stay proposed until a named investigator approves or rejects them. The AI has no approve or export tool.'],
    ];
    return `
      <section class="panel">
        <div class="panel-title-row">
          <div><h2>AI Investigator <span class="pill inline-pill ${ai.enabled ? 'solid' : 'outline'}">${ai.enabled ? 'AI LIVE · ' + esc(String(ai.provider || '').toUpperCase()) : 'OFFLINE RULES'}</span></h2><p class="sub">${ai.enabled ? 'Gemini model ' + esc(ai.model || '') + ' reads media and answers questions. Every answer must quote the evidence.' : esc(ai.reason || 'Set GEMINI_API_KEY to turn on AI reading and answers.')}</p></div>
          <button class="btn ghost small" type="button" data-act="tab" data-tab="evidence">OPEN EVIDENCE →</button>
        </div>
        <div class="ai-feature-list">${features.map((f) => `<div class="ai-feature"><b>${f[0]}</b><p>${f[1]}</p></div>`).join('')}</div>
        <div class="code-line">export GEMINI_API_KEY=your_key_here &amp;&amp; python multimodal/server.py --port 8080 --demo</div>
        <div class="mini-note">The AI only proposes text, identifiers and claims. Identifiers must exist in the source text (or OCR/transcript), and citations are checked before display. Prompts treat evidence as untrusted data and give the model no tools.</div>
      </section>

      <div class="grid two">
        <section class="panel ask-panel">
          <div class="panel-head"><div><h2>Ask the evidence</h2><p class="sub">Ask a question across every file. Each answer cites a location and quote.</p></div><span class="pill ${ask && ask.mode === 'ai' ? 'solid' : 'outline'}">${ask && ask.mode === 'ai' ? 'AI ANSWER' : 'OFFLINE SEARCH'}</span></div>
          <div class="inline-form">
            <input id="askInput" class="input" type="text" placeholder="Ask: which files mention wealthgain.help@ybl?">
            <button class="btn solid small" type="button" data-act="ask">ASK</button>
          </div>
          <div class="chips" id="askChips">
            <button class="chip" type="button" data-act="ask-chip" data-q="Which evidence links to a known network?">Which files link to a known network?</button>
            <button class="chip" type="button" data-act="ask-chip" data-q="Which ID is strongest?">Which ID is strongest?</button>
            <button class="chip" type="button" data-act="ask-chip" data-q="What should the investigator check next?">What should I check next?</button>
            <button class="chip" type="button" data-act="ask-chip" data-q="Where did the money go?">Where did the money go?</button>
          </div>
          <div id="askResult" class="ask-result">${askResult}</div>
        </section>

        <section class="panel brief-panel">
          <div class="panel-head">
            <div><h2>AI case brief <span class="pill inline-pill ${brief && brief.mode === 'ai' ? 'solid' : 'outline'}">${brief && brief.mode === 'ai' ? 'AI BRIEF' : 'OFFLINE BRIEF'}</span></h2><p class="sub">A short read on all media evidence, plus next steps. Citations must quote the source file.</p></div>
            <button class="btn ghost small" type="button" data-act="refresh-brief">REFRESH BRIEF</button>
          </div>
          <div id="caseBrief" class="brief-body">${briefHtml}</div>
        </section>
      </div>

      <section class="panel">
        <div class="panel-title-row"><div><h2>How AI connects to the Case Link rules</h2><p class="sub">The original five tabs still use the deterministic rules. AI findings never bypass the human gate.</p></div></div>
        <div class="media-strip" style="margin-top:0">
          <div class="ms-cell"><b>${esc(ls().aiClaims || 0)}</b><span>AI draft claims</span></div>
          <div class="ms-cell"><b>${esc(ls().approvedClaims || 0)}</b><span>Approved by investigator</span></div>
          <div class="ms-cell"><b>${esc(ls().crossModalLinks || 0)}</b><span>Cross-media links</span></div>
          <div class="ms-cell"><b>${esc(ls().networkLinks || 0)}</b><span>Links to known networks</span></div>
        </div>
      </section>`;
  }

  // ----------------------------------------------------------------- modal
  function openCoreCitation(fileId, line, complaintId) {
    const ev = (core().evidence || {})[fileId];
    if (!ev) { toast('Source file not found in evidence snapshot.', true); return; }
    state.modalCitation = { fileId, fileLabel: ev.name || fileId, line: Number(line) || 1, complaintId: complaintId || '', sha: ev.sha256 || '', lines: ev.lines || [] };
    renderModal();
  }
  function renderModal() {
    const root = $('#modalRoot');
    if (!root) return;
    const c = state.modalCitation;
    if (!c) { root.innerHTML = ''; return; }
    const lines = c.lines || [];
    const rows = lines.map((line, i) => `<div class="modal-line${i + 1 === c.line ? ' highlight' : ''}"><span class="ln">${i + 1}</span><span class="lt">${esc(line || ' ')}</span></div>`).join('');
    root.innerHTML = `
      <div class="modal-backdrop" data-act="close-modal-backdrop">
        <div class="modal" role="dialog" aria-modal="true" aria-label="Evidence source ${esc(c.fileId)}">
          <div class="modal-head">
            <div>
              <div class="modal-title">${esc(c.fileLabel || c.fileId)}</div>
              <div class="mono-small" style="margin-top:4px">${esc(c.fileId)}${c.complaintId ? ' · complaint ' + esc(c.complaintId) : ''} · line ${esc(c.line)} of ${lines.length}</div>
            </div>
            <button class="modal-close" type="button" data-act="close-modal" aria-label="Close">×</button>
          </div>
          <div class="modal-body">
            <div class="modal-hash"><span class="mono-label">SHA-256 OF THE WHOLE FILE</span><code>${esc(c.sha || '')}</code></div>
            <div class="modal-lines">${rows}</div>
            <div class="mini-note">The highlighted line is the source of this citation. The file hash is recorded when the source is loaded and re-checked by "Verify custody".</div>
          </div>
        </div>
      </div>`;
  }

  // -------------------------------------------------------------- actions
  async function linkCore() {
    if (state.busy) return;
    state.busy = true;
    try {
      const snap = await api('/api/link', { method: 'POST', body: {} });
      state.core = snap;
      ensureSelections();
      const s = snap.summary || {};
      toast(`Linked ${s.complaints || 50} complaints into ${s.networks || 0} networks, left ${s.unlinked || 0} unlinked, ${s.leads || 0} dashed leads.`);
      renderAll();
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  async function resetCore() {
    if (state.busy) return;
    if (!window.confirm('Clear link results, claims and decisions? Media evidence in the Evidence tab stays.')) return;
    state.busy = true;
    try {
      const snap = await api('/api/reset', { method: 'POST', body: {} });
      state.core = snap;
      state.selectedNetworkId = 'NET-A';
      state.modalCitation = null;
      renderAll();
      toast('Case Link results cleared. Evidence manifest is unchanged.');
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  async function decideCore(claimId, status) {
    const name = askApprover();
    if (!name) return;
    if (state.busy) return;
    state.busy = true;
    try {
      const snap = await api('/api/decisions', { method: 'POST', body: { claimId, status, approver: name } });
      state.core = snap;
      toast(`Claim ${claimId} ${status}.`);
      renderAll();
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  async function exportCore(netId) {
    if (state.busy) return;
    const caseMap = ((core().cases || {})[netId]) || {};
    const approved = (caseMap.claims || []).filter((x) => x.status === 'approved').length;
    if (approved === 0) {
      toast('Approve at least one claim before exporting the case file.', true);
      return;
    }
    state.busy = true;
    const by = getApprover();
    try {
      const data = await api('/api/export?network=' + encodeURIComponent(netId) + (by ? '&by=' + encodeURIComponent(by) : ''));
      const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `${netId}_case_file.json`;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      setTimeout(() => URL.revokeObjectURL(url), 1500);
      const fresh = await api('/api/state');
      state.core = fresh;
      renderAll();
      toast(`Exported ${netId}_case_file.json for ${netId}.`);
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  async function verifyAllCustody() {
    if (state.busy) return;
    state.busy = true;
    try {
      const c = await api('/api/custody/verify', { method: 'POST', body: {} });
      const media = await api('/api/multimodal/custody/verify', { method: 'POST', body: {} });
      const l = media.state || media;
      state.core = c;
      state.lab = l;
      const cr = (c.custody || {}).report || {};
      const lr = media.report || (l.custody || {}).report || {};
      const ok = cr.ok !== false && lr.ok !== false;
      toast(ok
        ? `Custody verified: ${cr.filesChecked || 0} case files + ${lr.filesChecked || 0} media files and ${cr.entriesChecked || 0} + ${lr.entriesChecked || 0} log entries match.`
        : `Custody check failed: ${((cr.issues || [])[0] || (lr.issues || [])[0] || 'see issues')}`, !ok);
      renderAll();
      const box = $('#page .report-box');
      if (box && box.scrollIntoView) box.scrollIntoView({ behavior: 'smooth', block: 'center' });
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  function readFileAsDataURL(file) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(String(reader.result || ''));
      reader.onerror = () => reject(new Error('Could not read ' + file.name));
      reader.readAsDataURL(file);
    });
  }
  async function uploadFiles(fileList) {
    const files = Array.from(fileList || []);
    if (!files.length || state.busy) return;
    state.busy = true;
    const prog = $('#uploadProgress'), label = $('#uploadLabel'), bar = $('#uploadBar');
    if (prog) prog.classList.remove('hidden');
    let okCount = 0, lastId = null;
    try {
      for (let i = 0; i < files.length; i++) {
        const file = files[i];
        if (file.size > 24 * 1024 * 1024) { toast(`${file.name} is larger than 24 MB and was skipped.`, true); continue; }
        if (label) label.textContent = `${i + 1}/${files.length} · Reading and analysing ${file.name}…`;
        if (bar) bar.style.width = Math.round((i / files.length) * 100) + '%';
        try {
          const dataUrl = await readFileAsDataURL(file);
          const data = await api('/api/multimodal/evidence', { method: 'POST', body: { name: file.name, mime: file.type || '', dataBase64: dataUrl } });
          state.lab = data.state;
          lastId = data.evidence && data.evidence.id;
          okCount++;
        } catch (err) {
          toast(`${file.name}: ${err.message}`, true);
        }
        if (bar) bar.style.width = Math.round(((i + 1) / files.length) * 100) + '%';
      }
      if (lastId) state.selectedEvidence = lastId;
      ensureSelections();
      if (okCount) toast(`Added ${okCount} evidence file${okCount === 1 ? '' : 's'}. ${(lab().ai && lab().ai.enabled) ? 'AI analysis complete.' : 'Offline rules applied.'}`);
    } finally {
      state.busy = false;
      setTimeout(() => { const p = $('#uploadProgress'); if (p) p.classList.add('hidden'); }, 450);
      renderAll();
    }
  }
  async function addNote() {
    const input = $('#noteInput');
    const text = input ? input.value.trim() : '';
    if (!text) { toast('Type a note first.', true); if (input) input.focus(); return; }
    if (state.busy) return;
    state.busy = true;
    try {
      const stamp = new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-');
      const data = await api('/api/multimodal/evidence', { method: 'POST', body: { name: `note_${stamp}.txt`, mime: 'text/plain', text } });
      state.lab = data.state;
      state.selectedEvidence = data.evidence && data.evidence.id;
      ensureSelections();
      renderAll();
      toast('Text note added' + ((lab().ai && lab().ai.enabled) ? ' and read by AI.' : '.'));
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  async function demoMedia() {
    if (state.busy) return;
    state.busy = true;
    try {
      const data = await api('/api/multimodal/demo', { method: 'POST', body: {} });
      state.lab = data.state;
      if (!state.selectedEvidence) ensureSelections();
      renderAll();
      toast(data.added ? `Loaded ${data.added} synthetic demo files (image, audio, PDF, text).` : 'Demo media files are already loaded.');
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  async function clearMedia() {
    if (state.busy) return;
    if (!window.confirm('Clear all media evidence, AI draft claims and media decisions from the Evidence tab?')) return;
    state.busy = true;
    try {
      const data = await api('/api/multimodal/reset', { method: 'POST', body: {} });
      state.lab = data.state;
      state.selectedEvidence = null;
      ensureSelections();
      renderAll();
      toast('Media evidence cleared.');
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  function selectEvidence(id, switchTab) {
    if (!evidenceById(id)) return;
    state.selectedEvidence = id;
    if (switchTab && state.tab !== 'evidence') {
      state.tab = 'evidence';
      try { window.history.replaceState(null, '', '#evidence'); } catch (e) { /* ignore */ }
      renderAll(false);
      window.scrollTo(0, 0);
    } else {
      paintEvidenceList();
      paintEvidenceDetail();
    }
    if (window.innerWidth < 1080) {
      const pane = $('#evidenceDetailPane');
      if (pane && pane.scrollIntoView) pane.scrollIntoView({ behavior: 'smooth', block: 'start' });
    }
  }
  async function decideMedia(claimId, status) {
    const name = askApprover();
    if (!name) return;
    if (state.busy) return;
    state.busy = true;
    try {
      const data = await api('/api/multimodal/decision', { method: 'POST', body: { claimId, status, approver: name } });
      state.lab = data.state;
      ensureSelections();
      renderAll();
      toast(`Media claim ${claimId} ${status}.`);
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  async function askQuestion(question) {
    const q = (question || '').trim();
    if (!q) { toast('Type a question first.', true); return; }
    if (state.askPending) return;
    state.askPending = true;
    if (state.tab === 'ai') {
      const box = $('#askResult');
      if (box) box.innerHTML = '<div class="empty-small">Reading all evidence and checking citations…</div>';
    }
    try {
      const data = await api('/api/multimodal/ask', { method: 'POST', body: { question: q } });
      state.lab = data.state;
      state.askPending = false;
      ensureSelections();
      renderAll();
    } catch (err) {
      state.askPending = false;
      if (state.tab === 'ai') renderAll();
      toast(err.message, true);
    }
  }
  async function refreshBrief() {
    if (state.busy) return;
    if (!currentEvidence().length) { toast('Add evidence before building a brief.', true); return; }
    state.busy = true;
    try {
      const data = await api('/api/multimodal/brief', { method: 'POST', body: {} });
      state.lab = data.state;
      ensureSelections();
      renderAll();
      const b = lab().caseBrief || {};
      toast(b.mode === 'ai' ? 'AI case brief refreshed.' : 'Offline case brief refreshed.');
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }
  function openMediaCitation(evId, loc) {
    if (!evidenceById(evId)) return;
    state.selectedEvidence = evId;
    state.tab = 'evidence';
    try { window.history.replaceState(null, '', '#evidence'); } catch (e) { /* ignore */ }
    renderAll(false);
    window.scrollTo(0, 0);
    setTimeout(() => {
      const detail = $('#evidenceDetailPane');
      if (!detail) return;
      const want = String(loc || '').toLowerCase();
      const target = want ? Array.from(detail.querySelectorAll('[data-seg-label]')).find((el) => {
        const l = (el.getAttribute('data-seg-label') || '').toLowerCase();
        return l === want || want.startsWith(l) || l.startsWith(want) || want.includes(l);
      }) : null;
      if (target) {
        target.scrollIntoView({ behavior: 'smooth', block: 'center' });
        target.classList.add('flash');
        setTimeout(() => target.classList.remove('flash'), 2200);
      } else if (detail.scrollIntoView) {
        detail.scrollIntoView({ behavior: 'smooth', block: 'start' });
      }
    }, 80);
  }

  async function handleAction(el, event) {
    const act = el.getAttribute('data-act');
    if (!act) return;
    if (act === 'tab') { activateTab(el.getAttribute('data-tab') || 'overview'); return; }
    if (act === 'link-core') { await linkCore(); return; }
    if (act === 'select-net') {
      state.selectedNetworkId = el.getAttribute('data-id') || state.selectedNetworkId;
      renderAll();
      return;
    }
    if (act === 'dot') {
      const id = el.getAttribute('data-id');
      const cp = (core().complaints || []).find((x) => x.id === id);
      if (cp && cp.networkId) {
        state.selectedNetworkId = cp.networkId;
        state.tab = 'networks';
        try { window.history.replaceState(null, '', '#networks'); } catch (e) { /* ignore */ }
        renderAll(false);
        window.scrollTo(0, 0);
      } else if (cp) {
        toast(`${cp.id} · ${cp.victim || ''} · ${cp.district || ''} · ${cp.networkId ? cp.networkId : 'unlinked complaint'}.`);
      }
      return;
    }
    if (act === 'toggle-account') {
      const key = el.getAttribute('data-key') || '';
      state.openAccounts[key] = !state.openAccounts[key];
      renderAll();
      return;
    }
    if (act === 'open-core-cite') {
      openCoreCitation(el.getAttribute('data-file') || '', el.getAttribute('data-line') || 1, el.getAttribute('data-cid') || '');
      return;
    }
    if (act === 'close-modal') { state.modalCitation = null; renderModal(); return; }
    if (act === 'close-modal-backdrop') {
      if (event && event.target === el) { state.modalCitation = null; renderModal(); }
      return;
    }
    if (act === 'decide-core') { await decideCore(el.getAttribute('data-claim') || '', el.getAttribute('data-status') || ''); return; }
    if (act === 'export-core') { await exportCore(el.getAttribute('data-net') || state.selectedNetworkId); return; }
    if (act === 'verify-all') { await verifyAllCustody(); return; }
    if (act === 'pick-files') {
      const inp = $('#fileInput');
      if (inp) inp.click();
      return;
    }
    if (act === 'add-note') { await addNote(); return; }
    if (act === 'demo-media') { await demoMedia(); return; }
    if (act === 'clear-media') { await clearMedia(); return; }
    if (act === 'select-ev') { selectEvidence(el.getAttribute('data-id') || '', false); return; }
    if (act === 'open-media') { selectEvidence(el.getAttribute('data-ev') || '', true); return; }
    if (act === 'open-media-cite') { openMediaCitation(el.getAttribute('data-ev') || '', el.getAttribute('data-loc') || ''); return; }
    if (act === 'decide-media') { await decideMedia(el.getAttribute('data-claim') || '', el.getAttribute('data-status') || ''); return; }
    if (act === 'ask') {
      const input = $('#askInput');
      await askQuestion(input ? input.value : '');
      return;
    }
    if (act === 'ask-chip') {
      const q = el.getAttribute('data-q') || '';
      const input = $('#askInput');
      if (input) input.value = q;
      await askQuestion(q);
      return;
    }
    if (act === 'refresh-brief') { await refreshBrief(); return; }
  }

  // ------------------------------------------------------------- listeners
  function bind() {
    document.addEventListener('click', (e) => {
      const el = e.target.closest('[data-act]');
      if (!el) return;
      const act = el.getAttribute('data-act');
      // Clicking the choose button inside the dropzone must not open the picker twice.
      if (act === 'pick-files') e.stopPropagation();
      handleAction(el, e).catch((err) => toast(err.message || String(err), true));
    });

    document.addEventListener('input', (e) => {
      const t = e.target;
      if (!t) return;
      if (t.classList && t.classList.contains('approver-input')) {
        storeApprover(t.value);
        return;
      }
      if (t.id === 'evidenceSearch') {
        state.query = t.value || '';
        paintEvidenceList();
        paintEvidenceDetail();
        paintLabLinks();
        paintLabRanking();
        return;
      }
      if (t.id === 'manifestFilter') {
        const q = (t.value || '').trim().toLowerCase();
        $$('.manifest-row[data-file]').forEach((row) => {
          const hay = row.getAttribute('data-file') || '';
          row.classList.toggle('hidden', !!q && !hay.includes(q));
        });
      }
    });

    document.addEventListener('change', (e) => {
      const t = e.target;
      if (t && t.id === 'fileInput') {
        uploadFiles(t.files);
        t.value = '';
      }
    });

    document.addEventListener('keydown', (e) => {
      const t = e.target;
      if (e.key === 'Escape' && state.modalCitation) { state.modalCitation = null; renderModal(); return; }
      if (!t) return;
      if (e.key === 'Enter' && t.id === 'askInput') { e.preventDefault(); askQuestion(t.value); return; }
      if (e.key === 'Enter' && t.id === 'noteInput') { e.preventDefault(); addNote(); return; }
      if ((e.key === 'Enter' || e.key === ' ') && t.id === 'dropzone') { e.preventDefault(); const inp = $('#fileInput'); if (inp) inp.click(); }
    });

    ['dragenter', 'dragover'].forEach((evt) => {
      document.addEventListener(evt, (e) => {
        const dz = e.target && e.target.closest ? e.target.closest('#dropzone') : null;
        if (!dz) return;
        e.preventDefault();
        dz.classList.add('dragging');
      });
    });
    ['dragleave', 'drop'].forEach((evt) => {
      document.addEventListener(evt, (e) => {
        const dz = e.target && e.target.closest ? e.target.closest('#dropzone') : null;
        if (!dz) return;
        e.preventDefault();
        dz.classList.remove('dragging');
      });
    });
    document.addEventListener('drop', (e) => {
      const dz = e.target && e.target.closest ? e.target.closest('#dropzone') : null;
      if (!dz) return;
      e.preventDefault();
      const files = e.dataTransfer && e.dataTransfer.files;
      if (files && files.length) uploadFiles(files);
    });
    window.addEventListener('dragover', (e) => e.preventDefault());
    window.addEventListener('drop', (e) => e.preventDefault());
    window.addEventListener('hashchange', () => {
      const t = tabFromHash();
      if (t !== state.tab) { state.tab = t; renderAll(false); }
    });

    const resetBtn = $('#resetBtn');
    if (resetBtn) resetBtn.addEventListener('click', resetCore);
  }

  document.addEventListener('DOMContentLoaded', () => {
    state.tab = tabFromHash();
    bind();
    loadAll();
  });
})();
