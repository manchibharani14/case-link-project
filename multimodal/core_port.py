"""Python port of the Case Link Dart rules for the local server.

It rebuilds the same 50 synthetic complaints and the same snapshot shape that
the Flutter app expects: overview, networks, account ranking, case files,
dashed leads, decisions, custody log and export. This lets the original
Flutter screens keep working with one local server even when the Dart SDK is
not installed.
"""
from __future__ import annotations

import hashlib
import json
import re
from datetime import datetime, timedelta, timezone
from typing import Any

try:
    from . import rules
except ImportError:
    import rules  # type: ignore

GENESIS = "0" * 64

NAMES = [
    'Aarav Sharma', 'Priya Nair', 'Rohan Verma', 'Sneha Iyer', 'Vikram Singh',
    'Ananya Das', 'Karthik Reddy', 'Meera Joshi', 'Arjun Mehta', 'Divya Rao',
    'Sandeep Yadav', 'Pooja Kulkarni', 'Rahul Gupta', 'Kavya Menon',
    'Imran Shaikh', 'Neha Mishra', 'Suresh Patil', 'Ritu Bansal', 'Amit Chauhan',
    'Lakshmi Pillai', 'Manoj Tiwari', 'Farah Khan', 'Deepak Kumar', 'Anjali Sahu',
    'Nikhil Jain', 'Swati Deshmukh', 'Harish Gowda', 'Rekha Devi', 'Gaurav Bhatt',
    'Shruti Kapoor', 'Ajay Rathore', 'Nandini Shetty', 'Prakash Jha', 'Salma Begum',
    'Ritesh Pandey', 'Geeta Thakur', 'Varun Malhotra', 'Asha Kumari', 'Yash Agarwal',
    'Bhavna Shah', 'Dinesh Rawat', 'Isha Chatterjee', 'Mohit Sinha', 'Tara Menon',
    'Kiran Bedi', 'Sahil Arora', 'Nandita Roy', 'Vinod Prasad', 'Zoya Ansari',
    'Om Prakash',
]
PLACES = [
    ['Mumbai', 'Maharashtra'], ['Pune', 'Maharashtra'], ['New Delhi', 'Delhi'],
    ['Lucknow', 'Uttar Pradesh'], ['Jaipur', 'Rajasthan'], ['Patna', 'Bihar'],
    ['Hyderabad', 'Telangana'], ['Bengaluru', 'Karnataka'], ['Chennai', 'Tamil Nadu'],
    ['Kolkata', 'West Bengal'], ['Ahmedabad', 'Gujarat'], ['Bhopal', 'Madhya Pradesh'],
    ['Kochi', 'Kerala'], ['Chandigarh', 'Punjab'], ['Bhubaneswar', 'Odisha'],
    ['Guwahati', 'Assam'],
]
TYPE_LABEL = {
    'phone': 'Phone', 'upi': 'UPI ID', 'account': 'Account', 'domain': 'Domain',
    'wallet': 'Wallet', 'ip': 'IP address',
}
TYPE_ORDER = {'phone': 0, 'upi': 1, 'account': 2, 'wallet': 3, 'domain': 4, 'ip': 5}
HARD_TYPES = {'phone', 'upi', 'account', 'wallet'}
TODAY = '2026-12-14'
STOP_WORDS = {
    'the', 'a', 'an', 'to', 'of', 'and', 'in', 'on', 'was', 'were', 'is', 'are',
    'my', 'i', 'me', 'for', 'with', 'that', 'this', 'it', 'at', 'by', 'from',
    'as', 'be', 'has', 'have', 'had', 'they', 'them', 'their', 'not', 'after',
    'but', 'or', 'so', 'we', 'he', 'she', 'his', 'her', 'you', 'your', 'our',
    'all', 'also', 'then', 'than', 'when', 'who', 'which', 'what', 'into',
    'about', 'asked', 'told', 'said', 'very', 'more', 'one', 'two', 'there',
    'complaint', 'complaints', 'cyber', 'crime', 'portal', 'complainant',
    'incident', 'reported', 'report', 'matter', 'helpline', 'rs', 'rupees',
    'money', 'paid', 'pay', 'payment', 'payments', 'sent', 'send', 'transferred',
    'transfer', 'account', 'upi', 'number', 'phone', 'call', 'called',
    'received', 'realised', 'realized', 'fraud', 'fraudster',
}


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat(timespec='seconds').replace('+00:00', 'Z')


def sha256_hex(text: str) -> str:
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def fmt_inr(value: int) -> str:
    s = str(abs(int(value)))
    neg = value < 0
    if len(s) <= 3:
        out = s
    else:
        last3 = s[-3:]
        rest = s[:-3]
        groups = []
        while len(rest) > 2:
            groups.insert(0, rest[-2:])
            rest = rest[:-2]
        if rest:
            groups.insert(0, rest)
        out = ','.join(groups) + ',' + last3
    return ('-' if neg else '') + 'Rs ' + out


def dart_round(x: float) -> int:
    return int(x + 0.5) if x >= 0 else -int(-x + 0.5)


def round1(x: float) -> float:
    return dart_round(x * 10) / 10.0


def display_id(t: str, value: str) -> str:
    if t == 'phone' and len(value) == 10:
        return f'+91 {value[:5]} {value[5:]}'
    return value


def line_supports(line: str, must: str) -> bool:
    l = line.lower()
    m = must.lower().strip()
    if not m:
        return True
    if m in l:
        return True
    squash = lambda s: re.sub(r'[^a-z0-9]', '', s.lower())
    ms = squash(m)
    return (not ms) or (ms in squash(l))


def _iso(d: datetime) -> str:
    return d.strftime('%Y-%m-%d')


def _filed_date(i: int) -> str:
    return _iso(datetime(2026, 11, 2) + timedelta(days=(i * 5) % 40))


def _evidence(file_id: str, name: str, content: str) -> dict[str, Any]:
    return {
        'id': file_id,
        'name': name,
        'content': content,
        'sha256': sha256_hex(content),
    }


def _complaint(cid: str, idx: int, date: str, amount: int, lines: list[str], files: list[dict[str, Any]], scam_label: str | None = None) -> dict[str, Any]:
    return {
        'id': cid,
        'victimName': NAMES[idx % len(NAMES)] if idx < 50 else f'Complainant {cid}',
        'district': PLACES[idx % len(PLACES)][0],
        'state': PLACES[idx % len(PLACES)][1],
        'filedAt': date,
        'amountLost': amount,
        'files': files,
        'scamLabel': scam_label,
    }


