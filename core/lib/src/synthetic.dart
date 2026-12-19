import 'models.dart';

/// Builds the fixed synthetic dataset: 50 complaints from 50 victims.
/// - 18 complaints share identifiers of a fake investment app.
/// - 14 complaints share identifiers of a digital arrest call racket.
/// - 12 complaints share identifiers of a task-job scam.
/// - 6 complaints stay unlinked; some of them have dashed leads only.
///
/// The data is clean and synthetic. The 3-network result shows that the
/// pipeline works, not its accuracy on real complaints.
class SyntheticData {
  static const String today = '2026-12-14';

  static Dataset build() {
    final complaints = <Complaint>[];
    final ledger = <String>[
      'txn_id,date,from_account,to_account,amount_inr,mode,note',
    ];
    var txn = 1;
    String nextTxn() => 'TXN${(txn++).toString().padLeft(4, '0')}';

    final names = [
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
    ];
    final places = [
      ['Mumbai', 'Maharashtra'], ['Pune', 'Maharashtra'], ['New Delhi', 'Delhi'],
      ['Lucknow', 'Uttar Pradesh'], ['Jaipur', 'Rajasthan'], ['Patna', 'Bihar'],
      ['Hyderabad', 'Telangana'], ['Bengaluru', 'Karnataka'], ['Chennai', 'Tamil Nadu'],
      ['Kolkata', 'West Bengal'], ['Ahmedabad', 'Gujarat'], ['Bhopal', 'Madhya Pradesh'],
      ['Kochi', 'Kerala'], ['Chandigarh', 'Punjab'], ['Bhubaneswar', 'Odisha'],
      ['Guwahati', 'Assam'],
    ];

    String district(int i) => places[i % places.length][0];
    String state(int i) => places[i % places.length][1];
    String filedDate(int i) {
      // Spread complaint dates from 2026-11-02 to 2026-12-12.
      final start = DateTime(2026, 11, 2);
      final d = start.add(Duration(days: (i * 5) % 40));
      return _iso(d);
    }

    String ctxName(int idx) => names[idx % names.length];

    // Some shared "helpline" number and a victim's own number. These are
    // written on lines that mark them as non-suspect, so the extractor must
    // ignore them. Without that guard they would merge all networks.
    const fakeHelpline = '91234 50000';
    const victimOwnNumber = '90000 12345';

    // ---------------- Network A: fake investment app (18 complaints) ----
    const aPhoneDigits = '+91 98123 45670';
    const aSecondPhone = '97321 45678'; // only in C10, and in C45
    const aUpi = 'wealthgain.help@ybl';
    const aAccount = '50100234567891';
    const aDomain = 'fastprofit-invest.xyz';
    final aAmounts = <int>[
      42000, 18000, 75000, 30000, 125000, 22000, 56000, 98000, 15000,
      210000, 64000, 38000, 85000, 110000, 27000, 45000, 160000, 72000,
    ];

    for (var k = 0; k < 18; k++) {
      final idx = k; // C01..C18
      final id = 'C${(idx + 1).toString().padLeft(2, '0')}';
      final amount = aAmounts[k];
      final accountPart = (amount * 0.6).round();
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'I saw an online ad for an investment app that promised daily returns.',
        'I downloaded the app from $aDomain and joined a members group.',
        'I was told to deposit money through UPI ID $aUpi.',
        'I transferred Rs ${_inr(amount)} to UPI $aUpi for an investment plan.',
        'The caller from $aPhoneDigits promised a 30 percent return in 7 days.',
        'I sent Rs ${_inr(accountPart)} to account no $aAccount of Quick Trade Services.',
        'After the deposits the app stopped working and the phone was switched off.',
      ];
      if (k == 9) {
        // Secondary number, only in C10 (weak bridge to C45).
        lines.add('A second person called from $aSecondPhone to ask for more charges.');
      }
      if (k == 11) {
        // Victim's own number, also written in C49.
        lines.add('My registered mobile number is $victimOwnNumber.');
      }
      if (k == 1 || k == 6 || k == 13 || k == 16) {
        lines.add('The app page listed a refund helpline $fakeHelpline.');
      }
      lines.add('I reported the matter on the 1930 helpline.');

      final files = <EvidenceFile>[
        EvidenceFile.fromContent(
          id: '$id/complaint.txt',
          name: 'complaint.txt',
          content: lines.join('\n'),
        ),
      ];
      if (k % 3 == 0) {
        // OCR text of a payment screenshot for some complaints.
        final ocr = <String>[
          'Payment screenshot text (OCR)',
          'Payment successful',
          'Paid to: $aUpi',
          'Amount: Rs ${_inr(accountPart)}',
          'Ref: UTR${id}8891',
        ].join('\n');
        files.add(EvidenceFile.fromContent(
          id: '$id/screenshot_ocr.txt',
          name: 'screenshot_ocr.txt',
          content: ocr,
        ));
      }

      complaints.add(Complaint(
        id: id,
        victimName: ctxName(idx),
        district: district(idx),
        state: state(idx),
        filedAt: date,
        amountLost: amount,
        files: files,
        scamLabel: 'Fake investment app',
      ));

      // Ledger credit to the mule account and later onward transfers.
      ledger.add('${nextTxn()},$date,VICTIM-$id,$aAccount,$accountPart,IMPS,Victim payment $id');
    }

