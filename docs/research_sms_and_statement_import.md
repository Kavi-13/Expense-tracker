# Research: SMS capture & statement import with auto-categorisation

Date: 2026-12-05 · Status: research only, no code changed.
Legend: **[verified]** = read on a primary/official page · **[secondary]** = blogs/news/third party ·
**[uncertain]** = my inference or conflicting sources; check before relying on it.

Owner's asks:
- **A.** Read bank/UPI transaction SMS, extract the details, and ask "New transaction ₹450 at Swiggy — pick a category" (one tap).
- **B.** Upload a UPI/bank statement and auto-categorise each row.

---

## TL;DR

| Question | Answer |
|---|---|
| Can a GitHub-distributed APK read bank SMS? | **Yes, technically.** `READ_SMS`/`RECEIVE_SMS` are normal runtime permissions; on Android 15+ a sideloaded app first needs the user to tap **"Allow restricted settings"** in App info. No Google review involved. |
| Can a Play Store app do it? | **Possibly, with friction.** Play's SMS policy lists **"SMS-based money management – apps that track and manage budget"** as a permitted exception (READ_SMS, RECEIVE_SMS…), but it's a *temporary exception*, "subject to Google Play review", needs the Permissions Declaration Form + demo video, and must be the app's *core* function. Rejection risk is real. |
| Will Android 17's OTP hiding break this? | **No for transaction alerts.** Android 17 delays only SMS *containing an OTP* by 3 h for apps targeting API 37. Debit/credit alerts aren't OTPs. (Edge case: messages mixing OTP + amount.) |
| Best Flutter package? | `telephony` is **discontinued**. `another_telephony` 0.4.1 (a fork, ~20 months old) or `flutter_sms_inbox` 1.0.5 (reads the inbox only). Use `another_telephony` behind a Dart interface. Move to ~150 lines of own Kotlin only if the plugin breaks, since CLAUDE.md says "not native Kotlin" (see §1.6). |
| Statement import — what to build first? | **CSV/XLSX with a column-mapping screen** (Paytm UPI Excel, bank net-banking XLS/CSV). PDF (password-protected) second, using `pdfrx` (MIT, PDFium) or Syncfusion (community licence). GPay has no usable official export in practice. |
| Categorisation | On-device: **user rules learned from corrections → merchant/VPA dictionary → keyword rules → "ask"**. Expect ~60–75 % auto-categorised on day one, rising to 85–95 % of *recurring* payees after a few weeks of corrections **[uncertain estimate]**. LLM only as explicit opt-in. |
| Verdict | Phase 1: statement CSV/XLSX import + categoriser + review inbox. Phase 2: SMS for the GitHub APK build (opt-in, local-only). Play Store SMS only if the app is ever published there, as a separate flavor. |

---

## 1. Android SMS access in 2026

### 1.1 Permissions
- `READ_SMS` (read the inbox / backfill history) and `RECEIVE_SMS` (get `SMS_RECEIVED` broadcast for new messages) are *dangerous* runtime permissions in the SMS group. The app does **not** need to be the default SMS app to hold them at the OS level; the default-handler rule is a **Play policy**, not an OS rule.
- New-SMS flow: manifest `<receiver>` for `android.provider.Telephony.SMS_RECEIVED` → parse → post a local notification "₹450 at Swiggy — tap to categorise". The project already has `flutter_local_notifications`.
- Backfill flow: query `content://sms/inbox` filtered by date and by sender (address) pattern, parse in batches.

