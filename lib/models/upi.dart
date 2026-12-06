/// UPI payment links: reading a scanned QR, building the `upi://pay` intent and
/// reading what the UPI app sends back. Pure Dart, no I/O.
///
/// The result comes from the UPI app on the phone, not from a bank server, so it is
/// a claim, not proof. Only a clear SUCCESS is saved without asking; everything
/// else asks the user (see [UpiOutcome]).
library;

final _vpa = RegExp(r'^[A-Za-z0-9.\-_]{2,256}@[A-Za-z][A-Za-z0-9.\-]{1,64}$');

/// A person or shop that can be paid by UPI ID (VPA).
class UpiPayee {
  final String vpa;
  final String name;

  /// Merchant category code from a shop QR; `null` or `0000` means a person.
  final String? merchantCode;

  /// Amount fixed by the QR (dynamic QR at a till), in paise; `null` when the payer types it.
  final int? fixedAmountPaise;

  /// Every parameter of the scanned QR (lower-case keys).
  final Map<String, String> qrParams;

  /// The scanned text as is, sent back unchanged (re-encoding can break a signed shop QR).
  final String? rawQr;

  const UpiPayee({required this.vpa, required this.name, this.merchantCode, this.fixedAmountPaise, this.qrParams = const {}, this.rawQr});

  bool get isMerchant => merchantCode != null && merchantCode != '0000';
  bool get isSigned => qrParams.containsKey('sign');

  static bool validVpa(String s) => _vpa.hasMatch(s.trim());

  /// Payee typed by hand (UPI ID + optional name).
  factory UpiPayee.manual(String vpa, [String name = '']) {
    final v = vpa.trim();
    return UpiPayee(vpa: v, name: name.trim().isEmpty ? v.split('@').first : name.trim());
  }

  /// Reads a scanned QR. Returns null when it is not a usable UPI payment QR.
  static UpiPayee? fromQr(String raw) {
    final text = raw.trim();
    if (!text.toLowerCase().startsWith('upi://pay')) return null;
    final Uri uri;
    try {
      uri = Uri.parse(text);
    } on FormatException {
      return null;
    }
    // Keys are case-insensitive in practice (PA=, Pa=); keep the first of each.
    final params = <String, String>{};
    try {
      for (final e in uri.queryParametersAll.entries) {
        params.putIfAbsent(e.key.toLowerCase(), () => e.value.isEmpty ? '' : e.value.first);
      }
    } on FormatException {
      return null;
    }
    final vpa = params['pa']?.trim() ?? '';
    if (!validVpa(vpa)) return null;
    final name = (params['pn'] ?? '').trim();
    return UpiPayee(
      vpa: vpa,
      name: name.isEmpty ? vpa.split('@').first : name,
      merchantCode: params['mc'],
      fixedAmountPaise: parseUpiAmount(params['am']),
      qrParams: params,
      rawQr: text,
    );
  }
}

/// "150", "150.5", "150.50" → paise. Null for blank or invalid (or ≤ 0).
int? parseUpiAmount(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^\s*(\d{1,9})(?:\.(\d{1,2}))?\s*$').firstMatch(s);
  if (m == null) return null;
  final paise = int.parse(m[1]!) * 100 + int.parse((m[2] ?? '0').padRight(2, '0'));
  return paise > 0 ? paise : null;
}

String _rupees(int paise) => '${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}';

/// The `upi://pay` link handed to the UPI app.
///
/// A scanned QR is sent back exactly as scanned; only a missing amount (and, for an
/// unsigned QR, our reference and note) is appended. Values are percent-encoded with
/// `%20` for spaces and a literal `@`, the form UPI apps expect.
Uri buildUpiPayUri(UpiPayee payee, {required int amountPaise, required String txnRef, String note = ''}) {
  final n = note.trim();
  final add = <String, String>{
    if (payee.fixedAmountPaise == null) 'am': _rupees(amountPaise),
    if (!payee.isSigned && !payee.qrParams.containsKey('tr')) 'tr': txnRef,
    if (!payee.isSigned && n.isNotEmpty && !payee.qrParams.containsKey('tn')) 'tn': n.length > 50 ? n.substring(0, 50) : n,
  };
  final raw = payee.rawQr;
  if (raw != null) {
    final q = payee.qrParams;
    final extra = {
      for (final e in add.entries)
        if (e.key != 'am' || !q.containsKey('am') || q['am']!.isEmpty) e.key: e.value,
    };
    // a blank "am=" in the QR is replaced, not duplicated
    var base = raw.replaceAll(RegExp(r'([?&])am=(&|$)', caseSensitive: false), r'$1').replaceAll(RegExp(r'[?&]$'), '');
    if (!q.containsKey('cu')) extra['cu'] = 'INR';
    return Uri.parse(extra.isEmpty ? base : '$base${base.contains('?') ? '&' : '?'}${_query(extra)}');
  }
  return Uri.parse('upi://pay?${_query({'pa': payee.vpa, 'pn': payee.name, ...add, 'cu': 'INR'})}');
}

String _enc(String v) => Uri.encodeComponent(v).replaceAll('%40', '@');
String _query(Map<String, String> m) => m.entries.map((e) => '${e.key}=${_enc(e.value)}').join('&');

enum UpiStatus {
  /// The app says the money went. Saved without asking.
  success,

  /// The app says it failed. Nothing is saved.
  failure,

  /// The bank has not answered yet. Ask the user.
  submitted,

  /// The user came back without paying, or the app sent nothing. Ask the user.
  noResult,
}

class UpiOutcome {
  final UpiStatus status;

  /// Bank reference (the 12-digit number in the bank SMS) when the app sends one.
  final String? ref;
  final String raw;

  const UpiOutcome(this.status, {this.ref, this.raw = ''});

  /// Only a clear success is trusted; anything else needs the user's answer.
  bool get needsAsking => status == UpiStatus.submitted || status == UpiStatus.noResult;

  /// Reads the app's reply, e.g. `txnId=..&responseCode=00&Status=SUCCESS&txnRef=..&ApprovalRefNo=..`.
  static UpiOutcome parse(String? response) {
    final raw = response?.trim() ?? '';
    if (raw.isEmpty) return const UpiOutcome(UpiStatus.noResult);
    final kv = <String, String>{};
    for (final part in raw.split('&')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      String v = part.substring(i + 1).trim();
      try {
        v = Uri.decodeQueryComponent(v);
      } on ArgumentError {
        // keep it raw
      }
      kv.putIfAbsent(part.substring(0, i).trim().toLowerCase(), () => v);
    }
    final s = (kv['status'] ?? '').toUpperCase();
    final status = switch (s) {
      'SUCCESS' => UpiStatus.success,
      'FAILURE' || 'FAILED' => UpiStatus.failure,
      'SUBMITTED' || 'PENDING' => UpiStatus.submitted,
      _ => UpiStatus.noResult,
    };
    String? ref;
    for (final k in ['approvalrefno', 'txnid']) {
      final v = kv[k];
      if (v != null && RegExp(r'^[A-Za-z0-9]{6,}$').hasMatch(v) && !const {'null', 'undefined'}.contains(v.toLowerCase()) && !RegExp(r'^0+$').hasMatch(v)) {
        ref = v;
        break;
      }
    }
    return UpiOutcome(status, ref: ref, raw: raw);
  }
}
