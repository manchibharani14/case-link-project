"""Offline rules for the multimodal Evidence Lab.

These rules mirror the Dart core extractor and add media-aware scoring.
They never need a network connection or an API key.
"""
from __future__ import annotations

import io
import re
from typing import Any

try:
    import fitz  # PyMuPDF, used for PDF text extraction
except Exception:  # pragma: no cover - optional at runtime
    fitz = None

# Optional local OCR via Tesseract. Used when no AI key is set.
try:
    import pytesseract as _pytesseract
    from PIL import Image as _PILImage
    _TESSERACT_CMD = r"C:\Program Files\Tesseract-OCR\tesseract.exe"
    import os as _os
    if _os.path.exists(_TESSERACT_CMD):
        _pytesseract.pytesseract.tesseract_cmd = _TESSERACT_CMD
    _TESSERACT_AVAILABLE = True
except Exception:  # pragma: no cover - optional at runtime
    _pytesseract = None
    _PILImage = None
    _TESSERACT_AVAILABLE = False


# Shared identifiers of the 50 synthetic complaints in core/lib/src/synthetic.dart.
NETWORKS: dict[str, dict[str, Any]] = {
    "NET-A": {
        "name": "Investment app",
        "complaints": [f"C{i:02d}" for i in range(1, 19)],
        "identifiers": [
            ("phone", "9812345670"),
            ("phone", "9732145678"),
            ("upi", "wealthgain.help@ybl"),
            ("account", "50100234567891"),
            ("domain", "fastprofit-invest.xyz"),
            ("account", "88001122334455"),
            ("account", "62009988776655"),
            ("account", "77003344556677"),
        ],
    },
    "NET-B": {
        "name": "Digital arrest call",
        "complaints": [f"C{i:02d}" for i in range(19, 33)],
        "identifiers": [
            ("phone", "8765432109"),
            ("upi", "courier.clearance@paytm"),
            ("account", "30456789123456"),
            ("domain", "post-verify.in"),
            ("account", "55001234987654"),
        ],
    },
    "NET-C": {
        "name": "Task-job scam",
        "complaints": [f"C{i:02d}" for i in range(33, 45)],
        "identifiers": [
            ("phone", "7654321098"),
            ("upi", "taskearn.pay@okaxis"),
            ("account", "11223344556677"),
            ("wallet", "tqn9y2khesljw1chvwfmsemerdow5kcblse"),
            ("ip", "103.45.67.89"),
            ("account", "99008877665544"),
        ],
    },
    "UNLINKED": {
        "name": "Unlinked complaints and weak leads",
        "complaints": [f"C{i:02d}" for i in range(45, 51)],
        "identifiers": [
            ("upi", "quick.verify@fbl"),
            ("upi", "instantloan.desk@ybl"),
            ("upi", "bijli.urgent@paytm"),
            ("upi", "kyc.update.help@oksbi"),
            ("upi", "refund.buyer@ibl"),
            ("upi", "senior.savings@okicici"),
        ],
    },
}

_TYPE_LABEL = {
    "phone": "Phone",
    "upi": "UPI ID",
    "account": "Account",
    "domain": "Domain",
    "wallet": "Wallet",
    "ip": "IP address",
    "name": "Name",
    "amount": "Amount",
    "date": "Date",
    "txn": "Transaction ref",
    "other": "Other",
}

_MEDIA_STRENGTH = {
    "document": 0.95,
    "audio": 0.86,
    "image": 0.82,
    "video": 0.78,
    "text": 0.62,
}

_HELPLINE_NUMBERS = {"1930", "100", "112", "181", "1091", "1098", "1909", "155260", "14416"}
_OFFICIAL_SUFFIXES = (".gov.in", ".nic.in", ".gov")
_VICTIM_PHRASES = (
    "my number",
    "my mobile",
    "my registered",
    "my phone",
    "my contact",
    "my own number",
    "registered mobile",
    "registered number",
    "victim's number",
    "victim number",
    "own number",
    "mera number",
    "मेरा नंबर",
)

_DEVA = str.maketrans("०१२३४५६७८९", "0123456789")

