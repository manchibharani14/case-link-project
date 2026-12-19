/* Evidence Lab front end. No build step, no external JS libraries. */
(function () {
  'use strict';

  const $ = (sel, root) => (root || document).querySelector(sel);
  const state = {
    snap: null,
    selected: null,
    query: '',
    askPending: false,
    busy: false,
  };

  const KIND_LABEL = {
    image: 'Image', audio: 'Audio', video: 'Video', document: 'PDF', text: 'Text',
  };
  const KIND_ICON = {
    image: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="3" y="4" width="18" height="16"/><circle cx="8.5" cy="9.5" r="1.6"/><path d="m3 17 5-5 4 4 3-3 6 6"/></svg>',
    audio: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M4 10v4m4-8v12m4-15v18m4-12v6m4-9v12"/></svg>',
    video: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="3" y="5" width="13" height="14"/><path d="m16 10 5-3v10l-5-3z"/></svg>',
    document: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M9 12h6M9 16h6"/></svg>',
    text: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M5 6h14M5 10h14M5 14h9M5 18h11"/></svg>',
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
  function fmtTime(iso) {
    if (!iso) return '';
    const d = new Date(iso);
    if (isNaN(d.getTime())) return String(iso);
    const p = (x) => String(x).padStart(2, '0');
    return `${p(d.getDate())}-${p(d.getMonth() + 1)} ${p(d.getHours())}:${p(d.getMinutes())}`;
  }
  function shortHash(h, n) {
    h = String(h || '');
    n = n || 12;
    return h.length > n ? h.slice(0, n) + '…' : h;
  }
  function highlight(text, query) {
    const source = String(text == null ? '' : text);
    const q = (query || '').trim();
    if (!q) return esc(source);
    const re = new RegExp(q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'ig');
    let out = '';
    let last = 0;
    let m;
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
    toast._t = setTimeout(() => { el.classList.remove('show'); }, isErr ? 5200 : 3600);
  }

  async function api(path, opts) {
    opts = opts || {};
    const init = { method: opts.method || 'GET', headers: { 'Content-Type': 'application/json' } };
    if (opts.body !== undefined) init.body = JSON.stringify(opts.body);
    let res;
    try {
      res = await fetch(path, init);
    } catch (err) {
      throw new Error('Cannot reach the Evidence Lab server. Is it still running?');
    }
    let data = null;
    try { data = await res.json(); } catch (err) { throw new Error('The server sent an unreadable response.'); }
    if (!res.ok) throw new Error((data && data.error) || ('Request failed with status ' + res.status));
    return data;
  }

  // ------------------------------------------------------------- state flow
  function applySnap(snap, selectId) {
    state.snap = snap;
    const evs = snap.evidence || [];
    if (selectId && evs.some((e) => e.id === selectId)) state.selected = selectId;
    if (!state.selected || !evs.some((e) => e.id === state.selected)) {
      state.selected = evs.length ? evs[0].id : null;
    }
    renderAll();
  }

  async function loadState() {
    try {
      const snap = await api('/api/multimodal/state');
      applySnap(snap);
    } catch (err) {
      toast(err.message, true);
    }
  }

  function evidenceById(id) {
    if (!state.snap) return null;
    return (state.snap.evidence || []).find((e) => e.id === id) || null;
  }

  function matchesQuery(ev, q) {
    if (!q) return true;
    const hay = [
      ev.id, ev.name, ev.summary, ev.note, ev.text || '',
      ...(ev.identifiers || []).map((i) => `${i.display || ''} ${i.value || ''} ${i.quote || ''} ${i.typeLabel || ''}`),
      ...(ev.segments || []).map((s) => s.text || ''),
      ...(ev.claims || []).map((c) => `${c.text || ''} ${c.quote || ''}`),
    ].join('\n').toLowerCase();
    return q.toLowerCase().split(/\s+/).filter(Boolean).every((part) => hay.includes(part));
  }
  function queryHits(ev, q) {
    if (!q) return 0;
    const terms = q.toLowerCase().split(/\s+/).filter(Boolean);
    let hits = 0;
    const chunks = [ev.name, ev.summary, ...(ev.segments || []).map((s) => s.text || '')];
    for (const chunk of chunks) {
      const low = String(chunk || '').toLowerCase();
      for (const t of terms) if (low.includes(t)) hits++;
    }
    return hits;
  }

  // ---------------------------------------------------------------- render
  function renderAll() {
    if (!state.snap) return;
    const detail = $('#detailPane');
    const scroll = detail ? detail.scrollTop : 0;
    renderHeader();
    renderStats();
    renderBrief();
    renderAsk();
    renderEvidenceList();
    renderDetail();
    renderLinks();
    renderRanking();
    renderCustody();
    const d2 = $('#detailPane');
    if (d2) d2.scrollTop = scroll;
  }

  function renderHeader() {
    const snap = state.snap;
    const ai = snap.ai || {};
    const pill = $('#aiPill');
    if (pill) {
      pill.textContent = ai.enabled ? ('AI LIVE · ' + String(ai.provider || 'AI').toUpperCase()) : 'OFFLINE RULES';
      pill.className = 'pill ' + (ai.enabled ? 'solid' : 'outline');
      pill.title = ai.enabled ? `Model: ${ai.model}` : (ai.reason || '');
    }
    const notice = $('#aiNotice');
    if (notice) {
      if (ai.enabled) {
        notice.className = 'notice ai';
        notice.innerHTML = `<strong>AI is live (${esc(ai.model || ai.provider)}).</strong> Images and documents get OCR / vision reading, audio and video get transcription, and each file gets cited draft claims. Review every quote before you approve.`;
      } else {
        notice.className = 'notice';
        const err = snap.lastAiError ? `<br><strong>Last AI error:</strong> ${esc(snap.lastAiError)}` : '';
        notice.innerHTML = `<strong>Offline rules are active.</strong> ${esc(ai.reason || 'Set OPENROUTER_API_KEY to turn on AI.')}${err}`;
      }
    }
  }

  function renderStats() {
    const s = (state.snap && state.snap.summary) || {};
    const custody = (state.snap && state.snap.custody) || {};
    const cells = [
      [s.evidence || 0, 'Evidence files', `${s.analyzed || 0} read · ${s.needsAi || 0} need AI key`],
      [s.identifiers || 0, 'Usable identifiers', `${s.ignored || 0} helpline / official / own ignored`],
      [s.networkLinks || 0, 'Links to known networks', `${s.networks || 0} synthetic network${s.networks === 1 ? '' : 's'} matched`],
      [s.crossModalLinks || 0, 'Cross-media links', 'Same ID in two media files'],
      [s.claims || 0, 'AI draft claims', `${s.approvedClaims || 0} approved · ${s.rejectedClaims || 0} rejected`],
      [(custody.entries || []).length, 'Custody log entries', 'Append-only hash chain'],
    ];
    const el = $('#stats');
    if (!el) return;
    el.innerHTML = cells.map((c) => (
      `<div class="stat"><div class="stat-num">${esc(c[0])}</div><div class="stat-label">${esc(c[1])}</div><div class="stat-sub">${esc(c[2])}</div></div>`
    )).join('');
  }

  function citeHtml(c, mode) {
    return `<button class="cite" type="button" data-act="open-cite" data-ev="${esc(c.evidenceId)}" data-loc="${esc(c.location || '')}" data-mode="${esc(mode || '')}">
      <span class="cite-head"><b>${esc(c.evidenceId)}</b>${esc(c.evidenceName ? ' · ' + c.evidenceName : '')}${c.location ? ' · ' + esc(c.location) : ''}</span>
      <span class="cite-quote">“${esc(c.quote || '')}”</span>
    </button>`;
  }

  function renderBrief() {
    const snap = state.snap;
    const brief = snap.caseBrief;
    const pill = $('#briefModePill');
    const box = $('#caseBrief');
    if (!box) return;
    if (pill) {
      const isAi = brief && brief.mode === 'ai';
      pill.textContent = isAi ? 'AI BRIEF' : 'OFFLINE BRIEF';
      pill.className = 'pill inline-pill ' + (isAi ? 'solid' : 'outline');
    }
    if (!brief || !(snap.evidence || []).length) {
      box.innerHTML = `<div class="empty-small">No case brief yet. Load the demo bundle or add evidence, then the lab summarises all files here. Every AI citation is checked against the source text before it is shown.</div>`;
      return;
    }
    const actions = (brief.actions || []).map((a, i) => (
      `<div class="brief-action"><span class="num">${String(i + 1).padStart(2, '0')}</span><span>${esc(a)}</span></div>`
    )).join('');
    const cites = (brief.citations || []).map((c) => citeHtml(c, 'brief')).join('');
    box.innerHTML = `
      <p class="brief-text">${esc(brief.text || '')}</p>
      ${brief.warning ? `<div class="ask-warning">${esc(brief.warning)}</div>` : ''}
      ${actions ? `<div class="brief-actions">${actions}</div>` : ''}
      ${cites ? `<div class="cite-list">${cites}</div>` : ''}
      <div class="mono-small" style="margin-top:10px">${brief.mode === 'ai' ? 'Written by AI from the loaded evidence. Check each citation.' : 'Written by offline rules. Connect OPENROUTER_API_KEY for an AI brief.'}${snap.lastBriefAt ? ' · ' + esc(fmtTime(snap.lastBriefAt)) : ''}</div>`;
  }

  function renderAsk() {
    const box = $('#askResult');
    const pill = $('#askModePill');
    if (!box) return;
    if (state.askPending) {
      box.innerHTML = `<div class="empty-small">Reading all evidence and checking citations…</div>`;
      return;
    }
    const ask = state.snap.lastAsk;
    if (!ask) {
      if (pill) { pill.textContent = (state.snap.ai && state.snap.ai.enabled) ? 'AI ANSWER' : 'OFFLINE SEARCH'; pill.className = 'pill outline'; }
      box.innerHTML = `<div class="empty-small">No question asked yet. The answer will appear here with clickable citations.</div>`;
      return;
    }
    const isAi = ask.mode === 'ai';
    if (pill) { pill.textContent = isAi ? 'AI ANSWER' : 'OFFLINE SEARCH'; pill.className = 'pill ' + (isAi ? 'solid' : 'outline'); }
    const cites = (ask.citations || []).map((c) => citeHtml(c, 'ask')).join('');
    box.innerHTML = `
      <div class="ask-meta">
        <span class="pill outline">${isAi ? 'AI ANSWER' : 'OFFLINE SEARCH'}</span>
        <span class="mono-small">Q: ${esc(ask.question || '')}</span>
      </div>
      <p class="answer ${isAi ? 'ai' : ''}">${esc(ask.answer || '')}</p>
      ${ask.warning ? `<div class="ask-warning">${esc(ask.warning)}</div>` : ''}
      ${cites ? `<div class="cite-list">${cites}</div>` : (ask.mode !== 'ai' && (state.snap.evidence || []).length ? `<div class="mono-small">Tip: search an exact ID, file name or word. Offline mode is keyword search.</div>` : '')}`;
  }

  function evidenceCard(ev) {
    const active = ev.id === state.selected ? ' active' : '';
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

  function renderEvidenceList() {
    const evs = state.snap.evidence || [];
    const q = state.query.trim();
    const shown = evs.filter((ev) => matchesQuery(ev, q));
    const list = $('#evidenceList');
    const empty = $('#evidenceEmpty');
    const count = $('#evCount');
    if (count) count.textContent = evs.length ? `${shown.length} of ${evs.length}` : '';
    const meta = $('#searchMeta');
    if (meta) meta.textContent = q ? `${shown.length} match${shown.length === 1 ? '' : 'es'}` : '';
    if (!evs.length) {
      if (list) list.innerHTML = '';
      if (empty) empty.classList.remove('hidden');
      return;
    }
    if (empty) empty.classList.add('hidden');
    if (list) {
      list.innerHTML = shown.length
        ? shown.map(evidenceCard).join('')
        : `<div class="empty-small">No evidence matches “${esc(q)}”. Clear the search or try an identifier.</div>`;
    }
  }

  function claimHtml(ev, c) {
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
        ${status !== 'approved' ? `<button class="btn solid small" type="button" data-act="decide" data-claim="${esc(c.id)}" data-status="approved">${status === 'rejected' ? 'APPROVE INSTEAD' : 'APPROVE'}</button>` : ''}
        ${status !== 'rejected' ? `<button class="btn ghost small" type="button" data-act="decide" data-claim="${esc(c.id)}" data-status="rejected">${status === 'approved' ? 'REJECT INSTEAD' : 'REJECT'}</button>` : ''}
      </div>
    </div>`;
  }

  function segmentsHtml(ev) {
    const segs = ev.segments || [];
    if (!segs.length) {
      return `<div class="empty-small">${ev.status === 'needs_ai' ? 'No text yet. Connect OPENROUTER_API_KEY so the AI can read this media.' : 'No readable text or transcript.'}</div>`;
    }
    return `<div class="seg-list">${segs.map((s) => (
      `<div class="seg" data-seg-label="${esc(s.label || '')}">
        <div class="seg-label">${esc(s.label || 'Segment')}</div>
        <div>
          ${s.speaker ? `<span class="seg-speaker">${esc(s.speaker)}</span>` : ''}
          <div class="seg-text">${highlight(s.text || '', state.query)}</div>
        </div>
      </div>`
    )).join('')}</div>`;
  }

  function identifiersHtml(ev) {
    const ids = ev.identifiers || [];
    if (!ids.length) return `<div class="empty-small">No usable identifiers found in this file yet.</div>`;
    return `<div class="id-table">
      <div class="id-row head"><div>Type</div><div>Value</div><div>Quote &amp; location</div></div>
      ${ids.map((i) => (
        `<div class="id-row">
          <div><span class="pill soft">${esc(i.typeLabel || i.type)}</span></div>
          <div class="id-val">${highlight(i.display || i.value || '', state.query)}
            <small>${i.origin === 'ai' ? 'FOUND BY AI' : i.alsoAi ? 'RULES + AI' : 'FOUND BY RULES'}${i.alsoAi && i.origin !== 'ai' ? '' : ''}</small>
          </div>
          <div class="id-quote">“${highlight(i.quote || '', state.query)}”<small>${esc(i.location || '')}</small></div>
        </div>`
      )).join('')}
    </div>`;
  }

  function renderDetail() {
    const pane = $('#detailPane');
    if (!pane) return;
    const ev = evidenceById(state.selected);
    if (!ev) {
      pane.innerHTML = `<div class="empty-small">Select an evidence card to inspect its content.</div>`;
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
      media = `<div class="media-box"><iframe src="${esc(ev.url)}" title="PDF preview of ${esc(ev.name)}"></iframe>
        <div class="file-bar"><span class="mono-small">PDF preview · ${esc(fmtBytes(ev.size))}</span><a href="${esc(ev.url)}" target="_blank" rel="noopener">OPEN IN NEW TAB →</a></div></div>`;
    }
    let claimsHtml;
    if ((ev.claims || []).length) {
      claimsHtml = ev.claims.map((c) => claimHtml(ev, c)).join('');
    } else if (ev.status === 'needs_ai') {
      claimsHtml = `<div class="claim-empty">No AI draft claims yet. This ${esc(ev.kind)} file needs <b>OPENROUTER_API_KEY</b> for OCR, transcription and claims. The file is already hashed and stored.</div>`;
    } else if (ev.analysisMode === 'demo-rules') {
      claimsHtml = `<div class="claim-empty">Offline rules read the bundled OCR / transcript text and found identifiers. Connect <b>OPENROUTER_API_KEY</b> to get AI draft claims and a written summary.</div>`;
    } else if (ev.analysisMode === 'rules') {
      claimsHtml = `<div class="claim-empty">Offline rules do not write claims. The extracted identifiers and links below come from this file. Connect <b>OPENROUTER_API_KEY</b> to let the AI draft cited claims from it.</div>`;
    } else {
      claimsHtml = `<div class="claim-empty">The AI found no claim with a direct supporting quote in this file.</div>`;
    }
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
      <div class="hash-box">
        <span class="mono-label">SHA-256 OF WHOLE FILE</span>
        <div class="hash">${esc(ev.sha256 || '')}</div>
      </div>
      <p class="detail-summary">${highlight(ev.summary || '', state.query)}</p>
      ${ev.note ? `<p class="detail-note">${esc(ev.note)}</p>` : ''}
      ${ev.aiError ? `<div class="ai-error">AI CALL FAILED · ${esc(ev.aiError)}</div>` : ''}

      <div class="detail-section">
        <div class="section-head"><h3>AI draft claims · human gate</h3><span class="hint">${ev.claims && ev.claims.length ? 'Approve or reject with your name above' : 'No draft claims'}</span></div>
        ${claimsHtml}
      </div>

      <div class="detail-section">
        <div class="section-head"><h3>${esc(segTitle)}</h3><span class="hint">${(ev.segments || []).length} segment${(ev.segments || []).length === 1 ? '' : 's'}</span></div>
        ${segmentsHtml(ev)}
      </div>

      <div class="detail-section">
        <div class="section-head"><h3>Identifiers &amp; context</h3><span class="hint">${(ev.identifiers || []).length} found · rules and AI</span></div>
        ${identifiersHtml(ev)}
        ${ignored.length ? `<details class="ignored-box"><summary>${ignored.length} ignored mention${ignored.length === 1 ? '' : 's'} (helpline, official portal, victim's own number)</summary><ul>${ignored.map((i) => `<li>${esc(i.typeLabel || i.type)} · ${esc(i.display || i.value)} — ${esc(i.reason || 'Ignored')} <span class="mono-small">(${esc(i.location || '')})</span></li>`).join('')}</ul></details>` : ''}
      </div>

      ${flags.length ? `<div class="detail-section"><div class="section-head"><h3>AI risk flags</h3><span class="hint">Leads only · not proof</span></div><div class="flag-list">${flags.map((f) => `<div class="flag"><b>${esc(f.label)}</b><p>${esc(f.detail)}</p>${f.quote ? `<div class="claim-quote" style="margin-top:6px">“${esc(f.quote)}”</div>` : ''}</div>`).join('')}</div></div>` : ''}

      ${follow.length ? `<div class="detail-section"><div class="section-head"><h3>Suggested follow-up questions</h3><span class="hint">From AI</span></div><ul class="ignored-box" style="margin:0;padding-left:18px">${follow.map((q) => `<li style="margin-bottom:4px">${esc(q)}</li>`).join('')}</ul></div>` : ''}
    `;
  }

  function renderLinks() {
    const box = $('#linkList');
    const count = $('#linkCount');
    const links = state.snap.links || [];
    if (count) count.textContent = links.length ? String(links.length) : '';
    if (!box) return;
    if (!links.length) {
      box.innerHTML = `<div class="empty-small">No links yet. Load the demo bundle or add evidence with a phone, UPI ID, account, wallet, site or IP.</div>`;
      return;
    }
    box.innerHTML = links.map((l) => {
      const isNet = l.kind === 'evidence_to_network';
      const conf = Math.round((Number(l.confidence) || 0) * 100);
      const tags = [];
      if (isNet) tags.push(`<span class="pill solid">${esc(l.networkId)} · ${esc(l.networkName || '')}</span>`);
      tags.push(`<span class="pill outline">${esc(l.identifierLabel || l.identifierType || 'ID')}</span>`);
      tags.push(`<span class="pill soft">${l.origin === 'ai' ? 'AI FOUND · LEAD' : 'RULES MATCH'}</span>`);
      const files = isNet
        ? `${l.complaintIds ? l.complaintIds.length : 0} complaints in ${l.networkId}`
        : `${l.evidenceName} + ${l.otherEvidenceName}`;
      return `<button class="link-card" type="button" data-act="select-ev" data-id="${esc(l.evidenceId)}">
        <div class="link-top">${tags.join('')}</div>
        <div class="link-id">${highlight(l.display || l.identifier || '', state.query)}</div>
        <p class="link-reason">${esc(l.basis || '')} · confidence ${conf}%</p>
        ${l.quote ? `<div class="link-quote">${esc(l.evidenceName || '')} · ${esc(l.location || '')}: “${highlight(l.quote, state.query)}”</div>` : ''}
        <div class="link-files">${esc(files)}</div>
      </button>`;
    }).join('');
  }

  function renderRanking() {
    const box = $('#rankList');
    const rows = state.snap.ranking || [];
    if (!box) return;
    if (!rows.length) {
      box.innerHTML = `<div class="empty-small">The ranking appears after evidence with identifiers is loaded.</div>`;
      return;
    }
    box.innerHTML = rows.map((r, idx) => (
      `<button class="rank-item" type="button" data-act="select-ev" data-id="${esc((r.evidenceIds || [])[0] || '')}">
        <div class="rank-no">${String(idx + 1).padStart(2, '0')}</div>
        <div>
          <div class="rank-val">${highlight(r.display || r.value || '', state.query)}</div>
          <div class="rank-type">${esc(r.typeLabel || r.type)} · seen in ${r.evidenceCount || r.support || 0} file${(r.evidenceCount || r.support || 0) === 1 ? '' : 's'}</div>
          <ul class="rank-reasons">${(r.reasons || []).map((x) => `<li>${esc(x)}</li>`).join('')}</ul>
          <div class="rank-tags">
            ${(r.mediaTypes || []).map((m) => `<span class="rank-tag">${esc(KIND_LABEL[m] || m)}</span>`).join('')}
            ${(r.networkIds || []).map((n) => `<span class="rank-tag" style="border-color:#000;color:#000">${esc(n)}</span>`).join('')}
          </div>
        </div>
        <div class="rank-score"><b>${Math.round(Number(r.score) || 0)}</b><span>${esc(r.tier || '')}</span><div class="rank-bar"><i style="width:${Math.max(0, Math.min(100, Number(r.score) || 0))}%"></i></div></div>
      </button>`
    )).join('');
  }

  function renderCustody() {
    const custody = state.snap.custody || {};
    const report = custody.report;
    const entries = (custody.entries || []).slice().reverse();
    const reportBox = $('#custodyReport');
    if (reportBox) {
      if (!report) {
        reportBox.innerHTML = `<div class="report-box">Not checked yet. Press <b style="display:inline;font-family:var(--mono);font-size:10px">VERIFY CUSTODY</b> to re-hash every stored file and walk the log hash chain.</div>`;
      } else {
        const issues = report.issues || [];
        reportBox.innerHTML = `<div class="report-box ${report.ok ? 'ok' : 'bad'}">
          <b>${report.ok ? 'Custody verified' : 'Custody check failed'}</b>
          ${esc(report.filesChecked || 0)} evidence files re-hashed · ${esc(report.entriesChecked || 0)} log entries checked · ${issues.length} issue${issues.length === 1 ? '' : 's'} · ${esc(fmtTime(report.checkedAt))}
          ${issues.length ? `<ul>${issues.map((i) => `<li>${esc(i)}</li>`).join('')}</ul>` : ''}
        </div>`;
      }
    }
    const log = $('#custodyLog');
    if (log) {
      log.innerHTML = entries.length ? entries.map((e) => (
        `<div class="log-row">
          <div class="log-seq">${esc(e.seq)}</div>
          <div class="log-action">${esc(e.action)}<br>by ${esc(e.actor)}</div>
          <div class="log-detail">${esc(e.detail)}<small>hash ${esc(shortHash(e.hash, 18))} · prev ${esc(shortHash(e.prevHash, 12))}</small></div>
          <div class="log-time">${esc(fmtTime(e.at))}</div>
        </div>`
      )).join('') : `<div class="empty-small" style="padding:12px 4px">No log entries yet.</div>`;
    }
  }

  // -------------------------------------------------------------- actions
  async function loadDemo() {
    if (state.busy) return;
    state.busy = true;
    const btn = $('#demoBtn');
    if (btn) btn.disabled = true;
    try {
      const data = await api('/api/multimodal/demo', { method: 'POST', body: {} });
      applySnap(data.state);
      toast(data.added ? `Loaded ${data.added} synthetic demo files (image, audio, PDF, text).` : 'Demo files are already loaded.');
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
      if (btn) btn.disabled = false;
    }
  }

  async function resetLab() {
    if (state.busy) return;
    if (!window.confirm('Clear all evidence, claims, decisions and links from the lab?')) return;
    state.busy = true;
    try {
      const data = await api('/api/multimodal/reset', { method: 'POST', body: {} });
      state.selected = null;
      applySnap(data.state);
      toast('Evidence Lab cleared.');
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
    const prog = $('#uploadProgress');
    const label = $('#uploadLabel');
    const bar = $('#uploadBar');
    if (prog) prog.classList.remove('hidden');
    let okCount = 0;
    let lastId = null;
    try {
      for (let i = 0; i < files.length; i++) {
        const file = files[i];
        if (file.size > 24 * 1024 * 1024) {
          toast(`${file.name} is larger than 24 MB and was skipped.`, true);
          continue;
        }
        if (label) label.textContent = `${i + 1}/${files.length} · Reading and analysing ${file.name}…`;
        if (bar) bar.style.width = Math.round((i / files.length) * 100) + '%';
        try {
          const dataUrl = await readFileAsDataURL(file);
          const data = await api('/api/multimodal/evidence', {
            method: 'POST',
            body: { name: file.name, mime: file.type || '', dataBase64: dataUrl },
          });
          lastId = data.evidence && data.evidence.id;
          applySnap(data.state, lastId);
          okCount++;
        } catch (err) {
          toast(`${file.name}: ${err.message}`, true);
        }
        if (bar) bar.style.width = Math.round(((i + 1) / files.length) * 100) + '%';
      }
      if (okCount) toast(`Added ${okCount} evidence file${okCount === 1 ? '' : 's'}. ${state.snap.ai && state.snap.ai.enabled ? 'AI analysis complete.' : 'Offline rules applied.'}`);
    } finally {
      state.busy = false;
      setTimeout(() => { if (prog) prog.classList.add('hidden'); }, 450);
      const input = $('#fileInput');
      if (input) input.value = '';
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
      const data = await api('/api/multimodal/evidence', {
        method: 'POST',
        body: { name: `note_${stamp}.txt`, mime: 'text/plain', text },
      });
      if (input) input.value = '';
      applySnap(data.state, data.evidence && data.evidence.id);
      toast('Text note added' + (state.snap.ai && state.snap.ai.enabled ? ' and read by AI.' : '.'));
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
    renderAsk();
    const btn = $('#askBtn');
    if (btn) btn.disabled = true;
    try {
      const data = await api('/api/multimodal/ask', { method: 'POST', body: { question: q } });
      state.askPending = false;
      applySnap(data.state);
    } catch (err) {
      state.askPending = false;
      renderAsk();
      toast(err.message, true);
    } finally {
      if (btn) btn.disabled = false;
    }
  }

  async function decideClaim(claimId, status) {
    const input = $('#approver');
    const name = input ? input.value.trim() : '';
    if (!name) {
      toast('Enter the investigator name first. Approvals need a named person.', true);
      if (input) { input.focus(); input.scrollIntoView({ behavior: 'smooth', block: 'center' }); }
      return;
    }
    if (state.busy) return;
    state.busy = true;
    try {
      const data = await api('/api/multimodal/decision', { method: 'POST', body: { claimId, status, approver: name } });
      applySnap(data.state);
      toast(`Claim ${claimId} ${status}.`);
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }

  async function verifyCustody() {
    if (state.busy) return;
    state.busy = true;
    const btns = [$('#verifyBtn'), $('#verifyTopBtn')].filter(Boolean);
    btns.forEach((b) => { b.disabled = true; });
    try {
      const data = await api('/api/multimodal/custody/verify', { method: 'POST', body: {} });
      applySnap(data.state);
      const r = data.report || {};
      toast(r.ok ? `Custody verified: ${r.filesChecked} files and ${r.entriesChecked} log entries match.` : `Custody check failed: ${(r.issues || [])[0] || 'see issues'}`, !r.ok);
      const box = $('#custodyReport');
      if (box && box.scrollIntoView) box.scrollIntoView({ behavior: 'smooth', block: 'center' });
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
      btns.forEach((b) => { b.disabled = false; });
    }
  }

  async function exportCase() {
    if (state.busy) return;
    if (!state.snap || !(state.snap.evidence || []).length) { toast('Add evidence before exporting.', true); return; }
    state.busy = true;
    const input = $('#approver');
    const by = input ? input.value.trim() : '';
    try {
      const data = await api('/api/multimodal/export?by=' + encodeURIComponent(by));
      const json = JSON.stringify(data, null, 2);
      const filename = `case_link_multimodal_${new Date().toISOString().slice(0, 10)}.json`;
      const blob = new Blob([json], { type: 'application/json' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = filename;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      setTimeout(() => URL.revokeObjectURL(url), 1500);
      toast(`Exported ${filename} with file hashes, AI analyses, links, decisions and custody log.`);
      const fresh = await api('/api/multimodal/state');
      applySnap(fresh);
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
    }
  }

  async function refreshBrief() {
    if (state.busy) return;
    if (!state.snap || !(state.snap.evidence || []).length) { toast('Add evidence before building a brief.', true); return; }
    state.busy = true;
    const btn = $('#briefBtn');
    if (btn) { btn.disabled = true; btn.textContent = 'BUILDING…'; }
    try {
      const data = await api('/api/multimodal/brief', { method: 'POST', body: {} });
      applySnap(data.state);
      toast(data.state.caseBrief && data.state.caseBrief.mode === 'ai' ? 'AI case brief refreshed.' : 'Offline case brief refreshed.');
    } catch (err) {
      toast(err.message, true);
    } finally {
      state.busy = false;
      if (btn) { btn.disabled = false; btn.textContent = 'REFRESH BRIEF'; }
    }
  }

  function openCitation(evId, loc) {
    if (!evidenceById(evId)) return;
    state.selected = evId;
    renderAll();
    const detail = $('#detailPane');
    if (detail) {
      setTimeout(() => {
        const target = loc ? Array.from(detail.querySelectorAll('[data-seg-label]')).find((el) => {
          const l = (el.getAttribute('data-seg-label') || '').toLowerCase();
          const want = String(loc).toLowerCase();
          return l === want || want.startsWith(l) || l.startsWith(want) || want.includes(l);
        }) : null;
        if (target) {
          target.scrollIntoView({ behavior: 'smooth', block: 'center' });
          target.classList.add('flash');
          setTimeout(() => target.classList.remove('flash'), 2200);
        } else if (window.innerWidth < 1080) {
          detail.scrollIntoView({ behavior: 'smooth', block: 'start' });
        }
      }, 30);
    }
  }

  // --------------------------------------------------------------- listeners
  function bind() {
    const approver = $('#approver');
    if (approver) {
      try { approver.value = window.localStorage.getItem('caseLinkApprover') || ''; } catch (e) { /* ignore */ }
      approver.addEventListener('input', () => {
        try { window.localStorage.setItem('caseLinkApprover', approver.value); } catch (e) { /* ignore */ }
      });
    }

    $('#demoBtn')?.addEventListener('click', loadDemo);
    $('#resetBtn')?.addEventListener('click', resetLab);
    $('#exportBtn')?.addEventListener('click', exportCase);
    $('#verifyBtn')?.addEventListener('click', verifyCustody);
    $('#verifyTopBtn')?.addEventListener('click', verifyCustody);
    $('#briefBtn')?.addEventListener('click', refreshBrief);
    $('#addNoteBtn')?.addEventListener('click', addNote);
    $('#askBtn')?.addEventListener('click', () => {
      const input = $('#askInput');
      askQuestion(input ? input.value : '');
    });
    $('#askInput')?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') { e.preventDefault(); askQuestion(e.target.value); }
    });
    $('#noteInput')?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') { e.preventDefault(); addNote(); }
    });
    $('#searchInput')?.addEventListener('input', (e) => {
      state.query = e.target.value || '';
      renderEvidenceList();
      renderDetail();
    });
    $('#searchInput')?.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') { e.target.value = ''; state.query = ''; renderEvidenceList(); renderDetail(); }
    });

    $('#askChips')?.addEventListener('click', (e) => {
      const chip = e.target.closest('[data-q]');
      if (!chip) return;
      const input = $('#askInput');
      if (input) input.value = chip.getAttribute('data-q') || '';
      askQuestion(chip.getAttribute('data-q') || '');
    });

    // File picker and drag/drop.
    const dropzone = $('#dropzone');
    const input = $('#fileInput');
    $('#pickBtn')?.addEventListener('click', (e) => { e.stopPropagation(); input?.click(); });
    dropzone?.addEventListener('click', () => input?.click());
    dropzone?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); input?.click(); }
    });
    input?.addEventListener('change', () => uploadFiles(input.files));
    ['dragenter', 'dragover'].forEach((evt) => {
      dropzone?.addEventListener(evt, (e) => { e.preventDefault(); e.stopPropagation(); dropzone.classList.add('dragging'); });
    });
    ['dragleave', 'drop'].forEach((evt) => {
      dropzone?.addEventListener(evt, (e) => { e.preventDefault(); e.stopPropagation(); dropzone.classList.remove('dragging'); });
    });
    dropzone?.addEventListener('drop', (e) => {
      const files = e.dataTransfer && e.dataTransfer.files;
      if (files && files.length) uploadFiles(files);
    });
    window.addEventListener('dragover', (e) => e.preventDefault());
    window.addEventListener('drop', (e) => e.preventDefault());

    // Delegated actions inside rendered content.
    document.addEventListener('click', (e) => {
      const el = e.target.closest('[data-act]');
      if (!el) return;
      const act = el.getAttribute('data-act');
      if (act === 'demo') { loadDemo(); return; }
      if (act === 'select-ev') {
        const id = el.getAttribute('data-id');
        if (id && evidenceById(id)) {
          state.selected = id;
          renderAll();
          if (window.innerWidth < 1080) {
            const pane = $('#detailPane');
            if (pane) pane.scrollIntoView({ behavior: 'smooth', block: 'start' });
          }
        }
        return;
      }
      if (act === 'decide') {
        decideClaim(el.getAttribute('data-claim') || '', el.getAttribute('data-status') || '');
        return;
      }
      if (act === 'open-cite') {
        openCitation(el.getAttribute('data-ev') || '', el.getAttribute('data-loc') || '');
      }
    });
  }

  document.addEventListener('DOMContentLoaded', () => {
    bind();
    loadState();
  });
})();