def build_dataset() -> dict[str, Any]:
    complaints: list[dict[str, Any]] = []
    ledger: list[str] = ['txn_id,date,from_account,to_account,amount_inr,mode,note']
    txn = 1

    def next_txn() -> str:
        nonlocal txn
        v = f'TXN{txn:04d}'
        txn += 1
        return v

    fake_helpline = '91234 50000'
    victim_own = '90000 12345'

    # ---------------- Network A: fake investment app (18 complaints)
    a_phone = '+91 98123 45670'
    a_second = '97321 45678'
    a_upi = 'wealthgain.help@ybl'
    a_account = '50100234567891'
    a_domain = 'fastprofit-invest.xyz'
    a_amounts = [42000, 18000, 75000, 30000, 125000, 22000, 56000, 98000, 15000,
                 210000, 64000, 38000, 85000, 110000, 27000, 45000, 160000, 72000]
    for k in range(18):
        idx = k
        cid = f'C{idx + 1:02d}'
        amount = a_amounts[k]
        account_part = dart_round(amount * 0.6)
        date = _filed_date(idx)
        lines = [
            'Complaint to Cyber Crime Portal',
            f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
            f'Date of incident: {date}',
            'I saw an online ad for an investment app that promised daily returns.',
            f'I downloaded the app from {a_domain} and joined a members group.',
            f'I was told to deposit money through UPI ID {a_upi}.',
            f'I transferred Rs {fmt_inr(amount)[3:]} to UPI {a_upi} for an investment plan.',
            f'The caller from {a_phone} promised a 30 percent return in 7 days.',
            f'I sent Rs {fmt_inr(account_part)[3:]} to account no {a_account} of Quick Trade Services.',
            'After the deposits the app stopped working and the phone was switched off.',
        ]
        if k == 9:
            lines.append(f'A second person called from {a_second} to ask for more charges.')
        if k == 11:
            lines.append(f'My registered mobile number is {victim_own}.')
        if k in (1, 6, 13, 16):
            lines.append(f'The app page listed a refund helpline {fake_helpline}.')
        lines.append('I reported the matter on the 1930 helpline.')
        files = [_evidence(f'{cid}/complaint.txt', 'complaint.txt', '\n'.join(lines))]
        if k % 3 == 0:
            ocr = '\n'.join([
                'Payment screenshot text (OCR)',
                'Payment successful',
                f'Paid to: {a_upi}',
                f'Amount: Rs {fmt_inr(account_part)[3:]}',
                f'Ref: UTR{cid}8891',
            ])
            files.append(_evidence(f'{cid}/screenshot_ocr.txt', 'screenshot_ocr.txt', ocr))
        complaints.append(_complaint(cid, idx, date, amount, lines, files, 'Fake investment app'))
        ledger.append(f'{next_txn()},{date},VICTIM-{cid},{a_account},{account_part},IMPS,Victim payment {cid}')

    a_benef1 = '88001122334455'
    a_benef2 = '62009988776655'
    a_benef3 = '77003344556677'
    ledger.append(f'{next_txn()},2026-12-08,{a_account},{a_benef1},410000,RTGS,Settlement to Rapid Cash Traders')
    ledger.append(f'{next_txn()},2026-12-10,{a_account},{a_benef2},120000,IMPS,Commission payout')
    ledger.append(f'{next_txn()},2026-12-11,{a_benef1},{a_benef3},300000,IMPS,Onward transfer to Ganga Finvest')

    # ---------------- Network B: digital arrest call (14 complaints)
    b_phone = '+91 87654 32109'
    b_upi = 'courier.clearance@paytm'
    b_account = '30456789123456'
    b_domain = 'post-verify.in'
    b_benef = '55001234987654'
    b_amounts = [150000, 80000, 250000, 60000, 120000, 95000, 40000, 175000, 50000,
                 110000, 65000, 200000, 70000, 90000]
    for k in range(14):
        idx = 18 + k
        cid = f'C{idx + 1:02d}'
        amount = b_amounts[k]
        account_part = dart_round(amount * 0.7)
        date = _filed_date(idx)
        lines = [
            'Complaint to Cyber Crime Portal',
            f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
            f'Date of incident: {date}',
            f'I received a call from {b_phone}. The caller said a parcel in my name was held by customs.',
            'The call was moved to a video call with an officer who showed an identity card.',
            'The officer said a money laundering case is filed and asked me not to tell anyone.',
            f'I was told to transfer funds for verification to UPI ID {b_upi}.',
            f'I transferred Rs {fmt_inr(amount)[3:]} to UPI {b_upi} for the verification.',
            f'I sent Rs {fmt_inr(account_part)[3:]} to account no {b_account} of the clearance cell.',
            f'I was asked to open {b_domain} and upload my identity documents.',
        ]
        if k in (1, 8):
            lines.append(f'The notice printed a helpline {fake_helpline} for urgent help.')
        lines.append('I realised it was a fraud and called the 1930 helpline.')
        files = [_evidence(f'{cid}/complaint.txt', 'complaint.txt', '\n'.join(lines))]
        complaints.append(_complaint(cid, idx, date, amount, lines, files, 'Digital arrest call'))
        ledger.append(f'{next_txn()},{date},VICTIM-{cid},{b_account},{account_part},IMPS,Victim payment {cid}')
    ledger.append(f'{next_txn()},2026-12-09,{b_account},{b_benef},830000,RTGS,Transfer to Global Secure Vault')

    # ---------------- Network C: task-job scam (12 complaints)
    c_phone = '+91 76543 21098'
    c_upi = 'taskearn.pay@okaxis'
    c_account = '11223344556677'
    c_wallet = 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE'
    c_ip = '103.45.67.89'
    c_benef = '99008877665544'
    c_amounts = [12000, 25000, 9000, 48000, 15000, 30000, 18000, 22000, 9500, 36000, 14000, 27000]
    for k in range(12):
        idx = 32 + k
        cid = f'C{idx + 1:02d}'
        amount = c_amounts[k]
        account_part = dart_round(amount * 0.55)
        date = _filed_date(idx)
        lines = [
            'Complaint to Cyber Crime Portal',
            f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
            f'Date of incident: {date}',
            f'I got a WhatsApp message from {c_phone} offering a part time job.',
            'The task was to like videos on a website and earn a small commission.',
            'After a few small payouts they asked me to join a prepaid task plan.',
            f'I paid Rs {fmt_inr(amount)[3:]} to UPI ID {c_upi} for the prepaid plan.',
            f'They also asked me to send USDT to wallet {c_wallet} for a bigger task.',
            f'I sent Rs {fmt_inr(account_part)[3:]} to account no {c_account} for the last task.',
            f'The task website was hosted on IP address {c_ip}.',
        ]
        if k == 4:
            lines.append(f'Their page listed a refund helpline {fake_helpline}.')
        lines.append('They stopped replying and removed me from the group.')
        lines.append('I reported the incident on the 1930 helpline.')
        files = [_evidence(f'{cid}/complaint.txt', 'complaint.txt', '\n'.join(lines))]
        complaints.append(_complaint(cid, idx, date, amount, lines, files, 'Task-job scam'))
        ledger.append(f'{next_txn()},{date},VICTIM-{cid},{c_account},{account_part},IMPS,Victim payment {cid}')
    ledger.append(f'{next_txn()},2026-12-07,{c_account},{c_benef},130000,IMPS,Transfer to Star Digital Services')

    # ---------------- Unlinked complaints C45..C50
    def plain(cid: str, idx: int, date: str, amount: int, lines: list[str]) -> dict[str, Any]:
        files = [_evidence(f'{cid}/complaint.txt', 'complaint.txt', '\n'.join(lines))]
        c = _complaint(cid, idx, date, amount, lines, files, None)
        c['victimName'] = f'Complainant {cid}'
        return c

    idx = 44
    date = _filed_date(idx)
    lines = [
        'Complaint to Cyber Crime Portal',
        f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
        f'Date of incident: {date}',
        f'A man called from {a_second} and offered a senior citizen savings plan.',
        'He asked me to pay a joining fee of Rs 11,000 through a payment link.',
        'I paid Rs 11,000 through UPI ID senior.savings@okicici.',
        'He stopped answering calls after the payment.',
        'I reported the matter on the 1930 helpline.',
    ]
    complaints.append(plain('C45', idx, date, 11000, lines))

    idx = 45
    date = _filed_date(idx)
    lines = [
        'Complaint to Cyber Crime Portal',
        f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
        f'Date of incident: {date}',
        'I received a call saying a parcel in my name was held by customs.',
        'The call was moved to a video call with an officer who showed an identity card.',
        'The officer said a money laundering case is filed and asked me not to tell anyone.',
        'I was told to transfer funds for verification to a private bank account.',
        'I transferred Rs 45,000 to UPI ID quick.verify@fbl for the verification.',
        'I realised it was a fraud and called the 1930 helpline.',
    ]
    complaints.append(plain('C46', idx, date, 45000, lines))

    idx = 46
    date = _filed_date(idx)
    lines = [
        'Complaint to Cyber Crime Portal',
        f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
        f'Date of incident: {date}',
        'I applied for a personal loan through an app shared on a chat group.',
        'The agent asked for a processing fee of Rs 8,500 before the loan.',
        'I paid Rs 8,500 to UPI ID instantloan.desk@ybl.',
        'The loan never came and the agent blocked my chat.',
        f'The website listed a customer care helpline {fake_helpline}.',
        'I reported the incident on the 1930 helpline.',
    ]
    complaints.append(plain('C47', idx, date, 8500, lines))

    idx = 47
    date = _filed_date(idx)
    lines = [
        'Complaint to Cyber Crime Portal',
        f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
        f'Date of incident: {date}',
        'I got a message that my electricity connection would be cut at night.',
        'The sender asked me to call 9900112233 and update my bill payment.',
        'I paid Rs 6,400 to UPI ID bijli.urgent@paytm through a link.',
        'Later I checked the official portal cybercrime.gov.in for help.',
        'I reported the incident on the 1930 helpline.',
    ]
    complaints.append(plain('C48', idx, date, 6400, lines))

    idx = 48
    date = _filed_date(idx)
    lines = [
        'Complaint to Cyber Crime Portal',
        f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
        f'Date of incident: {date}',
        'I got a fake KYC update message with a link to a payment page.',
        'I entered my details and Rs 19,000 left my bank account.',
        f'The caller knew my number {victim_own} and asked me to keep quiet.',
        'The money went to UPI ID kyc.update.help@oksbi.',
        'I reported the incident on the 1930 helpline.',
    ]
    complaints.append(plain('C49', idx, date, 19000, lines))

    idx = 49
    date = _filed_date(idx)
    lines = [
        'Complaint to Cyber Crime Portal',
        f'Complainant: {NAMES[idx % len(NAMES)]}, {PLACES[idx % len(PLACES)][0]}, {PLACES[idx % len(PLACES)][1]}',
        f'Date of incident: {date}',
        'A buyer on a classifieds site offered to pay extra for my used laptop.',
        'He sent a fake payment screenshot and asked me to return the extra amount.',
        'I transferred Rs 23,500 to UPI ID refund.buyer@ibl by mistake.',
        'After that the buyer deleted his profile.',
        'I reported the incident on the 1930 helpline.',
    ]
    complaints.append(plain('C50', idx, date, 23500, lines))

    ledger_file = _evidence('ledger/ledger.csv', 'ledger.csv', '\n'.join(ledger))
    return {
        'title': 'Synthetic complaints (50)',
        'today': TODAY,
        'complaints': complaints,
        'ledgerFile': ledger_file,
    }