_PHONE_RE = re.compile(r"(?<![0-9])(?:\+?91[\s\-]?|0)?([6-9][0-9]{4})[\s\-]?([0-9]{5})(?![0-9])")
_ACCOUNT_RE = re.compile(
    r"(?:a\s*/\s*c|account|acct|khata|खाता)\s*(?:no\.?|number|नंबर)?\s*[:\-]?\s*([0-9]{9,18})(?![0-9])",
    re.IGNORECASE,
)
_UPI_RE = re.compile(
    r"(?<![A-Za-z0-9._\-])([A-Za-z0-9][A-Za-z0-9._\-]{1,})@"
    r"(okaxis|okhdfcbank|okicici|oksbi|ybl|paytm|ibl|axl|upi|apl|jio|airtel|fbl|indus|yapl|kotak|"
    r"barodampay|hdfcbank|icici|sbi)(?![A-Za-z])",
    re.IGNORECASE,
)
_URL_RE = re.compile(
    r"(?:https?://[^\s,;)\]]+)|(?:\bwww\.[^\s,;)\]]+)|"
    r"(?:\b(?:[a-z0-9][a-z0-9\-]*\.)+(?:co\.in|gov\.in|nic\.in|org\.in|ac\.in|net\.in|res\.in|com|in|net|"
    r"org|xyz|top|live|club|online|site|shop|icu|vip|cc|win|bid|loan|store|tech|info|biz|pro|app|link)\b)",
    re.IGNORECASE,
)
_ETH_RE = re.compile(r"\b0x[a-fA-F0-9]{40}\b")
_BTC_RE = re.compile(r"\b(?:bc1[a-z0-9]{25,62}|[13][a-km-zA-HJ-NP-Z1-9]{25,34})\b")
_TRON_RE = re.compile(r"\bT[1-9A-HJ-NP-Za-km-z]{33}\b")
_IP_RE = re.compile(
    r"(?<![0-9.])(?:(?:25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\.){3}"
    r"(?:25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])(?![0-9]|\.[0-9])"
)
_AMOUNT_RE = re.compile(r"(?:Rs\.?|INR|₹)\s*([0-9][0-9,]*(?:\.[0-9]+)?)", re.IGNORECASE)
_UTR_RE = re.compile(r"\b(?:UTR|TXN|REF)[A-Z0-9\-]{4,}\b", re.IGNORECASE)


def normalize_digits(value: str) -> str:
    return value.translate(_DEVA)


def normalize_domain(raw: str) -> str:
    d = raw.strip().lower()
    d = re.sub(r"^https?://", "", d)
    d = re.sub(r"^www\.", "", d)
    d = re.split(r"[/?#]", d, maxsplit=1)[0]
    return d


def display_identifier(id_type: str, value: str) -> str:
    if id_type == "phone" and len(value) == 10:
        return f"+91 {value[:5]} {value[5:]}"
    return value


def _alnum(value: str) -> str:
    return re.sub(r"[^a-z0-9]", "", value.lower())


def _line_positions(text: str) -> list[tuple[int, str]]:
    return [(i + 1, line) for i, line in enumerate(text.splitlines())]


