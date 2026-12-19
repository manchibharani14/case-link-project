#!/usr/bin/env python3
"""Evidence Lab server for Case Link.

Serves:
  /                 the existing built Flutter app (app/build/web)
  /evidence.html    the multimodal Evidence Lab (image, audio, video, PDF, text)
  /api/multimodal/* JSON API for evidence, AI analysis, links, ranking and export

Run from the project root:
  python multimodal/server.py --port 8080 --demo

AI is optional. Set OPENROUTER_API_KEY (environment or .env) to turn on OCR,
audio/video transcription, vision reading, AI claims, case briefs and Q&A.
Without a key the lab uses offline rules and bundled synthetic demo media.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import mimetypes
import os
import re
import shutil
import sys
import threading
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, unquote, urlparse

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))

import ai  # noqa: E402
import core_port  # noqa: E402
import rules  # noqa: E402

DATA_DIR = HERE / "data"
FILES_DIR = DATA_DIR / "files"
STATE_FILE = DATA_DIR / "state.json"
SAMPLES_DIR = HERE / "samples"
STATIC_DIR = HERE / "static"
WEB_ROOT = ROOT / "app" / "build" / "web"
MAX_BODY = 40 * 1024 * 1024
GENESIS = "0" * 64


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


DEMO_PROFILES: dict[str, dict[str, Any]] = {
    "sample_payment_receipt.png": {
        "kind": "image",
        "mime": "image/png",
        "summary": "Payment receipt showing Rs 42,000 paid to UPI ID wealthgain.help@ybl from caller +91 98123 45670.",
        "segments": [
            {"label": "OCR line 1", "text": "PAYMENT SUCCESSFUL - SYNTHETIC DEMO RECEIPT"},
            {"label": "OCR line 2", "text": "Paid to: wealthgain.help@ybl"},
            {"label": "OCR line 3", "text": "Amount: Rs 42,000"},
            {"label": "OCR line 4", "text": "UTR: UTRDEMO8891"},
            {"label": "OCR line 5", "text": "Date: 2026-12-01"},
            {"label": "OCR line 6", "text": "Caller ID: +91 98123 45670"},
            {"label": "OCR line 7", "text": "App link: fastprofit-invest.xyz"},
            {"label": "OCR line 8", "text": "Beneficiary account: 50100234567891"},
            {"label": "OCR line 9", "text": "Bank: Quick Trade Services"},
            {"label": "OCR line 10", "text": "Helpline printed on page: 1930"},
        ],
        "note": "Synthetic demo receipt. OCR text is bundled so the offline demo works without a key. With OPENROUTER_API_KEY, the AI reads the real image.",
    },
    "sample_fraud_call.wav": {
        "kind": "audio",
        "mime": "audio/wav",
        "summary": "Synthetic scam call: caller asks for Rs 42,000 to UPI wealthgain.help@ybl and gives phone +91 98123 45670 and app site fastprofit-invest.xyz.",
        "segments": [
            {"label": "00:00", "time": "00:00", "speaker": "Caller", "text": "Hello, this is an urgent call from the investment desk."},
            {"label": "00:04", "time": "00:04", "speaker": "Caller", "text": "Send forty two thousand rupees to UPI ID wealthgain.help@ybl today."},
            {"label": "00:11", "time": "00:11", "speaker": "Caller", "text": "Call me back from +91 98123 45670. Do not tell anyone about this transfer."},
            {"label": "00:17", "time": "00:17", "speaker": "Caller", "text": "Open fastprofit-invest.xyz and join the investment plan."},
        ],
        "note": "Synthetic text-to-speech demo call. The bundled transcript is a scripted stand-in for offline preview. With GEMINI_API_KEY, Gemini transcribes the real audio.",
    },
    "sample_bank_statement.pdf": {
        "kind": "document",
        "mime": "application/pdf",
        "note": "Synthetic bank statement read locally from the PDF text layer with PyMuPDF. With GEMINI_API_KEY, Gemini also reviews the document.",
    },
    "sample_follow_up.txt": {
        "kind": "text",
        "mime": "text/plain",
        "note": "Synthetic follow-up complaint read locally as UTF-8 text. With GEMINI_API_KEY, Gemini adds extra draft findings.",
    },
}

DEMO_ORDER = [
    "sample_payment_receipt.png",
    "sample_fraud_call.wav",
    "sample_bank_statement.pdf",
    "sample_follow_up.txt",
]


class Lab:
    def __init__(self) -> None:
        self.lock = threading.RLock()
        DATA_DIR.mkdir(parents=True, exist_ok=True)
        FILES_DIR.mkdir(parents=True, exist_ok=True)
        self.state: dict[str, Any] = self._load_state()

    # ------------------------------------------------------------ persistence
    def _blank_state(self) -> dict[str, Any]:
        return {
            "evidence": [],
            "decisions": {},
            "links": [],
            "ranking": [],
            "caseBrief": None,
            "custody": {"entries": [], "lastHash": GENESIS, "report": None},
            "nextEvidence": 1,
            "lastAiError": None,
            "lastBriefAt": None,
            "lastAsk": None,
        }

    def _load_state(self) -> dict[str, Any]:
        if STATE_FILE.exists():
            try:
                loaded = json.loads(STATE_FILE.read_text(encoding="utf-8"))
                base = self._blank_state()
                base.update(loaded)
                return base
            except Exception:
                pass
        state = self._blank_state()
        self.state = state
        self._custody_add("system", "lab.created", "Evidence Lab started with no evidence loaded.", save=False)
        self._save()
        return state

    def _save(self) -> None:
        STATE_FILE.write_text(json.dumps(self.state, ensure_ascii=False, indent=2), encoding="utf-8")

    # ---------------------------------------------------------------- custody
    def _custody_add(self, actor: str, action: str, detail: str, *, save: bool = True) -> None:
        entries = self.state["custody"]["entries"]
        prev = entries[-1]["hash"] if entries else GENESIS
        seq = (entries[-1]["seq"] + 1) if entries else 1
        at = now_iso()
        body = {"seq": seq, "at": at, "actor": actor, "action": action, "detail": detail, "prevHash": prev}
        entry_hash = sha256_hex(json.dumps(body, sort_keys=True, ensure_ascii=False).encode("utf-8"))
        body["hash"] = entry_hash
        entries.append(body)
        self.state["custody"]["lastHash"] = entry_hash
        if save:
            self._save()

    def verify_custody(self) -> dict[str, Any]:
        with self.lock:
            issues: list[str] = []
            entries = self.state["custody"]["entries"]
            prev = GENESIS
            for i, entry in enumerate(entries):
                if entry.get("prevHash") != prev:
                    issues.append(f"Log entry {entry.get('seq', i + 1)} has a broken previous-hash link.")
                check = {k: entry.get(k) for k in ("seq", "at", "actor", "action", "detail", "prevHash")}
                calc = sha256_hex(json.dumps(check, sort_keys=True, ensure_ascii=False).encode("utf-8"))
                if calc != entry.get("hash"):
                    issues.append(f"Log entry {entry.get('seq', i + 1)} was edited (hash mismatch).")
                prev = entry.get("hash", "")
            files_checked = 0
            for ev in self.state["evidence"]:
                files_checked += 1
                path = FILES_DIR / ev.get("storedName", "")
                if not path.exists():
                    issues.append(f"{ev['id']} ({ev['name']}): stored file is missing.")
                    continue
                actual = sha256_hex(path.read_bytes())
                if actual != ev["sha256"]:
                    issues.append(f"{ev['id']} ({ev['name']}): file hash changed since registration.")
            report = {
                "ok": not issues,
                "filesChecked": files_checked,
                "entriesChecked": len(entries),
                "issues": issues,
                "checkedAt": now_iso(),
            }
            self._custody_add("investigator", "custody.verify",
                              f"Re-hashed {files_checked} evidence files and checked {len(entries)} log entries. "
                              f"{'All match.' if not issues else str(len(issues)) + ' issue(s) found.'}", save=False)
            self.state["custody"]["report"] = report
            self._save()
            return report

    # ---------------------------------------------------------------- derive
    def _refresh_derived(self, *, generate_brief: bool = False, exported_by: str = "") -> None:
        evidence = self.state["evidence"]
        links = rules.build_links(evidence)
        ranking = rules.media_aware_ranking(evidence, links)
        self.state["links"] = links
        self.state["ranking"] = ranking
        brief = rules.offline_brief(evidence, links, ranking)
        if generate_brief and evidence:
            if ai.ai_status()["enabled"]:
                try:
                    brief = ai.case_brief_with_ai(evidence)
                    self.state["lastAiError"] = None
                except Exception as exc:
                    brief["warning"] = f"AI case brief failed, showing offline brief: {exc}"
                    self.state["lastAiError"] = str(exc)
            self.state["lastBriefAt"] = now_iso()
        self.state["caseBrief"] = brief

    def _claim_public(self, ev_id: str, claims: list[dict[str, Any]]) -> list[dict[str, Any]]:
        out: list[dict[str, Any]] = []
        decisions = self.state["decisions"]
        for c in claims:
            d = decisions.get(c["id"], {})
            out.append({
                **c,
                "status": d.get("status", "proposed"),
                "approver": d.get("approver"),
                "decidedAt": d.get("at"),
            })
        return out

    def snapshot(self) -> dict[str, Any]:
        with self.lock:
            evidence = []
            for ev in self.state["evidence"]:
                public = {k: v for k, v in ev.items() if k not in ("storedName", "mime")}
                public["claims"] = self._claim_public(ev["id"], ev.get("claims", []))
                evidence.append(public)
            links = self.state["links"]
            rank = self.state["ranking"]
            decisions = self.state["decisions"]
            all_claims = [c for ev in evidence for c in ev.get("claims", [])]
            synthetic_net_ids = sorted({l["networkId"] for l in links if l.get("networkId")})
            return {
                "ai": ai.ai_status(),
                "lastAiError": self.state.get("lastAiError"),
                "evidence": evidence,
                "links": links,
                "ranking": rank,
                "caseBrief": self.state.get("caseBrief"),
                "lastBriefAt": self.state.get("lastBriefAt"),
                "lastAsk": self.state.get("lastAsk"),
                "decisions": decisions,
                "custody": {
                    "entries": self.state["custody"]["entries"],
                    "lastHash": self.state["custody"]["lastHash"],
                    "report": self.state["custody"].get("report"),
                },
                "summary": {
                    "evidence": len(evidence),
                    "analyzed": sum(1 for e in evidence if e.get("status") == "analyzed"),
                    "needsAi": sum(1 for e in evidence if e.get("status") == "needs_ai"),
                    "identifiers": sum(len(e.get("identifiers", [])) for e in evidence),
                    "ignored": sum(len(e.get("ignoredIdentifiers", [])) for e in evidence),
                    "links": len(links),
                    "networkLinks": sum(1 for l in links if l.get("kind") == "evidence_to_network"),
                    "crossModalLinks": sum(1 for l in links if l.get("kind") == "cross_modal"),
                    "networks": len(synthetic_net_ids),
                    "networkIds": synthetic_net_ids,
                    "claims": len(all_claims),
                    "approvedClaims": sum(1 for c in all_claims if c.get("status") == "approved"),
                    "rejectedClaims": sum(1 for c in all_claims if c.get("status") == "rejected"),
                    "aiClaims": sum(1 for c in all_claims if c.get("origin") == "ai"),
                    "mediaKinds": sorted({e.get("kind", "text") for e in evidence}),
                },
            }

    # ---------------------------------------------------------------- intake
    def _safe_name(self, name: str) -> str:
        base = os.path.basename(name or "evidence.bin").replace("\\", "/").split("/")[-1]
        base = re.sub(r"[^A-Za-z0-9._ ()\-]", "_", base).strip(" .")
        return (base or "evidence.bin")[:120]

    def add_evidence(
        self,
        *,
        name: str,
        mime: str,
        data: bytes,
        source: str = "upload",
        demo_profile: dict[str, Any] | None = None,
        kind: str | None = None,
        update_brief: bool = True,
    ) -> dict[str, Any]:
        with self.lock:
            safe = self._safe_name(name)
            ev_id = f"EV-{self.state['nextEvidence']:03d}"
            self.state["nextEvidence"] += 1
            digest = sha256_hex(data)
            stored_name = f"{ev_id}__{safe}"
            (FILES_DIR / stored_name).write_bytes(data)
            real_kind = kind or (demo_profile or {}).get("kind") or rules.guess_kind(safe, mime)

            # 1. Always hash, store, and run offline rules first.
            base_local = rules.local_analysis(name=safe, mime=mime, data=data, kind=real_kind, demo_profile=None)
            local_text = base_local.get("text") or ""
            local_ids, ignored = rules.extract_identifiers(local_text)
            local_ctx = rules.extract_context_entities(local_text)

            analysis: dict[str, Any]
            ai_error: str | None = None
            if ai.ai_status()["enabled"]:
                try:
                    raw = ai.analyze_with_ai(name=safe, mime=mime or (demo_profile or {}).get("mime", ""),
                                             kind=real_kind, data=data, local_text=local_text)
                    analysis, _dropped = rules.sanitize_ai_analysis(
                        raw, local_text=local_text, kind=real_kind, local_ids=local_ids, local_context=local_ctx
                    )
                    # Ensure kind stays as detected.
                    analysis["kind"] = real_kind
                    self.state["lastAiError"] = None
                except Exception as exc:
                    ai_error = str(exc)
                    self.state["lastAiError"] = ai_error
                    analysis = None  # type: ignore[assignment]
            else:
                analysis = None  # type: ignore[assignment]

            if analysis is None:
                # Offline path: use bundled demo text for synthetic image/audio if present.
                if demo_profile and (demo_profile.get("segments") or demo_profile.get("text")):
                    offline = rules.local_analysis(name=safe, mime=mime, data=data, kind=real_kind, demo_profile=demo_profile)
                else:
                    offline = base_local
                offline_ids, offline_ignored = rules.extract_identifiers(offline.get("text") or "")
                offline_ctx = rules.extract_context_entities(offline.get("text") or "")
                merged: dict[tuple[str, str], dict[str, Any]] = {}
                for item in offline_ids + offline_ctx:
                    merged.setdefault((item["type"], item["value"].lower()), item)
                analysis = {
                    "status": offline["status"],
                    "analysisMode": offline["analysisMode"],
                    "kind": real_kind,
                    "summary": offline["summary"],
                    "segments": offline["segments"],
                    "text": offline["text"],
                    "note": offline["note"],
                    "identifiers": list(merged.values()),
                    "claims": [],
                    "riskFlags": [],
                    "followUps": [],
                    "droppedIdentifiers": [],
                    "aiError": ai_error,
                }
                if ai_error:
                    analysis["note"] = (analysis.get("note", "") + " AI call failed: " + ai_error).strip()

            # Attach identifiers / segments for image or audio AI readings that had none.
            identifiers = analysis.get("identifiers", [])
            if not identifiers and analysis.get("text"):
                ids, ign = rules.extract_identifiers(analysis["text"])
                ignored = ign
                identifiers = ids + rules.extract_context_entities(analysis["text"])
            else:
                # Ignored list for UI only when we have text.
                if analysis.get("analysisMode") != "ai" and not ignored:
                    _, ignored = rules.extract_identifiers(analysis.get("text") or "")
            analysis["identifiers"] = identifiers
            analysis["ignoredIdentifiers"] = ignored[:20]

            # Claims get stable IDs. AI claims have origin ai; existing scripted none.
            claims: list[dict[str, Any]] = []
            for idx, c in enumerate(analysis.get("claims") or [], start=1):
                claims.append({
                    "id": f"{ev_id}-CL{idx}",
                    "origin": "ai",
                    "text": c.get("text", ""),
                    "quote": c.get("quote", ""),
                    "location": c.get("location", ""),
                    "confidence": c.get("confidence", 0.6),
                })
            analysis["claims"] = claims

            ev = {
                "id": ev_id,
                "name": safe,
                "kind": real_kind,
                "mime": mime or (demo_profile or {}).get("mime", "") or mimetypes.guess_type(safe)[0] or "application/octet-stream",
                "size": len(data),
                "sha256": digest,
                "addedAt": now_iso(),
                "source": source,
                "status": analysis["status"],
                "analysisMode": analysis["analysisMode"],
                "summary": analysis["summary"],
                "segments": analysis["segments"],
                "text": analysis["text"],
                "note": analysis["note"],
                "identifiers": analysis["identifiers"],
                "ignoredIdentifiers": analysis["ignoredIdentifiers"],
                "claims": analysis["claims"],
                "riskFlags": analysis.get("riskFlags", []),
                "followUps": analysis.get("followUps", []),
                "droppedIdentifiers": analysis.get("droppedIdentifiers", []),
                "aiError": analysis.get("aiError"),
                "url": f"/api/multimodal/file/{ev_id}",
                "storedName": stored_name,
            }
            self.state["evidence"].append(ev)
            mode_text = {"ai": "AI reading", "rules": "local rules", "demo-rules": "bundled demo text",
                         "none": "stored only"}.get(ev["analysisMode"], ev["analysisMode"])
            self._custody_add(
                "system", "evidence.registered",
                f"{ev_id} {safe} ({real_kind}, {len(data)} bytes, SHA-256 {digest[:16]}…). Analysis: {mode_text}"
                + (f". AI error: {ai_error}" if ai_error else "") + ".",
                save=False,
            )
            self._refresh_derived(generate_brief=False)
            if update_brief:
                self._refresh_derived(generate_brief=True)
            self._save()
            return ev

    def add_demo_bundle(self) -> int:
        with self.lock:
            added = 0
            existing_hashes = {e["sha256"] for e in self.state["evidence"] if e.get("source") == "demo"}
            for fname in DEMO_ORDER:
                path = SAMPLES_DIR / fname
                if not path.exists():
                    continue
                data = path.read_bytes()
                if sha256_hex(data) in existing_hashes:
                    continue
                profile = DEMO_PROFILES.get(fname, {})
                mime = profile.get("mime") or mimetypes.guess_type(fname)[0] or "application/octet-stream"
                self.add_evidence(name=fname, mime=mime, data=data, source="demo",
                                  demo_profile=profile, kind=profile.get("kind"), update_brief=False)
                added += 1
            if added:
                if not self.state["evidence"]:
                    self._refresh_derived(generate_brief=False)
                self._custody_add("system", "demo.loaded",
                                  f"Loaded {added} synthetic demo evidence file(s): image, audio, PDF and text.", save=False)
            self._refresh_derived(generate_brief=True)
            self._save()
            return added

    def reset(self) -> None:
        with self.lock:
            self.state["evidence"] = []
            self.state["decisions"] = {}
            self.state["links"] = []
            self.state["ranking"] = []
            self.state["caseBrief"] = None
            self.state["nextEvidence"] = 1
            self.state["lastAsk"] = None
            self.state["lastAiError"] = None
            self.state["custody"] = {"entries": [], "lastHash": GENESIS, "report": None}
            try:
                for p in FILES_DIR.glob("*"):
                    if p.is_file():
                        p.unlink()
            except Exception:
                pass
            self._custody_add("system", "lab.reset", "Cleared all evidence, claims, decisions and links.", save=False)
            self._save()

    # -------------------------------------------------------------- decisions
    def decide(self, claim_id: str, status: str, approver: str) -> None:
        with self.lock:
            if status not in ("approved", "rejected"):
                raise ValueError("Status must be approved or rejected.")
            name = (approver or "").strip()
            if not name:
                raise ValueError("Enter the investigator name before approving or rejecting a claim.")
            claim = None
            owner = None
            for ev in self.state["evidence"]:
                for c in ev.get("claims", []):
                    if c["id"] == claim_id:
                        claim = c
                        owner = ev
                        break
            if claim is None or owner is None:
                raise ValueError(f"Unknown claim {claim_id}.")
            self.state["decisions"][claim_id] = {"status": status, "approver": name, "at": now_iso()}
            self._custody_add(name, f"claim.{status}",
                              f"{claim_id} in {owner['id']} ({owner['name']}): {claim['text']}", save=False)
            self._save()

    # -------------------------------------------------------------------- ask
    def ask(self, question: str) -> dict[str, Any]:
        question = (question or "").strip()
        if not question:
            raise ValueError("Type a question first.")
        with self.lock:
            snap = self.snapshot()
            evidence = snap["evidence"]
            warning = None
            offline_args = dict(links=snap.get("links"), rank=snap.get("ranking"), brief=snap.get("caseBrief"))
            if ai.ai_status()["enabled"] and evidence:
                try:
                    result = ai.ask_with_ai(question, evidence)
                    self.state["lastAiError"] = None
                except Exception as exc:
                    warning = f"AI answer failed, using offline search: {exc}"
                    self.state["lastAiError"] = str(exc)
                    result = ai.ask_offline(question, evidence, **offline_args)
            else:
                result = ai.ask_offline(question, evidence, **offline_args)
            result["question"] = question
            result["at"] = now_iso()
            if warning:
                result["warning"] = warning
            self.state["lastAsk"] = result
            self._custody_add("investigator", "question.asked",
                              f"Question: {question[:180]} ({'AI answer' if result.get('mode') == 'ai' else 'offline search'})",
                              save=False)
            self._save()
            return result

    def regenerate_brief(self) -> None:
        with self.lock:
            self._refresh_derived(generate_brief=True)
            self._custody_add("system", "brief.generated",
                              "Regenerated the case brief" + (" with AI." if ai.ai_status()["enabled"] else " with offline rules."),
                              save=False)
            self._save()

    # ----------------------------------------------------------------- export
    def export(self, exported_by: str = "") -> dict[str, Any]:
        with self.lock:
            snap = self.snapshot()
            by = (exported_by or "").strip()
            self._custody_add(by or "investigator", "case.exported",
                              f"Exported multimodal evidence file with {snap['summary']['evidence']} evidence items, "
                              f"{snap['summary']['links']} links and {snap['summary']['chains'] if 'chains' in snap['summary'] else snap['summary']['claims']} claims.",
                              save=False)
            self._save()
            snap = self.snapshot()
            manifest = [
                {"id": e["id"], "name": e["name"], "kind": e["kind"], "mime": e.get("mime", ""),
                 "bytes": e["size"], "sha256": e["sha256"], "analysisMode": e["analysisMode"], "status": e["status"]}
                for e in snap["evidence"]
            ]
            analyses = [
                {"id": e["id"], "name": e["name"], "kind": e["kind"], "summary": e["summary"],
                 "analysisMode": e["analysisMode"], "segments": e["segments"], "identifiers": e["identifiers"],
                 "ignoredIdentifiers": e.get("ignoredIdentifiers", []), "claims": e["claims"],
                 "riskFlags": e.get("riskFlags", []), "followUps": e.get("followUps", []),
                 "droppedIdentifiers": e.get("droppedIdentifiers", [])}
                for e in snap["evidence"]
            ]
            return {
                "exportedAt": now_iso(),
                "exportedBy": by,
                "syntheticData": True,
                "ai": snap["ai"],
                "summary": snap["summary"],
                "manifest": manifest,
                "caseBrief": snap["caseBrief"],
                "ranking": snap["ranking"],
                "links": snap["links"],
                "analyses": analyses,
                "decisions": snap["decisions"],
                "custody": snap["custody"],
                "notice": (
                    "Synthetic demo evidence only. This is not a legal certificate. Under section 63(4) of the "
                    "Bharatiya Sakshya Adhiniyam, a certificate needs a hash and an expert certification. "
                    "AI draft claims need review by a named investigator. A shared identifier is a lead, not proof of guilt. "
                    "The custody log hash chain detects edits made after this file was written."
                ),
            }

    def file_for(self, ev_id: str) -> tuple[Path, dict[str, Any]] | None:
        with self.lock:
            for ev in self.state["evidence"]:
                if ev["id"] == ev_id:
                    path = FILES_DIR / ev.get("storedName", "")
                    if path.exists():
                        return path, ev
            return None


LAB = Lab()
CORE = core_port.CoreService()


class Handler(BaseHTTPRequestHandler):
    server_version = "CaseLinkEvidenceLab/1.0"

    def log_message(self, fmt: str, *args: Any) -> None:  # compact logs
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))

    # ------------------------------------------------------------- helpers
    def _cors_origin(self) -> str:
        """Allow same-machine browser origins only. Other sites get no CORS grant."""
        origin = (self.headers.get("Origin") or "").strip()
        if not origin:
            return ""
        try:
            parsed = urlparse(origin)
        except ValueError:
            return ""
        if parsed.scheme == "http" and parsed.hostname in ("127.0.0.1", "localhost", "::1"):
            return origin
        return ""

    def _send_json(self, status: int, payload: Any) -> None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        origin = self._cors_origin()
        if origin:
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Vary", "Origin")
            self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _error(self, status: int, message: str) -> None:
        self._send_json(status, {"error": message})

    def _read_json(self) -> dict[str, Any]:
        length = int(self.headers.get("Content-Length") or "0")
        if length <= 0:
            return {}
        if length > MAX_BODY:
            raise ValueError("Request is too large (limit 40 MB). Use a smaller file.")
        raw = self.rfile.read(length)
        try:
            value = json.loads(raw.decode("utf-8"))
        except Exception as exc:
            raise ValueError("Invalid JSON body.") from exc
        return value if isinstance(value, dict) else {}

    def _serve_file(self, path: Path, content_type: str, *, download_name: str | None = None) -> None:
        if not path.exists() or not path.is_file():
            self._error(404, "File not found.")
            return
        size = path.stat().st_size
        range_header = self.headers.get("Range")
        start, end = 0, size - 1
        partial = False
        if range_header and range_header.startswith("bytes="):
            try:
                spec = range_header[6:].split(",")[0].strip()
                a, b = spec.split("-", 1)
                if a:
                    start = int(a)
                    end = int(b) if b else size - 1
                elif b:
                    start = max(0, size - int(b))
                    end = size - 1
                end = min(end, size - 1)
                if start > end:
                    raise ValueError
                partial = True
            except Exception:
                start, end, partial = 0, size - 1, False
        length = end - start + 1
        self.send_response(206 if partial else 200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(length))
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Cache-Control", "no-store")
        if partial:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        if download_name:
            self.send_header("Content-Disposition", f'attachment; filename="{download_name}"')
        self.end_headers()
        if self.command == "HEAD":
            return
        with path.open("rb") as f:
            f.seek(start)
            remaining = length
            while remaining > 0:
                chunk = f.read(min(65536, remaining))
                if not chunk:
                    break
                self.wfile.write(chunk)
                remaining -= len(chunk)

    # ---------------------------------------------------------------- routes
    def do_OPTIONS(self) -> None:  # noqa: N802
        self.send_response(204)
        origin = self._cors_origin()
        if origin:
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Vary", "Origin")
            self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_HEAD(self) -> None:  # noqa: N802
        self.do_GET()

    def do_GET(self) -> None:  # noqa: N802
        parsed = urlparse(self.path)
        path = parsed.path
        try:
            if path.startswith("/api/multimodal/"):
                self._get_api(path, parse_qs(parsed.query))
                return
            if path in ("/api/health", "/api/state", "/api/export"):
                self._get_core_api(path, parse_qs(parsed.query))
                return
            if path.startswith("/api/"):
                self._error(404, f"Unknown API route {path}")
                return
            if path in ("/evidence", "/evidence/", "/evidence.html"):
                self.send_response(302)
                self.send_header("Location", "/#evidence")
                self.end_headers()
                return
            if path in ("/", "/caselink", "/caselink/", "/caselink.html"):
                self._serve_file(STATIC_DIR / "caselink.html", "text/html; charset=utf-8")
                return
            if path in ("/caselink.css", "/caselink-extra.css", "/caselink.js"):
                ext = path.rsplit(".", 1)[-1]
                ctype = "text/css; charset=utf-8" if ext == "css" else "text/javascript; charset=utf-8"
                self._serve_file(STATIC_DIR / path.lstrip("/"), ctype)
                return
            if path in ("/classic", "/classic/", "/classic.html", "/flutter", "/flutter/"):
                self._serve_web("/")
                return
            self._error(404, "Not found.")
        except BrokenPipeError:
            pass
        except Exception as exc:
            try:
                self._error(500, f"Unexpected server error: {exc}")
            except Exception:
                pass

    def do_POST(self) -> None:  # noqa: N802
        parsed = urlparse(self.path)
        path = parsed.path
        try:
            body = self._read_json()
        except ValueError as exc:
            self._error(400, str(exc))
            return
        try:
            if path in ("/api/link", "/api/reset", "/api/decisions", "/api/custody/verify"):
                self._post_core_api(path, body)
                return
            if not path.startswith("/api/multimodal/"):
                self._error(404, "Unknown route.")
                return
            if path == "/api/multimodal/evidence":
                name = str(body.get("name") or "evidence.bin")
                mime = str(body.get("mime") or "")
                text = body.get("text")
                if isinstance(text, str) and text.strip():
                    data = text.encode("utf-8")
                    if not name.lower().endswith((".txt", ".md", ".csv")):
                        name = name + ".txt"
                    mime = mime or "text/plain"
                else:
                    b64 = body.get("dataBase64")
                    if not isinstance(b64, str) or not b64:
                        raise ValueError("No file data was sent.")
                    if "," in b64 and b64.strip().startswith("data:"):
                        b64 = b64.split(",", 1)[1]
                    try:
                        data = base64.b64decode(b64, validate=False)
                    except Exception as exc:
                        raise ValueError("File data is not valid base64.") from exc
                    if not data:
                        raise ValueError("The file is empty.")
                    if len(data) > 24 * 1024 * 1024:
                        raise ValueError("The file is larger than 24 MB.")
                ev = LAB.add_evidence(name=name, mime=mime, data=data, source="upload")
                self._send_json(200, {"ok": True, "evidence": ev, "state": LAB.snapshot()})
                return
            if path == "/api/multimodal/demo":
                added = LAB.add_demo_bundle()
                self._send_json(200, {"ok": True, "added": added, "state": LAB.snapshot()})
                return
            if path == "/api/multimodal/reset":
                LAB.reset()
                self._send_json(200, {"ok": True, "state": LAB.snapshot()})
                return
            if path == "/api/multimodal/decision":
                LAB.decide(str(body.get("claimId") or ""), str(body.get("status") or ""), str(body.get("approver") or ""))
                self._send_json(200, {"ok": True, "state": LAB.snapshot()})
                return
            if path == "/api/multimodal/ask":
                result = LAB.ask(str(body.get("question") or ""))
                self._send_json(200, {"ok": True, "result": result, "state": LAB.snapshot()})
                return
            if path == "/api/multimodal/brief":
                LAB.regenerate_brief()
                self._send_json(200, {"ok": True, "state": LAB.snapshot()})
                return
            if path == "/api/multimodal/custody/verify":
                report = LAB.verify_custody()
                self._send_json(200, {"ok": report["ok"], "report": report, "state": LAB.snapshot()})
                return
            self._error(404, f"Unknown API route {path}.")
        except ValueError as exc:
            self._error(400, str(exc))
        except Exception as exc:
            self._error(500, f"Unexpected server error: {exc}")

    def _get_core_api(self, path: str, query: dict[str, list[str]]) -> None:
        if path == "/api/health":
            self._send_json(200, {"ok": True, "service": "case-link", "runtime": "Python core port + multimodal",
                                  "dataset": {"title": CORE.dataset["title"],
                                              "complaints": len(CORE.dataset["complaints"]),
                                              "files": len(core_port.dataset_files(CORE.dataset)),
                                              "ledgerRows": len(core_port._ledger_rows(CORE.dataset)),
                                              "today": CORE.dataset["today"]}})
            return
        if path == "/api/state":
            self._send_json(200, CORE.snapshot())
            return
        if path == "/api/export":
            network = (query.get("network") or [""])[0]
            by = (query.get("by") or [""])[0]
            try:
                self._send_json(200, CORE.export_case(network, exported_by=by))
            except ValueError as exc:
                self._error(400, str(exc))
            except RuntimeError as exc:
                self._error(400, str(exc))
            return
        self._error(404, f"Unknown API route {path}")

    def _post_core_api(self, path: str, body: dict[str, Any]) -> None:
        if path == "/api/link":
            self._send_json(200, CORE.run_link())
            return
        if path == "/api/reset":
            self._send_json(200, CORE.reset())
            return
        if path == "/api/decisions":
            try:
                snap = CORE.decide_claim(str(body.get("claimId") or ""), str(body.get("status") or ""),
                                         str(body.get("approver") or ""))
                self._send_json(200, snap)
            except ValueError as exc:
                self._error(400, str(exc))
            return
        if path == "/api/custody/verify":
            self._send_json(200, CORE.verify_custody())
            return
        self._error(404, f"Unknown API route {path}")

    def _get_api(self, path: str, query: dict[str, list[str]]) -> None:
        if path == "/api/multimodal/state":
            self._send_json(200, LAB.snapshot())
            return
        if path == "/api/multimodal/health":
            self._send_json(200, {"ok": True, "service": "case-link-evidence-lab", "ai": ai.ai_status(),
                                  "evidence": len(LAB.state["evidence"])})
            return
        if path == "/api/multimodal/export":
            by = (query.get("by") or [""])[0]
            self._send_json(200, LAB.export(exported_by=by))
            return
        if path.startswith("/api/multimodal/file/"):
            ev_id = unquote(path.rsplit("/", 1)[-1])
            hit = LAB.file_for(ev_id)
            if not hit:
                self._error(404, "Evidence file not found.")
                return
            fpath, ev = hit
            ctype = ev.get("mime") or mimetypes.guess_type(ev["name"])[0] or "application/octet-stream"
            self._serve_file(fpath, ctype)
            return
        self._error(404, f"Unknown API route {path}.")

    def _serve_web(self, path: str) -> None:
        if not WEB_ROOT.exists():
            self._send_json(200, {"ok": True, "note": "Flutter web build not found. Open /evidence.html for the Evidence Lab."})
            return
        rel = unquote(path)
        if rel in ("", "/"):
            rel = "/index.html"
        if ".." in rel:
            self._error(403, "Forbidden.")
            return
        segments = [s for s in rel.split("/") if s]
        target = WEB_ROOT.joinpath(*segments)
        if not target.exists() or not target.is_file():
            is_asset = rel.startswith("/assets/") or rel.endswith((".js", ".json", ".wasm", ".png", ".ico", ".ttf", ".css"))
            if is_asset:
                self._error(404, "Asset not found.")
                return
            target = WEB_ROOT / "index.html"
        if target.name == "index.html" and target.parent == WEB_ROOT:
            try:
                html = target.read_text(encoding="utf-8")
                html = self._inject_lab_link(html)
                body = html.encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(body)
                return
            except Exception:
                pass
        ctype = mimetypes.guess_type(target.name)[0] or "application/octet-stream"
        if target.suffix == ".js":
            ctype = "text/javascript; charset=utf-8"
        elif target.suffix == ".wasm":
            ctype = "application/wasm"
        elif target.suffix == ".json":
            ctype = "application/json; charset=utf-8"
        self._serve_file(target, ctype)

    def _inject_lab_link(self, html: str) -> str:
        fix = """