    // Network A mule account moves money to two beneficiaries, one of them
    // moves part of it further. Beneficiaries are NOT named in complaints.
    const aBenef1 = '88001122334455';
    const aBenef2 = '62009988776655';
    const aBenef3 = '77003344556677';
    ledger.add('${nextTxn()},2026-12-08,$aAccount,$aBenef1,410000,RTGS,Settlement to Rapid Cash Traders');
    ledger.add('${nextTxn()},2026-12-10,$aAccount,$aBenef2,120000,IMPS,Commission payout');
    ledger.add('${nextTxn()},2026-12-11,$aBenef1,$aBenef3,300000,IMPS,Onward transfer to Ganga Finvest');

    // ---------------- Network B: digital arrest call (14 complaints) ----
    const bPhone = '+91 87654 32109';
    const bUpi = 'courier.clearance@paytm';
    const bAccount = '30456789123456';
    const bDomain = 'post-verify.in';
    const bBenef = '55001234987654';
    final bAmounts = <int>[
      150000, 80000, 250000, 60000, 120000, 95000, 40000, 175000, 50000,
      110000, 65000, 200000, 70000, 90000,
    ];

    for (var k = 0; k < 14; k++) {
      final idx = 18 + k; // C19..C32
      final id = 'C${(idx + 1).toString().padLeft(2, '0')}';
      final amount = bAmounts[k];
      final accountPart = (amount * 0.7).round();
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'I received a call from $bPhone. The caller said a parcel in my name was held by customs.',
        'The call was moved to a video call with an officer who showed an identity card.',
        'The officer said a money laundering case is filed and asked me not to tell anyone.',
        'I was told to transfer funds for verification to UPI ID $bUpi.',
        'I transferred Rs ${_inr(amount)} to UPI $bUpi for the verification.',
        'I sent Rs ${_inr(accountPart)} to account no $bAccount of the clearance cell.',
        'I was asked to open $bDomain and upload my identity documents.',
      ];
      if (k == 1 || k == 8) {
        lines.add('The notice printed a helpline $fakeHelpline for urgent help.');
      }
      lines.add('I realised it was a fraud and called the 1930 helpline.');

      complaints.add(Complaint(
        id: id,
        victimName: ctxName(idx),
        district: district(idx),
        state: state(idx),
        filedAt: date,
        amountLost: amount,
        files: [
          EvidenceFile.fromContent(
            id: '$id/complaint.txt',
            name: 'complaint.txt',
            content: lines.join('\n'),
          ),
        ],
        scamLabel: 'Digital arrest call',
      ));

