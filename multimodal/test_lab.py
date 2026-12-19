"""Offline and mocked-AI checks for the Evidence Lab.

Run from the project root:
  python multimodal/test_lab.py
"""
from __future__ import annotations

import json
import os
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import ai  # noqa: E402
import core_port  # noqa: E402
import rules  # noqa: E402
import server  # noqa: E402


MOCK_ANALYSIS = {
    "summary": "Synthetic receipt: Rs 42,000 paid to UPI wealthgain.help@ybl.",
    "segments": [{"label": "OCR line 1", "text": "Paid to wealthgain.help@ybl amount Rs 42,000 from +91 98123 45670"}],
    "identifiers": [
        {"type": "upi", "value": "wealthgain.help@ybl", "quote": "Paid to wealthgain.help@ybl", "location": "OCR line 1"},
        {"type": "phone", "value": "+91 98123 45670", "quote": "from +91 98123 45670", "location": "OCR line 1"},
    ],
    "claims": [{
        "text": "Rs 42,000 was paid to UPI ID wealthgain.help@ybl.",
        "quote": "Paid to wealthgain.help@ybl amount Rs 42,000",
        "location": "OCR line 1",
        "confidence": 0.9,
    }],
    "riskFlags": [{"label": "Known mule UPI", "detail": "Matches synthetic NET-A.", "quote": "wealthgain.help@ybl"}],
    "followUps": ["Check the beneficiary account statement."],
}


class MockGemini(BaseHTTPRequestHandler):
    def log_message(self, *args):  # quiet
        pass

    def do_POST(self):  # noqa: N802
        length = int(self.headers.get("Content-Length") or "0")
        body = json.loads(self.rfile.read(length).decode("utf-8"))
        messages = body.get("messages") or []
        system = ""
        for m in messages:
            if m.get("role") == "system":
                content = m.get("content")
                if isinstance(content, str):
                    system = content
                elif isinstance(content, list):
                    system = " ".join(str(p.get("text", "")) for p in content if isinstance(p, dict))
                break
        if "forensic evidence reader" in system:
            payload = MOCK_ANALYSIS
        elif "case brief" in system:
            payload = {
                "text": "The receipt and the synthetic network both point to the same UPI ID.",
                "actions": ["Check the bank statement.", "Confirm the UPI ID with the victim."],
                "citations": [{"evidenceId": "EV-001", "location": "OCR line 1", "quote": "Paid to wealthgain.help@ybl"}],
            }
        else:
            payload = {
                "answer": "The receipt shows a payment to wealthgain.help@ybl.",
                "citations": [{"evidenceId": "EV-001", "location": "OCR line 1", "quote": "Paid to wealthgain.help@ybl"}],
            }
        out = json.dumps({"choices": [{"message": {"content": json.dumps(payload)}}]}).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)


class LabTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd = ThreadingHTTPServer(("127.0.0.1", 0), MockGemini)
        cls.port = cls.httpd.server_address[1]
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self._orig = (server.DATA_DIR, server.FILES_DIR, server.STATE_FILE)
        server.DATA_DIR = root
        server.FILES_DIR = root / "files"
        server.FILES_DIR.mkdir(parents=True, exist_ok=True)
        server.STATE_FILE = root / "state.json"
        os.environ.pop("OPENROUTER_API_KEY", None)
        os.environ.pop("OPENROUTER_BASE", None)
        ai.load_env = lambda: None  # do not pick up a local .env during tests
        self.lab = server.Lab()

    def tearDown(self):
        server.DATA_DIR, server.FILES_DIR, server.STATE_FILE = self._orig
        self.tmp.cleanup()

    def test_offline_demo_links_and_questions(self):
        added = self.lab.add_demo_bundle()
        self.assertEqual(added, 4)
        snap = self.lab.snapshot()
        self.assertEqual(snap["summary"]["evidence"], 4)
        self.assertGreaterEqual(snap["summary"]["networkLinks"], 10)
        self.assertIn("NET-A", snap["summary"]["networkIds"])
        self.assertIn("NET-C", snap["summary"]["networkIds"])
        self.assertEqual(snap["ranking"][0]["display"], "wealthgain.help@ybl")
        for q in ("Where did the money go?", "Which evidence links to a known network?",
                  "Which ID is strongest?", "What should I check next?"):
            result = self.lab.ask(q)
            self.assertEqual(result["mode"], "rules", q)
            self.assertTrue(result["citations"], q)
        report = self.lab.verify_custody()
        self.assertTrue(report["ok"], report["issues"])

    def test_ai_flow_claims_human_gate_and_export(self):
        os.environ["OPENROUTER_API_KEY"] = "test-key"
        os.environ["OPENROUTER_BASE"] = f"http://127.0.0.1:{self.port}/v1"
        ev = self.lab.add_evidence(name="receipt.png", mime="image/png", data=b"fake-png-bytes")
        self.assertEqual(ev["analysisMode"], "ai")
        self.assertEqual(len(ev["claims"]), 1)
        self.assertEqual(ev["claims"][0]["id"], "EV-001-CL1")
        self.assertTrue(any(i["origin"] == "ai" for i in ev["identifiers"]))
        self.assertTrue(any(i["type"] == "upi" for i in ev["identifiers"]))
        snap = self.lab.snapshot()
        self.assertEqual(snap["caseBrief"]["mode"], "ai")
        self.assertTrue(snap["caseBrief"]["citations"])
        ask = self.lab.ask("Where was the payment sent?")
        self.assertEqual(ask["mode"], "ai")
        self.assertTrue(ask["citations"])
        self.lab.decide("EV-001-CL1", "approved", "Inspector Rao")
        self.assertTrue(self.lab.verify_custody()["ok"])
        export = self.lab.export("Inspector Rao")
        self.assertEqual(export["decisions"]["EV-001-CL1"]["status"], "approved")
        self.assertEqual(export["exportedBy"], "Inspector Rao")
        self.assertEqual(export["manifest"][0]["sha256"], ev["sha256"])

    def test_ai_text_identifier_validation_drops_unknown_value(self):
        raw = {
            "summary": "Note",
            "segments": [{"label": "Line 1", "text": "Call me on +91 98123 45670 about the payment."}],
            "identifiers": [
                {"type": "phone", "value": "+91 98123 45670", "quote": "Call me on +91 98123 45670", "location": "Line 1"},
                {"type": "upi", "value": "invented@ybl", "quote": "invented@ybl", "location": "Line 1"},
            ],
            "claims": [],
        }
        clean, dropped = rules.sanitize_ai_analysis(raw, local_text="", kind="text", local_ids=[], local_context=[])
        values = [i["value"] for i in clean["identifiers"]]
        self.assertIn("9812345670", values)
        self.assertNotIn("invented@ybl", values)
        self.assertEqual(len(dropped), 1)

    def test_core_export_requires_an_approved_claim(self):
        svc = core_port.CoreService()
        svc.run_link()
        with self.assertRaises(RuntimeError):
            svc.export_case("NET-A")
        claim = next(c for c in svc.weaves["NET-A"]["claims"] if c.get("verified"))
        svc.decide_claim(claim["id"], "approved", "Inspector Rao")
        exported = svc.export_case("NET-A", "Inspector Rao")
        self.assertEqual(exported["exportedBy"], "Inspector Rao")
        statuses = {c["id"]: c["status"] for c in exported["case"]["claims"]}
        self.assertEqual(statuses[claim["id"]], "approved")

    def test_ai_failure_falls_back_to_offline_demo_text(self):
        os.environ["OPENROUTER_API_KEY"] = "test-key"
        os.environ["OPENROUTER_BASE"] = "http://127.0.0.1:9/v1"  # closed port
        profile = server.DEMO_PROFILES["sample_fraud_call.wav"]
        ev = self.lab.add_evidence(name="call.wav", mime="audio/wav", data=b"RIFFfake", demo_profile=profile, kind="audio")
        self.assertEqual(ev["analysisMode"], "demo-rules")
        self.assertEqual(ev["status"], "analyzed")
        self.assertIn("wealthgain.help@ybl", [i["value"] if i["type"] == "upi" else "" for i in ev["identifiers"]])
        self.assertTrue(ev["aiError"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