<script>
  (function () {
    function clearBoot() {
      var b = document.getElementById('boot');
      if (b && document.querySelector('flutter-view')) b.remove();
    }
    window.addEventListener('flutter-first-frame', clearBoot);
    var tries = 0;
    var timer = setInterval(function () {
      clearBoot();
      if (++tries > 40) clearInterval(timer);
    }, 500);
  })();
</script>"""
        link = """
<a href="/" style="position:fixed;right:14px;bottom:14px;z-index:2147483647;display:inline-flex;align-items:center;gap:8px;background:#000;color:#fff;border:1px solid #000;padding:10px 14px;font:600 11px/1 'JetBrains Mono',Consolas,monospace;letter-spacing:.8px;text-decoration:none;box-shadow:0 2px 0 #000;">
  CASE LINK · MULTIMODAL APP →
</a>"""
        if "CASE LINK · MULTIMODAL APP" not in html:
            html = html.replace("</body>", link + fix + "\n</body>")
        return html


def main() -> None:
    parser = argparse.ArgumentParser(description="Case Link Evidence Lab server")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--demo", action="store_true", help="Load the synthetic demo bundle if the lab is empty")
    parser.add_argument("--reset", action="store_true", help="Clear stored evidence before starting")
    args = parser.parse_args()

    if args.reset:
        LAB.reset()
    if args.demo and not LAB.state["evidence"]:
        added = LAB.add_demo_bundle()
        print(f"Loaded {added} demo evidence files.")
    status = ai.ai_status()
    httpd = ThreadingHTTPServer((args.host, args.port), Handler)
    print("Case Link Evidence Lab")
    print(f"  app:      http://{args.host}:{args.port}/")
    print(f"  lab:      http://{args.host}:{args.port}/evidence.html")
    print(f"  AI:       {'LIVE · ' + status['model'] if status['enabled'] else 'offline rules (' + status['reason'] + ')'}")
    print(f"  evidence: {len(LAB.state['evidence'])} files")
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping.")
    finally:
        httpd.server_close()


if __name__ == "__main__":
    main()