def extract_identifiers(text: str, location_prefix: str = "line") -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Return (usable, ignored) identifiers found by fixed rules."""
    usable: list[dict[str, Any]] = []
    ignored: list[dict[str, Any]] = []
    seen: set[tuple[str, str, str]] = set()

    def add(id_type: str, value: str, raw: str, line_no: int, quote: str,
            is_ignored: bool = False, reason: str | None = None) -> None:
        key = (id_type, value, quote.strip())
        if key in seen:
            return
        seen.add(key)
        item = {
            "type": id_type,
            "typeLabel": _TYPE_LABEL.get(id_type, id_type),
            "value": value,
            "display": display_identifier(id_type, value),
            "raw": raw,
            "quote": quote.strip(),
            "location": f"{location_prefix} {line_no}",
            "origin": "rules",
        }
        if is_ignored:
            item["reason"] = reason or "Ignored"
            ignored.append(item)
        else:
            usable.append(item)

    for line_no, raw_line in _line_positions(normalize_digits(text)):
        line = raw_line
        lower = line.lower()
        quote = raw_line.strip()
        if not quote:
            continue
        mentions_helpline = any(w in lower for w in ("helpline", "toll free", "toll-free", "tollfree"))
        is_victim_own = any(p in lower for p in _VICTIM_PHRASES)

        for m in _PHONE_RE.finditer(line):
            value = f"{m.group(1)}{m.group(2)}"
            if value in _HELPLINE_NUMBERS or mentions_helpline:
                add("phone", value, m.group(0), line_no, quote, True, "Helpline number")
            elif is_victim_own:
                add("phone", value, m.group(0), line_no, quote, True, "Victim's own number")
            else:
                add("phone", value, m.group(0).strip(), line_no, quote)

        for m in _ACCOUNT_RE.finditer(line):
            add("account", m.group(1), m.group(1), line_no, quote)

        for m in _UPI_RE.finditer(line):
            add("upi", m.group(0).lower(), m.group(0), line_no, quote)

        for m in _URL_RE.finditer(line):
            raw = m.group(0)
            if "@" in raw:
                continue
            value = normalize_domain(raw)
            if "." not in value:
                continue
            start, end = m.start(), m.end()
            if start > 0 and re.match(r"[A-Za-z0-9@._\-]", line[start - 1]):
                continue
            if end < len(line):
                nxt = line[end]
                if nxt == "@" or re.match(r"[A-Za-z0-9_\-]", nxt):
                    continue
                if nxt == "." and end + 1 < len(line) and re.match(r"[A-Za-z0-9]", line[end + 1]):
                    continue
            official = value.endswith(_OFFICIAL_SUFFIXES) or "official portal" in lower or "government website" in lower
            if official:
                add("domain", value, raw, line_no, quote, True, "Official portal")
            else:
                add("domain", value, raw, line_no, quote)

        for m in _ETH_RE.finditer(line):
            add("wallet", m.group(0).lower(), m.group(0), line_no, quote)
        for m in _BTC_RE.finditer(line):
            v = m.group(0)
            if _TRON_RE.fullmatch(v) and v.startswith("T"):
                continue
            add("wallet", v, v, line_no, quote)
        for m in _TRON_RE.finditer(line):
            v = m.group(0)
            add("wallet", v.lower(), v, line_no, quote)
        for m in _IP_RE.finditer(line):
            add("ip", m.group(0), m.group(0), line_no, quote)

    return usable, ignored


def extract_context_entities(text: str, location_prefix: str = "line") -> list[dict[str, Any]]:
    """Pull amounts and transaction references that add context, not links."""
    out: list[dict[str, Any]] = []
    seen: set[tuple[str, str]] = set()
    for line_no, raw_line in _line_positions(normalize_digits(text)):
        quote = raw_line.strip()
        for m in _UTR_RE.finditer(raw_line):
            value = m.group(0)
            if ("txn", value) in seen:
                continue
            seen.add(("txn", value))
            out.append({"type": "txn", "typeLabel": "Transaction ref", "value": value, "display": value,
                        "quote": quote, "location": f"{location_prefix} {line_no}", "origin": "rules"})
        for m in _AMOUNT_RE.finditer(raw_line):
            value = "Rs " + m.group(1)
            if ("amount", value) in seen:
                continue
            seen.add(("amount", value))
            out.append({"type": "amount", "typeLabel": "Amount", "value": value, "display": value,
                        "quote": quote, "location": f"{location_prefix} {line_no}", "origin": "rules"})
    return out[:12]


def guess_kind(name: str, mime: str) -> str:
    n = name.lower()
    m = (mime or "").lower()
    if m.startswith("image/") or n.endswith((".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp")):
        return "image"
    if m.startswith("audio/") or n.endswith((".wav", ".mp3", ".m4a", ".ogg", ".flac", ".aac")):
        return "audio"
    if m.startswith("video/") or n.endswith((".mp4", ".mov", ".webm", ".mkv", ".avi")):
        return "video"
    if m == "application/pdf" or n.endswith(".pdf"):
        return "document"
    return "text"


def extract_pdf_text(data: bytes) -> tuple[str, list[dict[str, Any]]]:
    if fitz is None:
        return "", []
    try:
        doc = fitz.open(stream=data, filetype="pdf")
    except Exception:
        return "", []
    segments: list[dict[str, Any]] = []
    pages: list[str] = []
    for i, page in enumerate(doc):
        try:
            page_text = page.get_text("text").strip()
        except Exception:
            page_text = ""
        if page_text:
            segments.append({"label": f"Page {i + 1}", "text": page_text})
            pages.append(page_text)
    doc.close()
    return "\n".join(pages), segments


def _clean(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def _summary_from_text(text: str, limit: int = 190) -> str:
    for line in text.splitlines():
        line = _clean(line)
        if len(line) >= 20 and not line.lower().startswith(("payment screenshot text", "complaint to")):
            return line[:limit]
    first = _clean(text)
    return first[:limit] if first else "No readable text found yet."


def tesseract_ocr(data: bytes) -> str:
    """Run Tesseract OCR on image bytes. Returns extracted text, or '' on failure."""
    if not _TESSERACT_AVAILABLE or _pytesseract is None or _PILImage is None:
        return ""
    try:
        img = _PILImage.open(io.BytesIO(data))
        text = _pytesseract.image_to_string(img)
        return (text or "").strip()
    except Exception:
        return ""


def local_analysis(
    *,
    name: str,
    mime: str,
    data: bytes,
    kind: str | None = None,
    demo_profile: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Rule-only analysis. Uses demo_profile for synthetic image/audio samples."""
    kind = kind or guess_kind(name, mime)
    status = "rules_only"
    mode = "rules"
    segments: list[dict[str, Any]] = []
    text = ""
    summary = ""
    note = ""

    if demo_profile and (demo_profile.get("segments") or demo_profile.get("text")):
        segments = [dict(s) for s in demo_profile.get("segments", [])]
        text = demo_profile.get("text") or "\n".join(s.get("text", "") for s in segments)
        summary = demo_profile.get("summary") or _summary_from_text(text)
        status = "analyzed"
        mode = "demo-rules"
        note = demo_profile.get("note", "Synthetic demo media. Transcript/OCR text is bundled for offline preview.")
    elif kind == "image":
        ocr_text = tesseract_ocr(data)
        if ocr_text:
            text = ocr_text
            segments = [{"label": f"OCR line {i + 1}", "text": line} for i, line in enumerate(text.splitlines()) if line.strip()]
            summary = _summary_from_text(text)
            note = "Read locally with Tesseract OCR (offline). Connect OPENROUTER_API_KEY for AI draft claims and a written summary."
            status = "analyzed"
            mode = "rules"
        else:
            summary = ("Connect OPENROUTER_API_KEY to let the AI read this image "
                       "and produce OCR and cited findings.")
            note = "File hashed and stored. Text extraction needs AI or Tesseract for this media type."
            status = "needs_ai"
            mode = "none"
    elif kind in ("audio", "video"):
        summary = ("Connect OPENROUTER_API_KEY to let the AI read this " + kind +
                   " and produce a transcript and cited findings.")
        note = "File hashed and stored. Text extraction needs AI for this media type."
        status = "needs_ai"
        mode = "none"
    elif kind == "document":
        text, segments = extract_pdf_text(data)
        if not text.strip():
            summary = "This PDF has no extractable text (it may be a scan). Connect OPENROUTER_API_KEY for vision reading."
            note = "PDF stored and hashed. No embedded text layer was found."
            status = "needs_ai"
            mode = "none"
        else:
            summary = _summary_from_text(text)
            note = "Read locally from the PDF text layer with PyMuPDF."
            status = "analyzed"
            mode = "rules"
    else:
        text = data.decode("utf-8", errors="replace")
        segments = [{"label": f"Line {i + 1}", "text": line} for i, line in enumerate(text.splitlines()) if line.strip()]
        summary = _summary_from_text(text) if text.strip() else "Empty text file."
        note = "Read locally as UTF-8 text."
        status = "analyzed" if text.strip() else "needs_ai"
        mode = "rules" if text.strip() else "none"

    for seg in segments:
        seg.setdefault("label", "Segment")
    return {
        "status": status,
        "analysisMode": mode,
        "kind": kind,
        "summary": summary,
        "segments": segments,
        "text": text,
        "note": note,
        "aiError": None,
    }


