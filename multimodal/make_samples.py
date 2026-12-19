"""Rebuild the synthetic demo media files for the Evidence Lab.

These files are synthetic and safe to share. The server can also start
without them; they only power the "Load demo bundle" button.
"""
from pathlib import Path

import fitz  # PyMuPDF

OUT = Path(__file__).resolve().parent / "samples"


def make_receipt() -> None:
    doc = fitz.open()
    page = doc.new_page(width=640, height=900)
    page.draw_rect(fitz.Rect(24, 24, 616, 876), color=(0, 0, 0), width=2)
    y = 70
    lines = [
        ("PAYMENT SUCCESSFUL", 24),
        ("SYNTHETIC DEMO RECEIPT", 11),
        ("", 10),
        ("Paid to: wealthgain.help@ybl", 15),
        ("Amount: Rs 42,000", 15),
        ("UTR: UTRDEMO8891", 13),
        ("Date: 2026-12-01", 13),
        ("Caller ID: +91 98123 45670", 13),
        ("App link: fastprofit-invest.xyz", 13),
        ("Note: Investment plan deposit", 13),
        ("", 10),
        ("Beneficiary account: 50100234567891", 13),
        ("Bank: Quick Trade Services", 13),
        ("", 10),
        ("Helpline printed on page: 1930", 11),
    ]
    for text, size in lines:
        if text:
            page.insert_text((58, y), text, fontsize=size, fontname="hebo" if size > 14 else "helv", color=(0, 0, 0))
        y += size + 26
    pix = page.get_pixmap(matrix=fitz.Matrix(1.4, 1.4), alpha=False)
    OUT.mkdir(parents=True, exist_ok=True)
    pix.save(str(OUT / "sample_payment_receipt.png"))
    doc.close()


def make_statement() -> None:
    doc = fitz.open()
    page = doc.new_page(width=595, height=842)
    y = 64
    lines = [
        "BANK STATEMENT - SYNTHETIC DEMO",
        "Account holder: Quick Trade Services",
        "Account number: 50100234567891",
        "Statement period: 2026-12-01 to 2026-12-10",
        "",
        "Date        Particulars                              Amount (INR)",
        "2026-12-01  IMPS credit from VICTIM-C01             42,000",
        "2026-12-04  IMPS credit from VICTIM-C04             30,000",
        "2026-12-06  UPI credit wealthgain.help@ybl          22,000",
        "2026-12-08  RTGS debit to 88001122334455            4,10,000",
        "            Rapid Cash Traders (settlement)",
        "2026-12-10  IMPS debit to 62009988776655            1,20,000",
        "            Commission payout",
        "",
        "Report fraud on the 1930 helpline or cybercrime.gov.in.",
    ]
    for text in lines:
        if text:
            page.insert_text((48, y), text, fontsize=11, fontname="cour", color=(0, 0, 0))
        y += 28
    doc.save(str(OUT / "sample_bank_statement.pdf"))
    doc.close()


def make_follow_up() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    text = (
        "Follow-up complaint note (synthetic)\n"
        "The same person messaged me on WhatsApp from +91 76543 21098.\n"
        "They asked me to pay a task fee to UPI ID taskearn.pay@okaxis.\n"
        "I also sent USDT to wallet TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE.\n"
        "The task page was on IP address 103.45.67.89.\n"
        "I reported the matter on the 1930 helpline.\n"
    )
    (OUT / "sample_follow_up.txt").write_text(text, encoding="utf-8")


if __name__ == "__main__":
    make_receipt()
    make_statement()
    make_follow_up()
    print("Samples written to", OUT)