### 1.2 Google Play "SMS and Call Log permissions" policy **[verified]**
- Default rule: apps must be the **default SMS/Phone/Assistant handler** before requesting SMS/Call Log permissions. ([policy 9047303](https://support.google.com/googleplay/android-developer/answer/9047303))
- Exceptions table ([10208820](https://support.google.com/googleplay/android-developer/answer/10208820?hl=en)):
  - **"SMS-based money management — For example, apps that track and manage budget"** → READ_SMS, RECEIVE_MMS, RECEIVE_SMS, RECEIVE_WAP_PUSH.
  - "SMS-based financial transactions — e.g. UPI, verifications for financial transactions" → also SEND_SMS.
  - Exceptions are "temporary", granted only when "there's currently no alternative method to provide the core functionality", and "Subject to Google Play review and approval".
- You must submit the **Permissions Declaration Form** in Play Console (core-functionality description + usually a demo video); apps without it "may be removed". Re-submit if usage changes.
- Spyware clause: "personal loans or budgeting apps may not exfiltrate or share non-financial or personal SMS history". → Parse on device, never upload SMS, ignore non-financial SMS.
- **Rejection risk [secondary/uncertain]:** developer reports commonly describe rejections when SMS reading looks like an optional add-on rather than *the* core feature, or when the declaration video doesn't show the in-app prominent disclosure. Expect 1–3 review rounds. "Temporary exception" wording means Google can revoke it later (e.g. if the Account Aggregator framework is deemed an "alternative").
- Android 17 / July 2026 policy preview changes Call Log use cases only, not SMS money management ([13986130](https://support.google.com/googleplay/android-developer/answer/13986130)) **[secondary summary]**.

### 1.3 Sideloaded / GitHub / F-Droid APK
- **No Play policy applies.** The constraints are OS-level only.
- **Restricted settings.** Android 13 added "restricted settings" (Accessibility, Notification listener) for apps installed outside a store's session-based installer; **Android 15 extended it to the SMS runtime permissions and the SMS/Dialer roles** ([Android Authority](https://www.androidauthority.com/android-15-enhanced-confirmation-mode-3436697), [restricted settings help](https://support.google.com/android/answer/12623953?hl=en)) **[secondary; Google's help page doesn't list SMS]**. In practice the permission dialog is blocked until the user goes **App info → ⋮ → Allow restricted settings**, then grants SMS. A user report confirms this on Android 16 ([MIT App Inventor forum](https://community.appinventor.mit.edu/t/sendmessagedirect-messagereceived-setting-sms-permissions-on-android-16/173745)). Some users on OEM skins reported the menu item missing **[secondary]**. → The app needs a short in-app guide with screenshots.
- F-Droid / Obtainium use the session installer API, so they *may* not trigger restricted settings on 13/14; on 15+ "Enhanced Confirmation Mode" checks an allowlist of trusted installers **[uncertain; behaviour varies by Android version/OEM]**.
- **Developer verification (2026–27):** Google requires sideloaded apps on certified devices to come from verified developers — enforced from Sept 2026 in Brazil, Indonesia, Singapore, Thailand; **global (incl. India) from 2027** ([Android developer verification](https://developer.android.com/developer-verification/guides?hl=en), [support page](https://support.google.com/android-developer-console/answer/16561738), [Android Authority timeline](https://www.androidauthority.com/android-sideloading-changes-timeline-3679204/)). A free hobbyist/student account (up to ~20 devices, no ID/fee) is planned **[secondary]**. → For a GitHub release, plan to register as a verified developer before 2027; this is independent of SMS.

### 1.4 Android 17 OTP protection **[verified]**
From [Android 17 behavior changes (target 37)](https://developer.android.com/about/versions/17/behavior-changes-17?hl=en): standard SMS **containing an OTP** are withheld from `SMS_RECEIVED_ACTION` and filtered from the SMS provider for **3 hours** for most apps targeting API 37. Default SMS assistant / companion apps are exempt. WebOTP/SMS-Retriever-format messages get protection for all apps.
- Impact: none for normal debit/credit alerts. A few banks put an OTP *and* an amount in one SMS ("OTP 123456 for txn of Rs 2,000 at AMAZON") — those are card-auth OTPs, not completed transactions, and we want to ignore them anyway.
- How Android classifies "contains an OTP" is not documented in detail **[uncertain]** — test on an API-37 device.

### 1.5 Alternatives
| Option | Fit |
|---|---|
| **SMS Retriever / SMS User Consent API** | OTP only (needs app hash or one-time user consent per message). **Not usable** for bank alerts. |
| **NotificationListenerService** (read GPay/PhonePe/Paytm/bank app notifications) | Works without SMS permission and catches UPI-app notifications ("Paid ₹450 to Swiggy"). Downsides: user must enable it in Settings (scary "can read all notifications" warning), restricted settings for sideloaded apps since Android 13, no history backfill, notification text formats change with app updates, some apps group/suppress notifications. Play: no dedicated declaration form like SMS, but it falls under user-data/prominent-disclosure rules **[uncertain — couldn't find a specific Play NLS policy page]**. Good **secondary** source, not primary. |
| **Accessibility service** | Don't. Play policy restricts non-accessibility use heavily; also restricted settings. |
| **Account Aggregator (RBI AA framework)** | The "proper" way to pull bank data, but needs a regulated FIU registration + AA partner — not feasible for a personal/offline app. |
| **Share-to-app** | User long-presses an SMS → Share → our app. Zero permissions, works everywhere, Play-safe. Good fallback for Play build. |

### 1.6 Flutter packages
| Package | Status (Dec 2026) | Notes |
|---|---|---|
| [`telephony`](https://pub.dev/packages/telephony) 0.2.0 | **Discontinued**, ~4 years old | Don't use. |
| [`another_telephony`](https://pub.dev/packages/another_telephony) 0.4.1 (+0.5.0-pre.1) | Fork; last stable ~20 months ago | Inbox query + background incoming listener (`@pragma('vm:entry-point')` handler). Adds SEND_SMS code paths we don't want. |
| [`flutter_sms_inbox`](https://pub.dev/packages/flutter_sms_inbox) 1.0.5 | ~6 months ago, unverified uploader | Read inbox only; no incoming listener. |
| [`bank_upi_sms_parser`](https://pub.dev/documentation/bank_upi_sms_parser/latest/) | Small MIT parser | Useful as reference test data; too few banks to rely on. |

**Recommendation:** write our own minimal platform code in `android/app/src/main/kotlin/…`: a manifest `BroadcastReceiver` for `SMS_RECEIVED` that filters by sender header (only `XX-ABCDEF-T/S` bank-like headers) and stores the raw text in a small queue (or forwards to Dart via a background isolate / WorkManager), plus a `MethodChannel` `queryInbox(sinceMillis)` for backfill. Parsing stays in pure Dart (`lib/models/sms_parser/…`, unit-testable, MVC-compliant). ~1–2 days.

**Conflict with CLAUDE.md ("Flutter / Dart. Not native Kotlin"):** reading SMS always needs Android-side code; a plugin only hides it. Two choices for the owner:
- (a) **Keep the rule strictly:** use `another_telephony` (inbox query + background listener). Pin the version and wrap it behind one Dart interface (`SmsSource`), so it can be swapped if the fork goes stale.
- (b) **Small exception:** ~150 lines of Kotlin limited to "receive/query SMS → hand raw text to Dart". No logic in Kotlin. Fewer dependencies and no unused SEND_SMS code.
Default suggestion: (a) first, and move to (b) only if the plugin breaks.

---

## 2. Indian bank/UPI SMS formats

### 2.1 Sender IDs (headers)
- Format: `XY-HEADER` where `XY` = operator + circle code (e.g. `VM`, `AD`, `JD`, `JM`, `BZ`, `VK`, `AX`, `TM`…), `HEADER` = 6-char DLT header: `HDFCBK`, `SBIINB`/`SBIUPI`/`CBSSBI`/`ATMSBI`, `ICICIT`/`ICICIB`, `AXISBK`, `KOTAKB`, `INDBNK`, `IOBCHN`/`IOBNET`, `CANBNK`, `PNBSMS`, `BOIIND`, `UNIONB`, `YESBNK`, `IDFCFB`, `PAYTMB`, `AIRBNK`, `JIOPBS`, … **[secondary; list is illustrative, banks have several headers]**.
- **TRAI suffix (from ~May 2025):** DLT now appends `-P` promotional, `-S` service, `-T` transactional, `-G` government, e.g. `VM-HDFCBK-S` ([Zee Business](https://www.zeebiz.com/economy-infra/telecom/news-trai-sms-rules-2025-what-do-s-p-g-t-in-message-headers-really-mean-sms-trai-regulations-telecom-rules-avoid-sms-scams-369409), [MSG91](https://msg91.com/help/dlt-registration-in-india/suffix-in-sms-sender-id)). Transaction alerts appear as `-S` or `-T` depending on the bank's template registration **[uncertain per bank]**.
- Parsing rule: strip `^[A-Z]{2}-` prefix and `-[PSTG]$` suffix → match header against a bank table. **Drop `-P` outright** (promotions, "pre-approved loan of Rs 5,00,000" etc.).
- Some messages come from long numeric/10-digit numbers (forwarded, international roaming, RCS) — treat as low confidence.

### 2.2 Template families (what varies)
- Amount: `Rs.450`, `Rs 450.00`, `INR 450.00`, `₹450`, `Rs.1,25,000.50` (Indian grouping).
- Direction verbs: debit = `debited`, `spent`, `paid`, `sent`, `withdrawn`, `purchase`, `txn of`, `transferred to`, `auto-debit`, `deducted`; credit = `credited`, `received`, `deposited`, `refund`, `reversed`, `cashback`.
- Account: `A/c XX1234`, `a/c **1234`, `A/C X1234`, `Acct XX123`, `Card XX9876`, `card ending 9876`.
- Counterparty: `to VPA swiggy@icici`, `trf to SWIGGY`, `at AMAZON`, `Info: UPI/P2M/412345678901/SWIGGY`, `by a/c linked to VPA rahul@okaxis`, `from RAHUL K`, `;SWIGGY credited` (SBI style: "Rs X debited … trf to NAME Refno …").
- Reference: `UPI Ref 412345678901`, `UPI:412345678901`, `Ref No 4123…`, `RRN`, `IMPS Ref`, `NEFT … UTR HDFCN…`.
- Date: `05-12-26`, `05Dec26`, `05-Dec-2026`, `on date 05Dec2026`, `05/12/2026 14:32`; sometimes missing → use SMS timestamp.
- Balance: `Avl Bal Rs 12,345.67`, `Avl bal:INR …`, `Bal INR …` — parse but don't confuse with amount (first money token after a direction verb wins; ignore tokens preceded by `Bal`/`limit`/`Avl`).

### 2.3 Noise to ignore
- OTPs (`OTP`, `one time password`, `do not share`, `is your … code`), card-auth "OTP for txn of Rs…".
- Promotions/loan offers (`pre-approved`, `apply now`, `offer`, `limit of Rs`, `-P` suffix).
- Mandate set-up/notice (`mandate created`, `will be debited on`, `upcoming`, `due on`, `bill generated`, `statement for card`, `min amt due`) → *not* a transaction (optionally a reminder).
- Failed/declined (`failed`, `declined`, `could not be processed`, `insufficient`) → ignore, **unless** a later reversal arrives for an already-recorded debit.
- Balance enquiries, KYC, "your a/c is credited with interest" (that IS income — keep).

### 2.4 Duplicates
The same payment commonly produces: bank debit SMS + UPI app notification/SMS (+ sometimes a merchant SMS, + card SMS for credit-card UPI). Dedupe keys, in order:
1. **Same UPI ref / RRN (12 digits)** → same transaction, merge (keep richer merchant name).
2. Same amount, same direction, same account-last-4 (if both have it), timestamps within **±10 minutes** → probable duplicate (confidence 0.8). Different accounts → not duplicate (two cards).
3. Against **manual entries** in the app: same amount, same `day` (±1), compatible kind, no `externalRef` → show "Looks like your entry *Lunch ₹450* — link instead of adding?" rather than auto-merging.

### 2.5 Refunds / reversals
`reversed`, `refund`, `credited back`, `reversal of` + same UPI ref as an earlier debit → mark the original as cancelled (or create an offsetting entry in the same category, which keeps reports right). Without a ref: same amount, credit within 7 days, keyword refund → propose "Refund of *Amazon ₹1,299*?".

### 2.6 Parsing approach (pure Dart, ordered rule sets)
```
classify(sender, body, receivedAt):
  1. header = normalise(sender)                  // strip XY- and -S/-T/-P/-G
     if suffix == P or header not in bankHeaders ∪ upiHeaders → reject (unless user whitelisted)
  2. if body matches NOISE (OTP|offer|mandate notice|failed|bill due…) → reject/flag
  3. for family in FAMILIES (most specific first: bank-specific regexes, then generic):
        m = family.regex.firstMatch(body) → named groups amount, dir, acct, cpty, ref, date, bal
        if m: break
  4. fallback generic extractor: first money token after a direction verb; dir from verb list;
     acct from (A/c|a/c|Acct|Card)\s*(?:no\.?)?\s*[X*x]*(\d{3,4}); ref from (UPI|Ref|RRN|UTR)[^\d]{0,10}(\d{10,22});
     VPA from ([a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64})
  5. confidence = Σ(weights): amount 0.35, direction 0.25, known header 0.15, ref 0.1, counterparty 0.1, acct 0.05
     – bank-specific family match sets a floor of 0.9
  6. ≥0.8 → inbox "ready"; 0.5–0.8 → inbox "check"; <0.5 → drop (keep raw in debug log only if user opts in)
```
- Amount → paise: strip `,`, parse as decimal string, `(rupees*100 + paise)` — never via double. Reuse `parsePaise` from `lib/core/format.dart`.
- Keep a versioned rules table so new templates can be added without schema change; add a test per sample SMS. Let users "Report unparsed SMS" by copying a **redacted** text (digits masked) — never auto-upload.

### 2.7 Synthetic example SMS → expected parse
(Synthetic; numbers/VPAs made up.)

| # | Sender | Body | Expected |
|---|---|---|---|
| 1 | `VM-HDFCBK-S` | `Sent Rs.450.00 From HDFC Bank A/C *1234 To SWIGGY On 05/12/26 Ref 634512345678 Not You? Call 18002586161/SMS BLOCK UPI to 7308080808` | debit 45000 paise, acct 1234, cpty "SWIGGY", ref 634512345678, date 2026-12-05 → Food (conf 0.95) |
| 2 | `AD-SBIUPI-S` | `Dear UPI user A/C X5678 debited by 120.0 on date 05Dec26 trf to RAPIDO Refno 634598765432 If not u? call 1800111109. -SBI` | debit 12000, acct 5678, cpty "RAPIDO", ref → Transport |
| 3 | `JD-ICICIT-S` | `ICICI Bank Acct XX901 debited for Rs 1,299.00 on 04-Dec-26; AMAZON PAY credited. UPI:634511122233. Call 18002662 for dispute. SMS BLOCK 901 to 9215676766.` | debit 129900, acct 901, cpty "AMAZON PAY", ref → Shopping |
| 4 | `VK-AXISBK-T` | `INR 2,000.00 credited to A/c no. XX3456 on 05-12-26 at 09:14:22 IST by a/c linked to VPA ravi.k@okaxis (UPI Ref no 634500011122).` | credit 200000, cpty VPA ravi.k@okaxis (P2P) → **ask**: income / repayment from Ravi? |
| 5 | `BZ-KOTAKB-S` | `Rs.15000.00 debited from Kotak Bank a/c XX7788 to VPA landlord.name@oksbi on 01-12-26. UPI Ref 634533344455. Not you? Report…` | debit 1500000, P2P VPA → user rule "Rent" after first correction |
| 6 | `JM-INDBNK-T` | `Your a/c XX2211 is debited for Rs.349.00 on 05-12-2026 and credited to a/c XX0000 (UPI Ref no 634577788899) - JIO PREPAID. -Indian Bank` | debit 34900 → Bills (Jio) |
| 7 | `AX-HDFCBK-T` | `Spent Rs.2,499 On HDFC Bank Card 9876 At MYNTRA DESIGNS On 2026-12-03:21:10:05.Not You? To Block+Reissue Call 18002586161` | debit 249900, card 9876 → Shopping. (Credit card: note it's a card spend, not bank outflow) |
| 8 | `VM-ICICIT-S` | `Dear Customer, Rs 1,299.00 has been reversed to your ICICI Bank Acct XX901 for UPI Ref 634511122233.` | credit/refund, links to #3 by ref → cancel/offset Amazon |
| 9 | `VM-SBIINB-T` | `Dear Customer, your UPI txn of Rs.500 to zomato@hdfcbank has FAILED. Amount if debited will be reversed.` | **ignore** (failed) |
| 10 | `AD-HDFCBK-S` | `OTP is 482913 for txn of INR 5,000.00 at FLIPKART on HDFC Bank card ending 9876. Valid till 21:15. Do not share OTP` | **ignore** (OTP; also hidden 3 h on Android 17) |
| 11 | `VM-IOBCHN-T` | `Your a/c no. XXXXX4455 is credited by Rs.52,000.00 on 01-12-2026 by NEFT ACME TECH PVT LTD UTR N33526123456. -IOB` | credit 5200000 → Income: Salary (keyword NEFT + company, monthly recurrence) |
| 12 | `JD-ICICIB-S` | `Rs 5000.00 debited from A/c XX901 towards ACH D- ZERODHA BROKING / UMRN ICIC70000123 on 05-Dec-26.` | debit 500000 → **investment** kind (Zerodha/ACH SIP) |
| 13 | `VM-PAYTMB-P` | `Get a pre-approved loan up to Rs 5,00,000! Apply now…` | **ignore** (-P suffix + offer words) |

Duplicate example: #1 plus a PhonePe/GPay notification "Paid ₹450 to Swiggy" within 2 minutes with the same UPI ref → one inbox item.

---

## 3. Statement import

### 3.1 What exports actually exist
| Source | Export | Notes |
|---|---|---|
| **Paytm UPI** | **PDF and Excel**, any date range / financial year (Excel added Mar 2025) — [Paytm blog](https://paytm.com/blog/payments/paytm-expands-upi-statement-downloads-with-excel-format-for-easy-tax-filing-and-expense-tracking) **[secondary/vendor]** | Best UPI-app source. Covers UPI from all linked banks done via Paytm. Password: not mentioned **[uncertain]**. |
| **PhonePe** | History → **Download Statement** → choose months/FY → emailed **PDF** (email must be verified) — [PhonePe help](https://cms.phonepe.com/en/myhelp/bank-accounts-bhim-upi-debitcredit-cards/transaction-statement/how-do-i-get-statement-my-payments-phonepe) | PDF only **[verified for PDF]**; PDF may be password protected (commonly the registered mobile number) **[uncertain]**. |
| **Google Pay (India)** | Takeout has a "Google Pay" product, and GPay activity is on a separate My Activity page ([Google help](https://support.google.com/googlepay/answer/9015738?hl=en)). Format of India UPI history in Takeout is **not documented**; community reports describe an HTML "My Activity" file with "Paid ₹X to Y using Bank Account XXXX" lines **[uncertain]**. GPay history only covers GPay payments ([help](https://support.google.com/pay/india/answer/7430307?hl=en)). | Low priority; maybe a dedicated HTML parser later if a user provides a sample. |
| **Bank net banking** | HDFC: password-protected PDF (password = Customer ID) per [HDFC blog](https://www.hdfc.bank.in/blogs/digital-banking-1/download-account-statement-via-netbanking); net banking also offers XLS / "Delimited" text **[secondary]**. SBI, ICICI, Axis, Kotak, Indian Bank, IOB: PDF + Excel (XLS/XLSX) via net banking is typical **[secondary/uncertain per bank]**. | Many bank "XLS" files are actually HTML tables or old BIFF `.xls` — the `excel` Dart package reads **XLSX only** (MIT, last release ~2 years ago). Ask users to "Save as CSV" or handle HTML-table XLS with a small parser. |
| **Emailed e-statements** | Password-protected PDFs; formats differ per bank (name+DOB, Customer ID, mobile digits+DOB…) and sources conflict ([ClearTax SBI](https://cleartax.in/s/sbi-statement-password), [HDFC](https://cleartax.in/s/hdfc-bank-statement-password), [Axis](https://cleartax.in/s/axis-bank-statement-password)) | Just prompt for the password; never store it. |

### 3.2 Realistic order
1. **CSV + XLSX** with a generic **column-mapping** screen (pick header row; map Date / Description(Narration) / Debit / Credit *or* Amount+Dr/Cr / Ref / Balance; choose date format; preview 5 rows; save mapping as a "profile" keyed by the header signature so next import is one tap). Ship presets for Paytm Excel and 3–4 big banks once samples are available.
2. **PDF (text-based, optionally password-protected)**: extract text with positions → group into lines by y → detect the transaction table by the date-at-start pattern + 2–3 money columns → same mapping UI. Bank PDFs are text PDFs (not scans), so extraction is reliable for content but **column reconstruction is the hard part** (wrapped narrations spanning 2–3 lines, page headers/footers repeated, "Opening balance"/"Closing balance" rows). Use the **running balance** to validate direction: `prevBal - debit + credit == bal`; this auto-detects debit/credit columns and catches parse errors.
3. Scanned PDFs (OCR) — out of scope.

### 3.3 Dart/Flutter libraries
| Need | Option | Licence / notes |
|---|---|---|
| CSV | `csv` package or a 40-line hand parser | handle quoted commas, BOM, `;` delimiters |
| XLSX | [`excel`](https://pub.dev/packages/excel) 4.0.6 | MIT; XLSX only; ~2 years since last release |
| PDF text (+password) | [`pdfrx`](https://pub.dev/packages/pdfrx) 3.x | **MIT**, PDFium native (adds a few MB to APK **[uncertain size]**); `passwordProvider` for encrypted PDFs; `loadText()` returns text fragments with char rects (API merged in 2.1.x) ([changelog](https://pub.dev/packages/pdfrx/changelog)) |
| PDF text (+password) | [`syncfusion_flutter_pdf`](https://pub.dev/packages/syncfusion_flutter_pdf) 35.x | **Commercial**; free Community Licence if < US$1M revenue, ≤5 devs, ≤10 employees ([Syncfusion](https://www.syncfusion.com/products/communitylicense)); pure Dart; `PdfTextExtractor` with bounds, decrypts encrypted docs. Licence nag/registration required — awkward for an open-source GitHub app. |
| File pick | `file_picker` | standard; or Android share intent ("Open with Budget Tracker") |

**Pick `pdfrx`** (MIT, PDFium is very robust) unless APK size is a concern; Syncfusion is the pure-Dart alternative with licence strings attached.

---

## 4. Categorisation (on-device, private)

### 4.1 Pipeline (first hit wins)
1. **Exact user rule** — learned from corrections, keyed by normalised payee (VPA if present, else cleaned merchant name): "always categorise `landlord.name@oksbi` as Rent". Created silently after the user picks the same category twice for the same payee, or explicitly via a checkbox "Always use this for SWIGGY". Highest confidence (0.95).
2. **Built-in merchant dictionary** (pattern → suggested category *name* + kind), shipped as a Dart const map / JSON asset, matched on tokens of the cleaned payee and VPA user-part:
   - Food: swiggy, zomato, eatsure, dominos, mcdonald, kfc, starbucks, blinkit*, zepto*, bigbasket*, instamart* (*groceries → "Groceries" if the user has it)
   - Transport: uber, ola, rapido, irctc, redbus, metro (bmrcl, dmrc, cmrl), fastag, indian oil/iocl/bpcl/hpcl (fuel), makemytrip/goibibo (travel)
   - Bills: jio, airtel, vi/vodafone, bsnl, act fibernet, tata play, bescom, tneb/tangedco, msedcl, bses, adani electricity, mahanagar gas, indane/bharat gas, lic (insurance), broadband
   - Shopping: amazon, flipkart, myntra, ajio, meesho, nykaa, croma, reliance digital, decathlon, ikea
   - Health: apollo, 1mg/tata 1mg, pharmeasy, netmeds, medplus, practo, hospital, clinic, diagnostics, lab
   - Entertainment: netflix, hotstar/jiohotstar, spotify, bookmyshow, prime video, youtube premium
   - Investment (kind = investment): zerodha, groww, upstox, kuvera, coin, paytm money, "amc", "mutual fund", "sip", bse star mf, nse clearing, icici pru amc, ppf, nps, "ach d-" with AMC/broker
   - Income (kind = income): salary/"sal" + NEFT/IMPS from a company name, interest ("int.pd", "interest"), dividend, refund→offset
   - Rent / EMI (obligation): "rent", nobroker, "emi", "loan", "ecs"/"nach" with lender name (bajaj fin, hdfc loan)
   - Cash: "atm wdl", "cash withdrawal" → Cash (or ask)
3. **VPA heuristics** **[heuristic, not authoritative — NPCI identifies merchants by MCC, which SMS/statements rarely show ([NPCI circular](https://www.npci.org.in/PDF/npci/upi/circular/2017/Circular18_BankCompliances_to_enbaleUPIMerchantecosystem_0.pdf))]**:
   - Merchant-looking: `paytmqr…@paytm`, `q123456789@ybl`, `…@okbizaxis`/`okbizicici`, `bharatpe.…@…`, `…rzp@…`/`razorpay`, `…@yespay`, `…@axisb`/`@icici` with a brand user-part (`swiggy@icici`, `zomato-order@ptybl`), `…@hdfcbank` with `.payu`/`.cf`/`cashfree`, `gpay-1234…@okbizaxis`. Narrations with `UPI/P2M/` or `P2M` → merchant.
   - Person-looking: `firstname.lastname@okaxis/oksbi/okhdfcbank/okicici/ybl/ibl/axl/paytm`, 10-digit mobile `98xxxxxxxx@ybl`, narration `UPI/P2A/` or `P2P`.
   - P2P → don't guess a category: ask "Payment to **Ravi K** — expense, lent, paid back, or rent?" and match the name/VPA to the app's **Person** records (the app already has contacts integration) → kind lent/paidBack/repayment/borrowed.
4. **Keyword rules on narration** (e.g. "ATM", "NEFT", "IMPS", "INT.PD", "CHRG"/"charges"/"GST" → Bank charges).
5. **Amount/recurrence hints** (same payee, same amount monthly → likely bill/rent/SIP; mark obligation).
6. **Else → ask** (inbox item with top-3 suggestions from the user's most-used categories).

Confidence threshold: auto-fill category if ≥0.8 but **still require one tap to confirm** in v1 (builds trust, avoids silent wrong data). Later setting: "Auto-add when confident" for rule-matched payees.

### 4.2 Expected accuracy (honest)
- No good public benchmark for Indian UPI SMS. Related: an ML study on SME bank transactions got **73.5 %** overall, **90 %** on high-confidence predictions ([arXiv 2508.05425](https://arxiv.org/html/2508.05425v1)); industry (Plaid, TrueLayer) uses rules first with ML as fallback ([TrueLayer](https://truelayer.com/blog/transaction-classification-ai/), [Plaid](https://plaid.com/blog/making-sense-of-messy-data/)).
- My estimate **[uncertain]**: dictionary alone covers ~50–70 % of an Indian urban user's *count* of UPI transactions (big brands dominate), but much less by *amount* (rent, P2P transfers, local shops). P2P is typically 30–50 % of UPI count → always "ask" the first time. With learned payee rules, after 3–4 weeks most repeat payees are auto-suggested correctly (85–95 % of recurring ones).

### 4.3 Optional LLM (opt-in only)
- Cloud LLM (send cleaned merchant string + amount, never full SMS/account numbers) would lift the "unknown merchant" bucket, but **breaks the offline/private promise**, needs an API key/cost, and is a Play data-safety disclosure item. Present as off-by-default "Smart suggestions (sends merchant names to …)".
- On-device small model (e.g. Gemini Nano via ML Kit GenAI on supported phones, or a tiny TFLite text classifier) keeps privacy but limited device support/APK size **[uncertain availability]**. Not worth it before the rule system is in place.

### 4.4 Mapping to this app's model
Current `Entry`: `kind`, `amountPaise`, `day` (days since epoch), `category` (name of a user `BudgetCategory`), `personId`, `note`, `batchId`.

Proposed (no change to existing semantics):
- New table **`import_inbox`** (pending, not yet entries): `id, source (sms|notification|statement), raw_hash UNIQUE, received_at, amount_paise, direction (debit|credit), account_last4, counterparty, vpa, ref_no, txn_day, suggested_kind, suggested_category, suggested_person_id, confidence, status (pending|added|ignored|duplicate), entry_id`.
- New table **`payee_rules`**: `payee_key UNIQUE, kind, category, person_id, hits, updated_at`.
- `Entry` gains optional `external_ref` (UPI ref / statement row hash) and `source` — used for dedupe; a DB migration in `SqfliteRepository`, mirrored in `MemoryRepository`.
- Direction → kind: debit → expense (default) | investment (dictionary) | lent / paidBack (P2P + person chosen); credit → income | repayment (P2P from a person with an open receivable — the ledger already knows receivables) | borrowed; refund → negative offset/cancel of original.
- Suggested category is a *name*; if the user has no such master record, offer "+ Create Food" through the existing `LinkField` flow (master data stays user-owned, per CLAUDE.md — no hard-coded pick lists, the dictionary only proposes names).
- Imported entries count as "logged" days for streak/missed-day logic only once confirmed.
- Dedupe vs manual entries as §2.4(3): suggest link, never auto-delete.
- Pure parser/categoriser code in `lib/models/import/` (no Flutter imports), controller `ImportInboxController`, views for the inbox and the column mapper.

---

## 5. Recommendation

### Verdict on SMS
- **GitHub-released APK: yes, do it** — opt-in, local-only, with a 3-screen onboarding (why → "Allow restricted settings" guide → grant SMS). No Play review applies. Plan for developer verification before the 2027 global rollout.
- **Play Store: optional, separate flavor.** The policy *does* list budget-tracking SMS money management as an exception, but expect review friction and possible revocation. If publishing on Play, ship a build flavor **without** SMS permissions first (statement import + share-to-app + optional NotificationListener), and apply for the SMS exception only once the app is clearly SMS-centric. Never ship SMS permissions in a Play build without an approved declaration — that risks app removal.

### Phased plan
| Phase | Scope | Effort (1 dev) | Risks |
|---|---|---|---|
| **0. Core** | Pure-Dart `TransactionParser` (SMS text) + `Categoriser` (rules, dictionary, VPA heuristics) + unit tests with ~50 synthetic SMS/narrations; `import_inbox` + `payee_rules` tables; inbox UI ("₹450 at Swiggy → Food ✓ / change"), learn-from-correction. | 4–6 days | Dictionary quality; UX of the review inbox. |
| **1. Statement import** | File pick/share-intent; CSV + XLSX; column mapper with saved profiles; dedupe by ref/hash and vs manual entries; Paytm Excel preset. | 4–5 days | Bank file quirks (HTML-as-XLS, merged headers, Dr/Cr columns). Needs real (redacted) samples from the owner. |
| **2. SMS (GitHub build)** | `another_telephony` behind an `SmsSource` interface (or own Kotlin channel); header filter; backfill last 90 days on opt-in; local notification "tap to categorise"; restricted-settings onboarding. | 3–4 days | Template drift per bank; OEM differences; Android 17 OTP edge cases. |
| **3. PDF statements** | `pdfrx` text + positions, password prompt, table reconstruction with balance check, same mapper. | 5–8 days | Layout variety per bank; wrapped narrations. |
| 4. Extras | NotificationListener for UPI apps (optional), refunds linking, recurrence detection, Play flavor, opt-in LLM. | later | Policy/UX. |

Suggested first deliverable to the owner: **Phase 0 + 1** (works on any install channel, zero sensitive permissions), then Phase 2 for the GitHub APK.

### Privacy wording (draft for the app)
> **Your messages never leave your phone.** If you turn on *Read bank SMS*, Budget Tracker scans only messages from bank and UPI senders, picks out the amount, payee and date, and shows them to you to confirm. It does not upload, store or share your SMS. Other messages (personal chats, OTPs) are ignored and never saved. Statements you import are read on your phone and deleted from the app after import; passwords are used once and not stored. You can turn this off anytime in Settings, and Android will stop the app from reading SMS.

(For Play: mirror this in the Data safety form — "SMS: collected? No (processed on device only, not transmitted)"; and show a prominent disclosure screen before the permission prompt.)

### Open items / to verify
- Exact Android 15–17 restricted-settings behaviour for SMS on Samsung/Xiaomi/Vivo skins (test on owner's phone).
- GPay Takeout content for India UPI (need one real export sample).
- Each bank's current net-banking export formats (need a redacted sample from the owner's banks: e.g. Indian Bank/IOB/SBI).
- Whether PhonePe/Paytm statement PDFs are password protected.
- Whether any bank alert SMS is classified as "contains OTP" by Android 17.

---

## Sources
- Google Play SMS/Call Log policy: https://support.google.com/googleplay/android-developer/answer/9047303 · exceptions table: https://support.google.com/googleplay/android-developer/answer/10208820?hl=en · policy preview: https://support.google.com/googleplay/android-developer/answer/13986130
- Android 17 behavior changes (OTP SMS protection): https://developer.android.com/about/versions/17/behavior-changes-17?hl=en · all apps: https://developer.android.com/about/versions/17/behavior-changes-all
- Restricted settings: https://support.google.com/android/answer/12623953?hl=en · https://www.androidauthority.com/android-15-enhanced-confirmation-mode-3436697 · https://androidauthority.com/android-15-restricted-settings-sideloading-3481098 · https://community.appinventor.mit.edu/t/sendmessagedirect-messagereceived-setting-sms-permissions-on-android-16/173745
- Developer verification: https://developer.android.com/developer-verification/guides?hl=en · https://support.google.com/android-developer-console/answer/16561738 · https://www.androidauthority.com/android-sideloading-changes-timeline-3679204/
- Flutter packages: https://pub.dev/packages/telephony · https://pub.dev/packages/another_telephony · https://pub.dev/packages/flutter_sms_inbox · https://pub.dev/documentation/bank_upi_sms_parser/latest/ · https://pub.dev/packages/pdfrx · https://pub.dev/packages/pdfrx/changelog · https://pub.dev/packages/syncfusion_flutter_pdf · https://www.syncfusion.com/products/communitylicense · https://pub.dev/packages/excel
- TRAI header suffixes: https://www.zeebiz.com/economy-infra/telecom/news-trai-sms-rules-2025-what-do-s-p-g-t-in-message-headers-really-mean-sms-trai-regulations-telecom-rules-avoid-sms-scams-369409 · https://msg91.com/help/dlt-registration-in-india/suffix-in-sms-sender-id
- SMS formats/parsers: https://trenziq.web.app/blogs/understanding-upi-bank-sms.html · https://saurabhgupta050890.github.io/transaction-sms-parser · https://gist.github.com/vs4vijay/925ebb800407535ad412982033771faa
- Exports: https://paytm.com/blog/payments/paytm-expands-upi-statement-downloads-with-excel-format-for-easy-tax-filing-and-expense-tracking · https://cms.phonepe.com/en/myhelp/bank-accounts-bhim-upi-debitcredit-cards/transaction-statement/how-do-i-get-statement-my-payments-phonepe · https://support.google.com/googlepay/answer/9015738?hl=en · https://support.google.com/pay/india/answer/7430307?hl=en · https://www.hdfc.bank.in/blogs/digital-banking-1/download-account-statement-via-netbanking · https://cleartax.in/s/sbi-statement-password · https://cleartax.in/s/hdfc-bank-statement-password · https://cleartax.in/s/axis-bank-statement-password
- UPI P2P/P2M: https://www.npci.org.in/PDF/npci/upi/circular/2017/Circular18_BankCompliances_to_enbaleUPIMerchantecosystem_0.pdf · https://cashfree.com/blog/vpa-in-upi/
- Categorisation accuracy: https://arxiv.org/html/2508.05425v1 · https://truelayer.com/blog/transaction-classification-ai/ · https://plaid.com/blog/making-sense-of-messy-data/