      ledger.add('${nextTxn()},$date,VICTIM-$id,$bAccount,$accountPart,IMPS,Victim payment $id');
    }
    ledger.add('${nextTxn()},2026-12-09,$bAccount,$bBenef,830000,RTGS,Transfer to Global Secure Vault');

    // ---------------- Network C: task-job scam (12 complaints) ----
    const cPhone = '+91 76543 21098';
    const cUpi = 'taskearn.pay@okaxis';
    const cAccount = '11223344556677';
    const cWallet = 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE';
    const cIp = '103.45.67.89';
    const cBenef = '99008877665544';
    final cAmounts = <int>[
      12000, 25000, 9000, 48000, 15000, 30000, 18000, 22000, 9500, 36000,
      14000, 27000,
    ];

    for (var k = 0; k < 12; k++) {
      final idx = 32 + k; // C33..C44
      final id = 'C${(idx + 1).toString().padLeft(2, '0')}';
      final amount = cAmounts[k];
      final accountPart = (amount * 0.55).round();
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'I got a WhatsApp message from $cPhone offering a part time job.',
        'The task was to like videos on a website and earn a small commission.',
        'After a few small payouts they asked me to join a prepaid task plan.',
        'I paid Rs ${_inr(amount)} to UPI ID $cUpi for the prepaid plan.',
        'They also asked me to send USDT to wallet $cWallet for a bigger task.',
        'I sent Rs ${_inr(accountPart)} to account no $cAccount for the last task.',
        'The task website was hosted on IP address $cIp.',
      ];
      if (k == 4) {
        lines.add('Their page listed a refund helpline $fakeHelpline.');
      }
      lines.add('They stopped replying and removed me from the group.');
      lines.add('I reported the incident on the 1930 helpline.');

      complaints.add(Complaint(
        id: id,
        victimName: ctxName(idx),
        district: district(idx),
        state: state(idx),
        filedAt: date,
        amountLost: amount,
        files: [
          EvidenceFile.fromContent(
            id: '$id/complaint.txt',
            name: 'complaint.txt',
            content: lines.join('\n'),
          ),
        ],
        scamLabel: 'Task-job scam',
      ));

      ledger.add('${nextTxn()},$date,VICTIM-$id,$cAccount,$accountPart,IMPS,Victim payment $id');
    }
    ledger.add('${nextTxn()},2026-12-07,$cAccount,$cBenef,130000,IMPS,Transfer to Star Digital Services');

    // ---------------- Unlinked complaints C45..C50 ----------------------
    // C45: weak bridge. Shares the secondary phone with C10 only.
    {
      const idx = 44;
      const id = 'C45';
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'A man called from $aSecondPhone and offered a senior citizen savings plan.',
        'He asked me to pay a joining fee of Rs 11,000 through a payment link.',
        'I paid Rs 11,000 through UPI ID senior.savings@okicici.',
        'He stopped answering calls after the payment.',
        'I reported the matter on the 1930 helpline.',
      ];
      complaints.add(_plain(id, idx, date, 11000, lines));
    }

    // C46: script similarity only. No identifier of network B is present,
    // but the wording is close to the digital arrest complaints.
    {
      const idx = 45;
      const id = 'C46';
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'I received a call saying a parcel in my name was held by customs.',
        'The call was moved to a video call with an officer who showed an identity card.',
        'The officer said a money laundering case is filed and asked me not to tell anyone.',
        'I was told to transfer funds for verification to a private bank account.',
        'I transferred Rs 45,000 to UPI ID quick.verify@fbl for the verification.',
        'I realised it was a fraud and called the 1930 helpline.',
      ];
      complaints.add(_plain(id, idx, date, 45000, lines));
    }

    // C47: mentions the fake refund helpline only. That number is ignored.
    {
      const idx = 46;
      const id = 'C47';
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'I applied for a personal loan through an app shared on a chat group.',
        'The agent asked for a processing fee of Rs 8,500 before the loan.',
        'I paid Rs 8,500 to UPI ID instantloan.desk@ybl.',
        'The loan never came and the agent blocked my chat.',
        'The website listed a customer care helpline $fakeHelpline.',
        'I reported the incident on the 1930 helpline.',
      ];
      complaints.add(_plain(id, idx, date, 8500, lines));
    }

    // C48: mentions the official portal and the 1930 helpline. Both ignored.
    {
      const idx = 47;
      const id = 'C48';
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'I got a message that my electricity connection would be cut at night.',
        'The sender asked me to call 9900112233 and update my bill payment.',
        'I paid Rs 6,400 to UPI ID bijli.urgent@paytm through a link.',
        'Later I checked the official portal cybercrime.gov.in for help.',
        'I reported the incident on the 1930 helpline.',
      ];
      complaints.add(_plain(id, idx, date, 6400, lines));
    }

    // C49: the victim's own number, also written by C12. Ignored on both.
    {
      const idx = 48;
      const id = 'C49';
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'I got a fake KYC update message with a link to a payment page.',
        'I entered my details and Rs 19,000 left my bank account.',
        'The caller knew my number $victimOwnNumber and asked me to keep quiet.',
        'The money went to UPI ID kyc.update.help@oksbi.',
        'I reported the incident on the 1930 helpline.',
      ];
      complaints.add(_plain(id, idx, date, 19000, lines));
    }

    // C50: fully separate complaint with its own identifiers.
    {
      const idx = 49;
      const id = 'C50';
      final date = filedDate(idx);
      final lines = <String>[
        'Complaint to Cyber Crime Portal',
        'Complainant: ${ctxName(idx)}, ${district(idx)}, ${state(idx)}',
        'Date of incident: $date',
        'A buyer on a classifieds site offered to pay extra for my used laptop.',
        'He sent a fake payment screenshot and asked me to return the extra amount.',
        'I transferred Rs 23,500 to UPI ID refund.buyer@ibl by mistake.',
        'After that the buyer deleted his profile.',
        'I reported the incident on the 1930 helpline.',
      ];
      complaints.add(_plain(id, idx, date, 23500, lines));
    }

    final ledgerFile = EvidenceFile.fromContent(
      id: 'ledger/ledger.csv',
      name: 'ledger.csv',
      content: ledger.join('\n'),
    );

    return Dataset(
      complaints: complaints,
      ledgerFile: ledgerFile,
      today: today,
      title: 'Synthetic complaints (50)',
    );
  }

  static Complaint _plain(
    String id,
    int idx,
    String date,
    int amount,
    List<String> lines,
  ) {
    return Complaint(
      id: id,
      victimName: 'Complainant $id',
      district: _placesCache[idx % _placesCache.length][0],
      state: _placesCache[idx % _placesCache.length][1],
      filedAt: date,
      amountLost: amount,
      files: [
        EvidenceFile.fromContent(
          id: '$id/complaint.txt',
          name: 'complaint.txt',
          content: lines.join('\n'),
        ),
      ],
    );
  }

  static const List<List<String>> _placesCache = [
    ['Mumbai', 'Maharashtra'], ['Pune', 'Maharashtra'], ['New Delhi', 'Delhi'],
    ['Lucknow', 'Uttar Pradesh'], ['Jaipur', 'Rajasthan'], ['Patna', 'Bihar'],
    ['Hyderabad', 'Telangana'], ['Bengaluru', 'Karnataka'], ['Chennai', 'Tamil Nadu'],
    ['Kolkata', 'West Bengal'], ['Ahmedabad', 'Gujarat'], ['Bhopal', 'Madhya Pradesh'],
    ['Kochi', 'Kerala'], ['Chandigarh', 'Punjab'], ['Bhubaneswar', 'Odisha'],
    ['Guwahati', 'Assam'],
  ];

  static String _iso(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  static String _inr(int value) {
    final s = value.toString();
    if (s.length <= 3) return s;
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    return '${groups.join(',')},$last3';
  }
}