def dataset_files(ds: dict[str, Any]) -> list[dict[str, Any]]:
    out: list[dict[str, Any]] = []
    for c in ds['complaints']:
        out.extend(c['files'])
    out.append(ds['ledgerFile'])
    return out


def dataset_registry(ds: dict[str, Any]) -> dict[str, dict[str, Any]]:
    return {f['id']: f for f in dataset_files(ds)}


def _ledger_rows(ds: dict[str, Any]) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    lines = ds['ledgerFile']['content'].split('\n')
    for i, line in enumerate(lines):
        line = line.strip()
        if not line or i == 0:
            continue
        parts = line.split(',')
        if len(parts) < 6:
            continue
        rows.append({
            'line': i + 1,
            'txnId': parts[0],
            'date': parts[1],
            'from': parts[2],
            'to': parts[3],
            'amount': int(parts[4]) if parts[4].isdigit() else 0,
            'mode': parts[5],
            'note': ','.join(parts[6:]) if len(parts) > 6 else '',
        })
    return rows


def _extract_all(ds: dict[str, Any]) -> tuple[list[dict[str, Any]], dict[str, list[dict[str, Any]]]]:
    occs: list[dict[str, Any]] = []
    by_id: dict[str, list[dict[str, Any]]] = {}
    for c in ds['complaints']:
        for f in c['files']:
            usable, ignored = rules.extract_identifiers(f['content'])
            by_id.setdefault(c['id'], [])
            for item in usable + ignored:
                line_no = int(str(item.get('location', 'line 0')).split()[-1])
                o = {
                    'complaintId': c['id'],
                    'type': item['type'],
                    'value': item['value'],
                    'raw': item.get('raw', item['value']),
                    'fileId': f['id'],
                    'fileName': f['name'],
                    'line': line_no,
                    'lineText': item.get('quote', ''),
                    'ignored': bool(item.get('reason')),
                    'ignoreReason': item.get('reason'),
                }
                occs.append(o)
                by_id[c['id']].append(o)
    return occs, by_id


def _citation_for_occ(registry: dict[str, dict[str, Any]], o: dict[str, Any]) -> dict[str, Any]:
    f = registry[o['fileId']]
    return {
        'fileId': o['fileId'],
        'fileLabel': o['fileName'],
        'line': o['line'],
        'quote': o['lineText'],
        'fileSha256': f['sha256'],
        'complaintId': o['complaintId'],
    }


def _citation_at(registry: dict[str, dict[str, Any]], file_id: str, line_no: int, complaint_id: str = '') -> dict[str, Any]:
    f = registry[file_id]
    lines = f['content'].split('\n')
    return {
        'fileId': file_id,
        'fileLabel': f['name'],
        'line': line_no,
        'quote': lines[line_no - 1].strip(),
        'fileSha256': f['sha256'],
        'complaintId': complaint_id,
    }


def _find_citation(registry: dict[str, dict[str, Any]], file_id: str, must: str) -> dict[str, Any] | None:
    f = registry.get(file_id)
    if not f:
        return None
    for i, line in enumerate(f['content'].split('\n')):
        if line_supports(line, must):
            slash = file_id.find('/')
            cid = file_id[:slash] if slash > 0 else ''
            return _citation_at(registry, file_id, i + 1, cid)
    return None