def sanitize_ai_analysis(
    raw: Any,
    *,
    local_text: str,
    kind: str,
    local_ids: list[dict[str, Any]],
    local_context: list[dict[str, Any]],
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Clean and validate an AI response. Returns (clean, dropped identifiers)."""
    raw = raw if isinstance(raw, dict) else {}
    segments: list[dict[str, Any]] = []
    raw_segments = raw.get("segments") or raw.get("transcript") or []
    if isinstance(raw_segments, list):
        for seg in raw_segments[:200]:
            if not isinstance(seg, dict):
                continue
            text = _clean(str(seg.get("text", "")))
            if not text:
                continue
            item: dict[str, Any] = {
                "label": _clean(str(seg.get("label") or seg.get("time") or seg.get("page") or "Segment"))[:40],
                "text": text[:4000],
            }
            if seg.get("speaker"):
                item["speaker"] = _clean(str(seg["speaker"]))[:40]
            if seg.get("time"):
                item["time"] = _clean(str(seg["time"]))[:24]
            segments.append(item)

    full_text = "\n".join(s["text"] for s in segments).strip()
    if not full_text:
        full_text = local_text
    elif local_text and kind == "document" and _alnum(local_text) not in _alnum(full_text):
        # Keep the local PDF text available for search and citation.
        full_text = local_text + "\n" + full_text

    haystack_alnum = _alnum(full_text)
    dropped: list[dict[str, Any]] = []

    ai_ids: list[dict[str, Any]] = []
    for item in (raw.get("identifiers") or [])[:80]:
        if not isinstance(item, dict):
            continue
        t = str(item.get("type", "other")).lower().strip()
        if t not in _TYPE_LABEL:
            t = "other"
        raw_value = _clean(str(item.get("value", "")))
        if not raw_value:
            continue
        value = raw_value.lower() if t in ("upi", "wallet", "domain", "ip", "phone") else raw_value
        if t == "phone":
            digits = re.sub(r"[^0-9]", "", normalize_digits(value))
            if len(digits) > 10 and digits.startswith("91"):
                digits = digits[-10:]
            value = digits
            display = display_identifier("phone", digits)
        else:
            display = raw_value
        quote = _clean(str(item.get("quote", "")))[:600]
        location = _clean(str(item.get("location") or item.get("time") or "AI reading"))[:60]
        if not value:
            continue
        # For text-like evidence, drop identifiers that do not occur in the text.
        alnum_value = _alnum(value)
        if kind in ("text", "document") and alnum_value and alnum_value not in haystack_alnum:
            dropped.append({"type": t, "value": display, "reason": "Not found in the cited text"})
            continue
        ai_ids.append({
            "type": t,
            "typeLabel": _TYPE_LABEL.get(t, t),
            "value": value,
            "display": display,
            "raw": raw_value,
            "quote": quote,
            "location": location,
            "origin": "ai",
        })

    # Merge local rule identifiers and AI identifiers without duplicates.
    merged: dict[tuple[str, str], dict[str, Any]] = {}
    for item in local_ids + local_context:
        merged.setdefault((item["type"], item["value"].lower()), item)
    for item in ai_ids:
        key = (item["type"], item["value"].lower())
        if key not in merged:
            merged[key] = item
        elif merged[key].get("origin") == "rules":
            # Keep the exact rule quote, but record that the AI also saw it.
            merged[key]["alsoAi"] = True

    claims: list[dict[str, Any]] = []
    for c in (raw.get("claims") or [])[:12]:
        if not isinstance(c, dict):
            continue
        text = _clean(str(c.get("text") or c.get("claim") or ""))[:800]
        quote = _clean(str(c.get("quote") or ""))[:600]
        if not text:
            continue
        claims.append({
            "text": text,
            "quote": quote or _summary_from_text(full_text, 160),
            "location": _clean(str(c.get("location") or "AI reading"))[:60],
            "confidence": _bounded_confidence(c.get("confidence")),
        })

    flags: list[dict[str, Any]] = []
    for f in (raw.get("riskFlags") or raw.get("risk_flags") or [])[:10]:
        if isinstance(f, dict):
            label = _clean(str(f.get("label", "Risk flag")))[:80]
            detail = _clean(str(f.get("detail", "")))[:500]
            if label or detail:
                flags.append({"label": label or "Risk flag", "detail": detail,
                              "quote": _clean(str(f.get("quote", "")))[:400]})

    follow = [_clean(str(q))[:240] for q in (raw.get("followUps") or raw.get("follow_up_questions") or [])[:6]
              if _clean(str(q))]

    clean = {
        "status": "analyzed",
        "analysisMode": "ai",
        "kind": kind,
        "summary": _clean(str(raw.get("summary", "")))[:1200] or _summary_from_text(full_text),
        "segments": segments,
        "text": full_text,
        "note": "AI reading. Check each quote and identifier against the source file before approval.",
        "aiError": None,
        "identifiers": list(merged.values())[:120],
        "claims": claims,
        "riskFlags": flags,
        "followUps": follow,
        "droppedIdentifiers": dropped,
    }
    return clean, dropped


def _bounded_confidence(value: Any) -> float:
    try:
        c = float(value)
    except Exception:
        return 0.6
    if c > 1:
        c = c / 100.0
    return max(0.0, min(1.0, round(c, 2)))


def build_links(evidence: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Link evidence identifiers to synthetic networks and to other evidence."""
    links: list[dict[str, Any]] = []
    seen: set[tuple[str, str, str]] = set()

    network_index: dict[tuple[str, str], tuple[str, dict[str, Any]]] = {}
    for net_id, net in NETWORKS.items():
        for t, v in net["identifiers"]:
            network_index[(t, v.lower())] = (net_id, net)

    # evidence -> existing complaint network
    for ev in evidence:
        for ident in ev.get("identifiers", []):
            key = (ident["type"], ident["value"].lower())
            hit = network_index.get(key)
            if not hit:
                continue
            net_id, net = hit
            dedupe = (ev["id"], net_id, key[1])
            if dedupe in seen:
                continue
            seen.add(dedupe)
            links.append({
                "id": f"L{len(links) + 1}",
                "kind": "evidence_to_network",
                "evidenceId": ev["id"],
                "evidenceName": ev["name"],
                "evidenceKind": ev["kind"],
                "networkId": net_id,
                "networkName": net["name"],
                "complaintIds": net["complaints"],
                "identifierType": ident["type"],
                "identifierLabel": ident.get("typeLabel") or _TYPE_LABEL.get(ident["type"], ident["type"]),
                "identifier": ident["value"],
                "display": ident.get("display") or ident["value"],
                "quote": ident.get("quote", ""),
                "location": ident.get("location", ""),
                "origin": ident.get("origin", "rules"),
                "basis": "Shared identifier found by fixed rules" if ident.get("origin") == "rules"
                         else "Shared identifier found by AI, kept as a lead",
                "confidence": 0.92 if ident.get("origin") == "rules" else 0.78,
            })

    # evidence <-> evidence shared identifiers
    by_id: dict[tuple[str, str], list[tuple[dict[str, Any], dict[str, Any]]]] = {}
    for ev in evidence:
        for ident in ev.get("identifiers", []):
            if ident["type"] not in ("phone", "upi", "account", "wallet", "domain", "ip"):
                continue
            by_id.setdefault((ident["type"], ident["value"].lower()), []).append((ev, ident))
    for (t, v), entries in by_id.items():
        ev_ids = {e["id"] for e, _ in entries}
        if len(ev_ids) < 2:
            continue
        for i in range(len(entries)):
            for j in range(i + 1, len(entries)):
                a, ia = entries[i]
                b, ib = entries[j]
                if a["id"] == b["id"]:
                    continue
                dedupe = (a["id"], b["id"], v)
                if dedupe in seen:
                    continue
                seen.add(dedupe)
                links.append({
                    "id": f"L{len(links) + 1}",
                    "kind": "cross_modal",
                    "evidenceId": a["id"],
                    "evidenceName": a["name"],
                    "evidenceKind": a["kind"],
                    "otherEvidenceId": b["id"],
                    "otherEvidenceName": b["name"],
                    "otherEvidenceKind": b["kind"],
                    "networkId": None,
                    "networkName": None,
                    "identifierType": t,
                    "identifierLabel": _TYPE_LABEL.get(t, t),
                    "identifier": v,
                    "display": ia.get("display") or v,
                    "quote": ia.get("quote", ""),
                    "otherQuote": ib.get("quote", ""),
                    "location": ia.get("location", ""),
                    "origin": "rules",
                    "basis": "Same identifier appears in two different media files",
                    "confidence": 0.88,
                })
    links.sort(key=lambda x: (-x["confidence"], x["evidenceId"]))
    return links


def media_aware_ranking(evidence: list[dict[str, Any]], links: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Score identifiers and accounts using evidence type, support and network match."""
    linked_networks: dict[tuple[str, str], set[str]] = {}
    for link in links:
        if link.get("networkId"):
            linked_networks.setdefault((link["identifierType"], link["identifier"].lower()), set()).add(link["networkId"])

    agg: dict[tuple[str, str], dict[str, Any]] = {}
    for ev in evidence:
        strength = _MEDIA_STRENGTH.get(ev.get("kind", "text"), 0.6)
        for ident in ev.get("identifiers", []):
            if ident["type"] not in ("account", "upi", "wallet", "phone", "domain", "ip"):
                continue
            key = (ident["type"], ident["value"].lower())
            row = agg.setdefault(key, {
                "type": ident["type"],
                "typeLabel": ident.get("typeLabel") or _TYPE_LABEL.get(ident["type"], ident["type"]),
                "value": ident["value"],
                "display": ident.get("display") or ident["value"],
                "evidenceIds": [],
                "evidenceNames": [],
                "mediaTypes": set(),
                "maxStrength": 0.0,
                "occurrences": 0,
                "networkIds": set(),
                "aiSeen": False,
                "quotes": [],
            })
            row["occurrences"] += 1
            row["aiSeen"] = row["aiSeen"] or ident.get("origin") == "ai" or ident.get("alsoAi", False)
            if strength > row["maxStrength"]:
                row["maxStrength"] = strength
            if ev["id"] not in row["evidenceIds"]:
                row["evidenceIds"].append(ev["id"])
                row["evidenceNames"].append(ev["name"])
            row["mediaTypes"].add(ev.get("kind", "text"))
            row["networkIds"].update(linked_networks.get(key, set()))
            if ident.get("quote") and len(row["quotes"]) < 3:
                row["quotes"].append({
                    "evidenceId": ev["id"], "evidenceName": ev["name"],
                    "quote": ident["quote"], "location": ident.get("location", ""),
                })

    rows: list[dict[str, Any]] = []
    for row in agg.values():
        reasons: list[str] = []
        score = 0.0
        media_pts = round(row["maxStrength"] * 50, 1)
        score += media_pts
        strongest = sorted(row["mediaTypes"])[0]
        reasons.append(f"Strongest source: {strongest} ({media_pts:.0f} pts)")
        support = len(row["evidenceIds"])
        support_pts = min(24, (support - 1) * 12.0)
        score += support_pts
        if support > 1:
            reasons.append(f"Seen in {support} separate evidence files (+{support_pts:.0f})")
        else:
            reasons.append("Seen in one evidence file only (+0)")
        if row["networkIds"]:
            score += 18
            reasons.append(f"Matches known network {', '.join(sorted(row['networkIds']))} (+18)")
        if row["type"] in ("account", "wallet"):
            score += 6
            reasons.append("Money-holding identifier (+6)")
        if row["aiSeen"]:
            score += 3
            reasons.append("Also found by AI (+3)")
        score = round(min(100.0, score), 1)
        tier = "high" if score >= 75 else "medium" if score >= 50 else "low"
        rows.append({
            "type": row["type"],
            "typeLabel": row["typeLabel"],
            "value": row["value"],
            "display": row["display"],
            "score": score,
            "tier": tier,
            "support": support,
            "evidenceCount": support,
            "evidenceIds": row["evidenceIds"],
            "evidenceNames": row["evidenceNames"],
            "mediaTypes": sorted(row["mediaTypes"]),
            "networkIds": sorted(row["networkIds"]),
            "occurrences": row["occurrences"],
            "reasons": reasons,
            "quotes": row["quotes"],
        })
    # Equal scores keep first-seen order, which follows the evidence read order.
    rows.sort(key=lambda r: -r["score"])
    return rows


def offline_brief(evidence: list[dict[str, Any]], links: list[dict[str, Any]], rank: list[dict[str, Any]]) -> dict[str, Any]:
    analyzed = sum(1 for e in evidence if e.get("status") == "analyzed")
    needs = sum(1 for e in evidence if e.get("status") == "needs_ai")
    net_links = [l for l in links if l.get("kind") == "evidence_to_network"]
    cross = [l for l in links if l.get("kind") == "cross_modal"]
    ids = sum(len(e.get("identifiers", [])) for e in evidence)
    top = rank[0] if rank else None
    parts = [
        f"{len(evidence)} evidence files are registered, and {analyzed} have readable content. "
        f"{ids} usable identifiers were found.",
        f"{len(net_links)} links point to known synthetic networks and {len(cross)} links connect different media files. "
        "Every link below cites the file and location it came from.",
    ]
    if top:
        parts.append(f"The strongest identifier is {top['display']} ({top['typeLabel']}) with score {top['score']:.0f}/100. "
                     + "; ".join(top["reasons"]) + ".")
    if needs:
        parts.append(f"{needs} media file(s) need OPENROUTER_API_KEY for OCR or transcription.")
    parts.append("A shared identifier is a lead, not proof of guilt. AI drafts need a named investigator before export.")
    return {
        "mode": "rules",
        "text": " ".join(parts),
        "actions": [
            "Open each linked media file and check the cited quote.",
            "Approve or reject each AI draft claim with your investigator name.",
            "Verify custody before exporting the case file.",
        ],
    }