def _verify_claim(claim: dict[str, Any], registry: dict[str, dict[str, Any]]) -> list[str]:
    issues: list[str] = []
    cited_lines: list[str] = []
    if not claim['citations']:
        issues.append(f"Claim {claim['id']} has no citations.")
    for c in claim['citations']:
        f = registry.get(c['fileId'])
        if not f:
            issues.append(f"{claim['id']}: Source file {c['fileId']} is not in the manifest.")
            continue
        lines = f['content'].split('\n')
        if c['line'] < 1 or c['line'] > len(lines):
            issues.append(f"{claim['id']}: Cited line {c['line']} is outside {c['fileId']} ({len(lines)} lines).")
            continue
        actual = lines[c['line'] - 1]
        q = c['quote'].strip()
        if q and not line_supports(actual, q):
            issues.append(f"{claim['id']}: Quote does not match line {c['line']} of {c['fileId']}.")
        cited_lines.append(actual)
    for must in claim['mustContain']:
        if not any(line_supports(line, must) for line in cited_lines):
            issues.append(f"{claim['id']}: none of the cited lines contains \"{must}\".")
    return issues


def _script_tokens(text: str) -> set[str]:
    words = re.split(r'[^a-z]+', rules.normalize_digits(text.lower()))
    return {w for w in words if len(w) >= 4 and w not in STOP_WORDS}


def _rank_accounts(network_id: str, cited_accounts: set[str], member_occs: list[dict[str, Any]], ds: dict[str, Any]) -> list[dict[str, Any]]:
    rows = _ledger_rows(ds)
    accounts: dict[str, list[dict[str, Any]]] = {}
    for row in rows:
        if 9 <= len(row['from']) <= 18:
            accounts.setdefault(row['from'], []).append(row)
        if 9 <= len(row['to']) <= 18:
            accounts.setdefault(row['to'], []).append(row)
    victims_by_account: dict[str, set[str]] = {}
    for o in member_occs:
        if o['ignored'] or o['type'] != 'account':
            continue
        victims_by_account.setdefault(o['value'], set()).add(o['complaintId'])

    hop: dict[str, int] = {a: 0 for a in cited_accounts}
    reached_from: dict[str, list[str]] = {}
    queue = list(cited_accounts)
    qi = 0
    while qi < len(queue):
        current = queue[qi]
        qi += 1
        current_hop = hop[current]
        if current_hop >= 3:
            continue
        for row in rows:
            if row['from'] != current:
                continue
            to = row['to']
            if not (9 <= len(to) <= 18):
                continue
            if to in hop:
                if hop[to] == current_hop + 1 and current not in reached_from.get(to, []):
                    reached_from.setdefault(to, []).append(current)
                continue
            hop[to] = current_hop + 1
            reached_from[to] = [current]
            queue.append(to)

    today = datetime.strptime(ds['today'], '%Y-%m-%d')
    scores: list[dict[str, Any]] = []
    for account, h in hop.items():
        txs = accounts.get(account, [])
        credit_rows = [t for t in txs if t['to'] == account]
        debit_rows = [t for t in txs if t['from'] == account]
        inflow = sum(t['amount'] for t in credit_rows)
        outflow = sum(t['amount'] for t in debit_rows)
        balance_left = inflow - outflow
        victims = victims_by_account.get(account, set())
        last_activity = ''
        for t in txs:
            if not last_activity or t['date'] > last_activity:
                last_activity = t['date']
        days_since = 999
        if last_activity:
            try:
                days_since = max(0, (today - datetime.strptime(last_activity, '%Y-%m-%d')).days)
            except ValueError:
                pass
        if not last_activity:
            recency_pts, recency_detail = 0.0, 'No ledger activity found'
        elif days_since <= 3:
            recency_pts, recency_detail = 30.0, f'Last activity {last_activity} ({days_since} days ago)'
        elif days_since <= 7:
            recency_pts, recency_detail = 26.0, f'Last activity {last_activity} ({days_since} days ago)'
        elif days_since <= 14:
            recency_pts, recency_detail = 20.0, f'Last activity {last_activity} ({days_since} days ago)'
        elif days_since <= 30:
            recency_pts, recency_detail = 13.0, f'Last activity {last_activity} ({days_since} days ago)'
        elif days_since <= 60:
            recency_pts, recency_detail = 6.0, f'Last activity {last_activity} ({days_since} days ago)'
        else:
            recency_pts, recency_detail = 0.0, f'Last activity {last_activity} ({days_since} days ago)'
        left_clamped = max(0, balance_left)
        left_pts = (min(left_clamped, 500000) / 500000) * 25
        left_detail = f'{fmt_inr(balance_left)} may be left (inflow {fmt_inr(inflow)} minus outflow {fmt_inr(outflow)})'
        victim_pts = (min(max(len(victims), 0), 15) / 15) * 30
        victim_detail = 'No complaint names this account directly' if not victims else f'{len(victims)} complaints name this account'
        volume_pts = (min(max(inflow, 0), 1000000) / 1000000) * 15
        volume_detail = f'{fmt_inr(inflow)} credited in {len(credit_rows)} transfers'
        parts = [
            {'label': 'Recency', 'points': recency_pts, 'maxPoints': 30.0, 'detail': recency_detail},
            {'label': 'Money possibly left', 'points': left_pts, 'maxPoints': 25.0, 'detail': left_detail},
            {'label': 'Victims', 'points': victim_pts, 'maxPoints': 30.0, 'detail': victim_detail},
            {'label': 'Volume', 'points': volume_pts, 'maxPoints': 15.0, 'detail': volume_detail},
        ]
        score = round1(sum(p['points'] for p in parts))
        scores.append({
            'account': account, 'networkId': network_id, 'score': score, 'rank': 0, 'parts': parts,
            'victims': len(victims), 'credits': len(credit_rows), 'debits': len(debit_rows),
            'inflow': inflow, 'outflow': outflow, 'balanceLeft': balance_left,
            'lastActivity': last_activity, 'daysSinceLast': days_since, 'hop': h,
            'reachedFrom': reached_from.get(account, []), 'citedByVictims': account in cited_accounts,
        })
    scores.sort(key=lambda s: (-s['score'], s['account']))
    for i, s in enumerate(scores):
        s['rank'] = i + 1
    return scores


def _weave(network: dict[str, Any], ds: dict[str, Any], occs: list[dict[str, Any]], registry: dict[str, dict[str, Any]]) -> dict[str, Any]:
    letter = network['id'].replace('NET-', '')
    claim_seq = 0

    def next_claim_id() -> str:
        nonlocal claim_seq
        claim_seq += 1
        return f'CLM-{letter}-{claim_seq:02d}'

    claims: list[dict[str, Any]] = []
    corrections: list[dict[str, Any]] = []
    rejected_drafts = 0

    def cite_occ(o: dict[str, Any]) -> dict[str, Any]:
        return _citation_for_occ(registry, o)

    def citations_for(g: dict[str, Any], max_n: int = 3) -> list[dict[str, Any]]:
        out: list[dict[str, Any]] = []
        seen: set[str] = set()
        for o in g['_occs']:
            if o['complaintId'] in seen:
                continue
            seen.add(o['complaintId'])
            out.append(cite_occ(o))
            if len(out) >= max_n:
                break
        return out

    shared = sorted(network['shared'], key=lambda g: (-g['support'], TYPE_ORDER.get(g['type'], 9)))
    for g in shared:
        n = g['support']
        t = g['type']
        texts = {
            'phone': f"{n} complaints name phone {g['display']} as the caller or contact.",
            'upi': f"{n} complaints name UPI ID {g['value']} as the collection handle.",
            'account': f"{n} complaints name account {g['value']} for transfers.",
            'wallet': f"{n} complaints name wallet {g['value']} for crypto payments.",
            'domain': f"{n} complaints name website {g['value']}.",
            'ip': f"{n} complaints name IP address {g['value']}.",
        }
        cid = next_claim_id()
        claim = {
            'id': cid, 'networkId': network['id'], 'kind': f'link_{t}', 'text': texts.get(t, ''),
            'citations': citations_for(g), 'mustContain': [g['value']], 'verified': False,
        }
        claim['verified'] = not _verify_claim(claim, registry)
        claims.append(claim)

    rows = _ledger_rows(ds)
    rows_by_id = {r['txnId']: r for r in rows}
    ledger_file = ds['ledgerFile']

    def cite_ledger_row(r: dict[str, Any]) -> dict[str, Any]:
        lines = ledger_file['content'].split('\n')
        return {
            'fileId': ledger_file['id'], 'fileLabel': ledger_file['name'], 'line': r['line'],
            'quote': lines[r['line'] - 1].strip(), 'fileSha256': ledger_file['sha256'], 'complaintId': '',
        }

    account_pool = [a for a in network['accounts'] if a['debits'] > 0]
    account_pool.sort(key=lambda a: -a['inflow'])
    if account_pool:
        account = account_pool[0]
        out_rows = sorted([r for r in rows if r['from'] == account['account']], key=lambda r: -r['amount'])
        in_rows = [r for r in rows if r['to'] == account['account']]
        if out_rows and in_rows:
            top = out_rows[0]
            first_credit = in_rows[0]
            cid = next_claim_id()
            text = (f"Ledger shows account {account['account']} received {fmt_inr(account['inflow'])} in {account['credits']} credits "
                    f"and sent {fmt_inr(account['outflow'])} onward, including {fmt_inr(top['amount'])} to account {top['to']}.")
            must = [first_credit['txnId'], top['txnId']]
            wrong = {
                'fileId': ledger_file['id'], 'fileLabel': ledger_file['name'], 'line': 1,
                'quote': ledger_file['content'].split('\n')[0].strip(), 'fileSha256': ledger_file['sha256'], 'complaintId': '',
            }
            draft0 = {'id': cid, 'networkId': network['id'], 'kind': 'money_flow', 'text': text,
                      'citations': [wrong, cite_ledger_row(top)], 'mustContain': must, 'verified': False}
            rejected = _verify_claim(draft0, registry)
            if rejected:
                rejected_drafts += 1
                correct = cite_ledger_row(rows_by_id.get(first_credit['txnId'], first_credit))
                fixed = {**draft0, 'citations': [correct, cite_ledger_row(top)]}
                recheck = _verify_claim(fixed, registry)
                corrections.append({
                    'claimId': cid, 'rejectedBecause': rejected[0],
                    'fix': f"Retried with {ledger_file['name']} line {correct['line']} ({first_credit['txnId']}).",
                })
                fixed['verified'] = not recheck
                claims.append(fixed)
            else:
                draft0['verified'] = True
                claims.append(draft0)

    by_id = {c['id']: c for c in ds['complaints']}
    members = sorted([by_id[i] for i in network['complaintIds'] if i in by_id], key=lambda c: c['filedAt'])
    timeline: list[dict[str, Any]] = []
    if members:
        first, last = members[0], members[-1]
        first_cite = _find_citation(registry, first['files'][0]['id'], 'Date of incident')
        timeline.append({
            'date': first['filedAt'], 'title': 'First complaint filed',
            'detail': f"{first['id']} — {first['victimName']}, {first['district']}. Reported loss {fmt_inr(first['amountLost'])}.",
            'citations': [first_cite] if first_cite else [],
        })
        last_cite = _find_citation(registry, last['files'][0]['id'], 'Date of incident')
        timeline.append({
            'date': last['filedAt'], 'title': 'Latest complaint filed',
            'detail': f"{last['id']} — {last['victimName']}, {last['district']}. Reported loss {fmt_inr(last['amountLost'])}.",
            'citations': [last_cite] if last_cite else [],
        })
        net_accounts = {a['account'] for a in network['accounts']}
        credits = sorted([r for r in rows if r['to'] in net_accounts], key=lambda r: r['date'])
        if credits:
            c = credits[0]
            timeline.append({
                'date': c['date'], 'title': 'First ledger credit to a flagged account',
                'detail': f"{fmt_inr(c['amount'])} credited to account {c['to']} ({c['txnId']}).",
                'citations': [cite_ledger_row(c)],
            })
        debits = sorted([r for r in rows if r['from'] in net_accounts], key=lambda r: -r['amount'])
        if debits:
            d = debits[0]
            timeline.append({
                'date': d['date'], 'title': 'Largest onward transfer',
                'detail': f"{fmt_inr(d['amount'])} sent from account {d['from']} to {d['to']} ({d['txnId']}).",
                'citations': [cite_ledger_row(d)],
            })
    timeline.sort(key=lambda e: e['date'])
    return {
        'networkId': network['id'], 'claims': claims, 'timeline': timeline,
        'corrections': corrections, 'rejectedDrafts': rejected_drafts,
    }


class CoreService:
    def __init__(self) -> None:
        self.dataset = build_dataset()
        self.registry = dataset_registry(self.dataset)
        self.custody_entries: list[dict[str, Any]] = []
        self.last_custody: dict[str, Any] | None = None
        self.occurrences: list[dict[str, Any]] = []
        self.networks: list[dict[str, Any]] = []
        self.leads: list[dict[str, Any]] = []
        self.unlinked: list[str] = [c['id'] for c in self.dataset['complaints']]
        self.weaves: dict[str, dict[str, Any]] = {}
        self.decisions: dict[str, dict[str, Any]] = {}
        self.steps: list[dict[str, Any]] = []
        self.status = 'idle'
        self.linked_at: str | None = None
        self.ignored: list[dict[str, Any]] = []
        self._custody_add('system', 'dataset.loaded',
                          f"Registered {len(dataset_files(self.dataset))} evidence files and recorded manifest SHA-256 hashes.")

    # ---------------------------------------------------------------- custody
    def _custody_add(self, actor: str, action: str, detail: str) -> None:
        prev = self.custody_entries[-1]['hash'] if self.custody_entries else GENESIS
        seq = (self.custody_entries[-1]['seq'] + 1) if self.custody_entries else 1
        at = now_iso()
        body = {'seq': seq, 'at': at, 'actor': actor, 'action': action, 'detail': detail, 'prevHash': prev}
        h = sha256_hex(json.dumps(body, sort_keys=True, ensure_ascii=False))
        body['hash'] = h
        self.custody_entries.append(body)

    @property
    def _last_hash(self) -> str:
        return self.custody_entries[-1]['hash'] if self.custody_entries else GENESIS

    # ------------------------------------------------------------------- loop
    def run_link(self) -> dict[str, Any]:
        self.decisions.clear()
        self.weaves.clear()
        self.last_custody = None
        self.linked_at = None
        complaints = self.dataset['complaints']
        order = {c['id']: i for i, c in enumerate(complaints)}
        self.steps = []
        file_count = len(dataset_files(self.dataset))
        self.steps.append({'key': 'observe', 'title': 'Observe',
                           'detail': f"Read {len(complaints)} complaints and {file_count} evidence files. Evidence is treated as data only.",
                           'ms': 2})

        occs, _ = _extract_all(self.dataset)
        self.occurrences = occs
        ignored = [o for o in occs if o['ignored']]
        active = [o for o in occs if not o['ignored']]
        self.ignored = ignored
        self.steps.append({'key': 'extract', 'title': 'Extract',
                           'detail': f"Found {len(occs)} identifier mentions ({len(active)} usable). Ignored {len(ignored)} helpline, official-portal and victim-own mentions.",
                           'ms': 3})

        # Group active occurrences.
        grouped: dict[tuple[str, str], list[dict[str, Any]]] = {}
        for o in active:
            grouped.setdefault((o['type'], o['value']), []).append(o)
        shared_groups: list[dict[str, Any]] = []
        for (t, v), lst in grouped.items():
            ids = sorted({o['complaintId'] for o in lst}, key=lambda x: order.get(x, 0))
            if len(ids) < 2:
                continue
            lst_sorted = sorted(lst, key=lambda o: (order.get(o['complaintId'], 0), o['line']))
            shared_groups.append({
                'type': t, 'value': v, 'display': display_id(t, v), 'complaintIds': ids,
                'support': len(ids), '_occs': lst_sorted,
            })
        shared_groups.sort(key=lambda g: (-g['support'], TYPE_ORDER.get(g['type'], 9)))

        pair_groups: dict[tuple[str, str], list[dict[str, Any]]] = {}
        for g in shared_groups:
            ids = g['complaintIds']
            for i in range(len(ids)):
                for j in range(i + 1, len(ids)):
                    pair_groups.setdefault((ids[i], ids[j]), []).append(g)

        parent = {c['id']: c['id'] for c in complaints}

        def find(x: str) -> str:
            while parent[x] != x:
                parent[x] = parent[parent[x]]
                x = parent[x]
            return x

        def union(a: str, b: str) -> None:
            ra, rb = find(a), find(b)
            if ra != rb:
                parent[rb] = ra

        weak_pairs: set[tuple[str, str]] = set()
        for pair, groups in pair_groups.items():
            a, b = pair
            strong = [g for g in groups if g['support'] >= 3]
            if strong:
                union(a, b)
                continue
            hard = [g for g in groups if g['type'] in HARD_TYPES]
            if len(hard) >= 2:
                union(a, b)
                continue
            weak_pairs.add(pair)

        components: dict[str, list[str]] = {}
        for c in complaints:
            components.setdefault(find(c['id']), []).append(c['id'])
        merged = [m for m in components.values() if len(m) >= 2]
        merged.sort(key=lambda m: (-len(m), min(order.get(x, 0) for x in m)))

        today = datetime.strptime(self.dataset['today'], '%Y-%m-%d')
        letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
        labels: dict[str, str] = {}
        for n in self._final_labels(merged):
            labels[n['_comp']] = n['name']

        self.networks = []
        linked: set[str] = set()
        for i, members in enumerate(merged):
            members = sorted(members, key=lambda x: order.get(x, 0))
            linked.update(members)
            member_set = set(members)
            net_id = f'NET-{letters[i % 26]}'
            shared = [g for g in shared_groups
                      if len([x for x in g['complaintIds'] if x in member_set]) >= 2
                      and all(x in member_set for x in g['complaintIds'])]
            cited_accounts = {g['value'] for g in shared if g['type'] == 'account'}
            member_occs = [o for o in occs if o['complaintId'] in member_set]
            accounts = _rank_accounts(net_id, cited_accounts, member_occs, self.dataset)
            member_complaints = [c for c in complaints if c['id'] in member_set]
            name = labels.get(tuple(members), 'Linked complaints')
            self.networks.append({
                'id': net_id, 'name': name, 'complaintIds': members, 'shared': shared, 'accounts': accounts,
            })
        self.unlinked = [c['id'] for c in complaints if c['id'] not in linked]
        sizes = ', '.join(str(len(n['complaintIds'])) for n in self.networks)
        self.steps.append({'key': 'link', 'title': 'Link',
                           'detail': f"Graph analysis found {len(self.networks)} networks ({sizes}) and left {len(self.unlinked)} complaints unlinked.",
                           'ms': 4})

        # Leads from weak bridges.
        self.leads = []
        lead_seq = 1
        for pair in sorted(weak_pairs):
            a, b = pair
            if find(a) == find(b):
                continue
            groups = pair_groups[pair]
            g = groups[0]
            citations = []
            for other in (a, b):
                occ = [o for o in g['_occs'] if o['complaintId'] == other]
                if occ:
                    citations.append(_citation_for_occ(self.registry, occ[0]))
            self.leads.append({
                'id': f'LEAD-{lead_seq}', 'kind': 'weak_bridge', 'complaintIds': [a, b],
                'title': f"Weak bridge: {TYPE_LABEL.get(g['type'], g['type'])} {g['display']}",
                'explanation': (f"{TYPE_LABEL.get(g['type'], g['type'])} {g['display']} appears in only 2 complaints "
                                f"({a}{'' if a in linked else ' (unlinked)'} and {b}{'' if b in linked else ' (unlinked)'}). "
                                "Two complaints are not enough to merge them automatically. A person must confirm this lead."),
                'score': 0, 'shared': [{k: v for k, v in x.items() if not k.startswith('_')} for x in groups],
                'evidence': citations,
            })
            lead_seq += 1

        # Leads from script similarity.
        text_tokens = {c['id']: _script_tokens(c['files'][0]['content']) for c in complaints}
        candidates: list[tuple[str, str, float, list[str]]] = []
        for i in range(len(complaints)):
            for j in range(i + 1, len(complaints)):
                a, b = complaints[i]['id'], complaints[j]['id']
                if find(a) == find(b):
                    continue
                if (a, b) in weak_pairs or (b, a) in weak_pairs:
                    continue
                if a not in linked and b not in linked:
                    continue
                ta, tb = text_tokens[a], text_tokens[b]
                if not ta or not tb:
                    continue
                common = ta & tb
                union_len = len(ta | tb)
                if union_len == 0:
                    continue
                score = len(common) / union_len
                if score >= 0.45:
                    candidates.append((a, b, score, sorted(common)))
        candidates.sort(key=lambda x: -x[2])
        used_unlinked: set[str] = set()
        by_id = {c['id']: c for c in complaints}

        def first_descriptive(cid: str) -> dict[str, Any]:
            f = by_id[cid]['files'][0]
            lines = f['content'].split('\n')
            best = 0
            for idx, line in enumerate(lines):
                if len(line.strip().split()) >= 8:
                    best = idx
                    break
            return _citation_at(self.registry, f['id'], best + 1, cid)

        for a, b, score, common in candidates:
            unlinked_side = a if a not in linked else b
            if unlinked_side in used_unlinked:
                continue
            used_unlinked.add(unlinked_side)
            listed = unlinked_side
            case_side = b if listed == a else a
            pct = round(score * 100)
            sample = ', '.join(common[:5])
            self.leads.append({
                'id': f'LEAD-{lead_seq}', 'kind': 'script_similarity', 'complaintIds': [listed, case_side],
                'title': f'Similar script: {listed} and {case_side}',
                'explanation': (f'Wording matches {pct}%. Shared phrases: {sample}. '
                                'Script similarity is a lead only. It does not merge complaints; a person must confirm.'),
                'score': score, 'shared': [], 'evidence': [first_descriptive(listed), first_descriptive(case_side)],
            })
            lead_seq += 1

        # Weave case files.
        total_claims = 0
        for net in self.networks:
            weave = _weave(net, self.dataset, occs, self.registry)
            self.weaves[net['id']] = weave
            total_claims += len(weave['claims'])
        self.steps.append({'key': 'weave', 'title': 'Weave',
                           'detail': f"Built {len(self.weaves)} case files with {total_claims} claims. Every claim lists the source line it rests on.",
                           'ms': 3})

        verified = rejected = corrections = 0
        for w in self.weaves.values():
            for c in w['claims']:
                issues = _verify_claim(c, self.registry)
                if issues:
                    rejected += 1
                else:
                    verified += 1
            corrections += len(w['corrections'])
        self.steps.append({'key': 'verify', 'title': 'Verify',
                           'detail': f"Verifier passed {verified} claims and rejected {rejected}. The scripted agent fixed {corrections} unsupported draft citations and passed on retry.",
                           'ms': 2})
        weak = sum(1 for x in self.leads if x['kind'] == 'weak_bridge')
        script = sum(1 for x in self.leads if x['kind'] == 'script_similarity')
        self.steps.append({'key': 'flag', 'title': 'Flag',
                           'detail': f"Flagged {len(self.leads)} dashed leads ({weak} weak bridges, {script} script matches) for a person to review. None were merged automatically.",
                           'ms': 1})
        self.status = 'linked'
        self.linked_at = now_iso()
        self.steps.append({'key': 'human', 'title': 'Human gate',
                           'detail': 'Stopped for an investigator. Review the claims, approve them with your name, and export the case file.',
                           'ms': 0})
        self._custody_add('orchestrator', 'analysis.linked',
                          f"Linked {len(complaints)} complaints into {len(self.networks)} networks, left {len(self.unlinked)} unlinked, {len(self.leads)} dashed leads not merged.")
        return self.snapshot()

    def _final_labels(self, merged: list[list[str]]) -> list[dict[str, Any]]:
        by_id = {c['id']: c for c in self.dataset['complaints']}
        out = []
        for members in merged:
            counts: dict[str, int] = {}
            for cid in members:
                label = by_id[cid].get('scamLabel')
                if label:
                    counts[label] = counts.get(label, 0) + 1
            if not counts:
                name = 'Linked complaints'
            else:
                best = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))[0][0]
                name = best if best in ('Fake investment app', 'Digital arrest call', 'Task-job scam') else 'Linked complaints'
            out.append({'name': name, '_comp': tuple(sorted(members))})
        return out

    # -------------------------------------------------------------- human gate
    def decide_claim(self, claim_id: str, status: str, approver: str) -> dict[str, Any]:
        if status not in ('approved', 'rejected'):
            raise ValueError('Status must be approved or rejected.')
        name = (approver or '').strip()
        if not name:
            raise ValueError('Enter the investigator name before approving a claim.')
        claim = None
        owner = None
        for net_id, w in self.weaves.items():
            for c in w['claims']:
                if c['id'] == claim_id:
                    claim = c
                    owner = net_id
                    break
        if claim is None or owner is None:
            raise ValueError(f'Unknown claim {claim_id}. Run the link step first.')
        issues = _verify_claim(claim, self.registry)
        if status == 'approved' and issues:
            raise ValueError(f'Claim {claim_id} cannot be approved: {issues[0]}')
        at = now_iso()
        self.decisions[claim_id] = {'status': status, 'approver': name, 'at': at}
        self._custody_add(name, f'claim.{status}', f'{claim_id} in {owner}: {claim["text"]}')
        return self.snapshot()

    def verify_custody(self) -> dict[str, Any]:
        files = dataset_files(self.dataset)
        self._custody_add('investigator', 'custody.verify',
                          f'Requested hash check of {len(files)} evidence files and the custody log.')
        issues: list[str] = []
        prev = GENESIS
        for i, e in enumerate(self.custody_entries):
            if e['prevHash'] != prev:
                issues.append(f"Log entry {e['seq']} has a broken previous-hash link.")
            check = {k: e[k] for k in ('seq', 'at', 'actor', 'action', 'detail', 'prevHash')}
            if sha256_hex(json.dumps(check, sort_keys=True, ensure_ascii=False)) != e['hash']:
                issues.append(f"Log entry {e['seq']} was edited (hash mismatch).")
            prev = e['hash']
        for f in files:
            if sha256_hex(f['content']) != f['sha256']:
                issues.append(f"{f['name']}: file hash changed since registration.")
        self.last_custody = {
            'ok': not issues, 'filesChecked': len(files), 'entriesChecked': len(self.custody_entries) - 1,
            'issues': issues, 'checkedAt': now_iso(),
        }
        return self.snapshot()

    def export_case(self, network_id: str, exported_by: str = '') -> dict[str, Any]:
        if not self.networks:
            raise RuntimeError('Run the link step before exporting a case file.')
        network = next((n for n in self.networks if n['id'] == network_id), None)
        if network is None:
            raise ValueError(f'Unknown network {network_id}.')
        weave = self.weaves.get(network_id)
        if weave is None:
            raise RuntimeError(f'No case file exists for {network_id}.')
        approved = sum(1 for c in weave['claims'] if self.decisions.get(c['id'], {}).get('status') == 'approved')
        if approved == 0:
            raise RuntimeError(f'Approve at least one claim in {network_id} before exporting the case file.')
        by = (exported_by or '').strip()
        self._custody_add(by or 'investigator', 'case.exported',
                          f'Exported case file for {network_id} ({len(weave["claims"])} claims, {approved} approved).')
        claims_json = []
        for c in weave['claims']:
            d = self.decisions.get(c['id'])
            claims_json.append({**c, 'status': d['status'] if d else 'proposed',
                                'approvedBy': d['approver'] if d else None, 'approvedAt': d['at'] if d else None})
        return {
            'exportedAt': now_iso(), 'exportedBy': by, 'syntheticData': True,
            'dataset': {'title': self.dataset['title'], 'complaints': len(self.dataset['complaints']),
                        'network': {**self._network_json(network), 'totalLoss': self._network_loss(network)}},
            'case': {'networkId': network['id'], 'name': network['name'], 'claims': claims_json,
                     'timeline': weave['timeline'], 'corrections': weave['corrections'],
                     'rejectedDrafts': weave['rejectedDrafts'],
                     'verifiedClaims': sum(1 for c in weave['claims'] if c['verified']),
                     'totalClaims': len(weave['claims'])},
            'timeline': weave['timeline'], 'claims': claims_json, 'corrections': weave['corrections'],
            'manifest': [{'id': f['id'], 'name': f['name'], 'bytes': len(f['content']), 'sha256': f['sha256']}
                         for f in dataset_files(self.dataset)],
            'custody': {'entries': self.custody_entries, 'lastHash': self._last_hash},
            'notice': ('The export lists file hashes to help prepare a certificate. It is not one. Under section 63(4) '
                       'of the Bharatiya Sakshya Adhiniyam, a certificate needs a hash and an expert certification. '
                       'A shared identifier is a lead, not proof of guilt.'),
        }

    def _network_json(self, n: dict[str, Any]) -> dict[str, Any]:
        return {
            'id': n['id'], 'name': n['name'], 'size': len(n['complaintIds']),
            'complaintIds': n['complaintIds'],
            'shared': [{k: v for k, v in g.items() if not k.startswith('_')} | {'occurrences': len(g['_occs'])}
                       for g in n['shared']],
            'accounts': n['accounts'],
        }

    def _network_loss(self, n: dict[str, Any]) -> int:
        ids = set(n['complaintIds'])
        return sum(c['amountLost'] for c in self.dataset['complaints'] if c['id'] in ids)

    def _case_json(self, net: dict[str, Any]) -> dict[str, Any]:
        w = self.weaves.get(net['id'])
        if not w:
            return {}
        claims = []
        for c in w['claims']:
            d = self.decisions.get(c['id'])
            claims.append({**c, 'status': d['status'] if d else 'proposed',
                           'approvedBy': d['approver'] if d else None, 'approvedAt': d['at'] if d else None})
        return {
            'networkId': net['id'], 'name': net['name'], 'claims': claims, 'timeline': w['timeline'],
            'corrections': w['corrections'], 'rejectedDrafts': w['rejectedDrafts'],
            'verifiedClaims': sum(1 for c in w['claims'] if c['verified']), 'totalClaims': len(w['claims']),
        }

    def reset(self) -> dict[str, Any]:
        self.occurrences = []
        self.networks = []
        self.leads = []
        self.unlinked = [c['id'] for c in self.dataset['complaints']]
        self.weaves.clear()
        self.decisions.clear()
        self.steps = []
        self.last_custody = None
        self.status = 'idle'
        self.linked_at = None
        self.ignored = []
        self._custody_add('system', 'investigation.reset',
                          'Cleared link results, claims and decisions. Evidence manifest is unchanged.')
        return self.snapshot()

    # ---------------------------------------------------------------- snapshot
    def snapshot(self) -> dict[str, Any]:
        nested = self.status == 'linked'
        ignored = self.ignored if nested else []
        usable = [o for o in self.occurrences if not o['ignored']] if nested else []

        def ignored_by(reason: str) -> int:
            return sum(1 for o in ignored if o['ignoreReason'] == reason)

        total_claims = total_approved = 0
        if nested:
            for w in self.weaves.values():
                total_claims += len(w['claims'])
                for c in w['claims']:
                    if self.decisions.get(c['id'], {}).get('status') == 'approved':
                        total_approved += 1
        linked_count = sum(len(n['complaintIds']) for n in self.networks) if nested else 0
        cases = {n['id']: self._case_json(n) for n in self.networks} if nested else {}
        files = dataset_files(self.dataset)
        networks_json = []
        if nested:
            for n in self.networks:
                networks_json.append({**self._network_json(n), 'totalLoss': self._network_loss(n)})
        complaints_json = []
        for c in self.dataset['complaints']:
            net_id = None
            if nested:
                for n in self.networks:
                    if c['id'] in n['complaintIds']:
                        net_id = n['id']
                        break
            complaints_json.append({
                'id': c['id'], 'victim': c['victimName'], 'district': c['district'], 'state': c['state'],
                'filedAt': c['filedAt'], 'amountLost': c['amountLost'],
                'files': [{'id': f['id'], 'name': f['name'], 'bytes': len(f['content']), 'sha256': f['sha256'],
                           'lines': len(f['content'].split('\n'))} for f in c['files']],
                'networkId': net_id,
            })

        def guard_examples(reason: str) -> list[dict[str, Any]]:
            return [{'complaintId': o['complaintId'], 'value': o['value'] if reason == 'Official portal' else o['raw'],
                     'line': o['line'], 'fileId': o['fileId'], 'reason': o['ignoreReason']}
                    for o in ignored if o['ignoreReason'] == reason]

        return {
            'status': self.status,
            'linkedAt': self.linked_at,
            'dataset': {'title': self.dataset['title'], 'today': self.dataset['today'],
                        'complaints': len(self.dataset['complaints']), 'files': len(files),
                        'ledgerRows': len(_ledger_rows(self.dataset))},
            'summary': {
                'complaints': len(self.dataset['complaints']), 'files': len(files),
                'networks': len(self.networks) if nested else 0, 'linked': linked_count,
                'unlinked': len(self.unlinked) if nested else len(self.dataset['complaints']),
                'leads': len(self.leads) if nested else 0,
                'weakBridges': sum(1 for l in self.leads if l['kind'] == 'weak_bridge') if nested else 0,
                'scriptLeads': sum(1 for l in self.leads if l['kind'] == 'script_similarity') if nested else 0,
                'identifierMentions': len(self.occurrences) if nested else 0,
                'usableIdentifiers': len(usable),
                'ignoredIdentifiers': len(ignored),
                'ignoredHelpline': ignored_by('Helpline number'),
                'ignoredOfficial': ignored_by('Official portal'),
                'ignoredVictimOwn': ignored_by("Victim's own number"),
                'claims': total_claims, 'approvedClaims': total_approved,
                'selfCorrections': sum(len(w['corrections']) for w in self.weaves.values()) if nested else 0,
            },
            'complaints': complaints_json,
            'steps': self.steps,
            'networks': networks_json,
            'unlinked': list(self.unlinked),
            'leads': [{**l, 'shared': [{k: v for k, v in s.items() if not k.startswith('_')} for s in l['shared']]}
                      for l in self.leads] if nested else [],
            'cases': cases,
            'guards': {
                'helplineExamples': guard_examples('Helpline number'),
                'victimOwnExamples': guard_examples("Victim's own number"),
                'officialExamples': guard_examples('Official portal'),
            },
            'custody': {
                'report': self.last_custody,
                'entries': self.custody_entries,
                'lastHash': self._last_hash,
                'files': [{'id': f['id'], 'name': f['name'], 'bytes': len(f['content']),
                           'lines': len(f['content'].split('\n')), 'sha256': f['sha256']} for f in files],
            },
            'evidence': {f['id']: {'id': f['id'], 'name': f['name'], 'sha256': f['sha256'],
                                   'lines': f['content'].split('\n')} for f in files},
        }


if __name__ == '__main__':
    svc = CoreService()
    snap = svc.run_link()
    s = snap['summary']
    print('summary:', json.dumps(s, indent=1))
    print('networks:', [(n['id'], n['name'], n['size'], n['totalLoss'], [(a['account'], a['score'], a['hop']) for a in n['accounts'][:3]]) for n in snap['networks']])
    print('leads:', [(l['id'], l['kind'], l['complaintIds'], l['title']) for l in snap['leads']])
    print('unlinked:', snap['unlinked'])
