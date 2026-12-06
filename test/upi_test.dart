import 'package:budget_tracker/models/upi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UpiPayee.fromQr', () {
    test('reads a shop QR: name, merchant code, no fixed amount', () {
      final p = UpiPayee.fromQr('upi://pay?pa=saravanabhavan@icici&pn=Saravana%20Bhavan&mc=5812&cu=INR')!;
      expect(p.vpa, 'saravanabhavan@icici');
      expect(p.name, 'Saravana Bhavan');
      expect(p.isMerchant, isTrue);
      expect(p.fixedAmountPaise, isNull);
    });
    test('keys in any case; "+" in name; fixed amount', () {
      final p = UpiPayee.fromQr('UPI://pay?PA=ravi.k@okaxis&PN=Ravi+Kumar&AM=150.5')!;
      expect(p.vpa, 'ravi.k@okaxis');
      expect(p.name, 'Ravi Kumar');
      expect(p.isMerchant, isFalse);
      expect(p.fixedAmountPaise, 15050);
    });
    test('name falls back to the UPI ID handle', () {
      expect(UpiPayee.fromQr('upi://pay?pa=shop123@ybl')!.name, 'shop123');
    });
    test('rejects non-UPI and bad UPI IDs', () {
      expect(UpiPayee.fromQr('https://example.com'), isNull);
      expect(UpiPayee.fromQr('upi://pay?pn=NoId'), isNull);
      expect(UpiPayee.fromQr('upi://pay?pa=not-an-id'), isNull);
      expect(UpiPayee.fromQr('upi://mandate?pa=a@b'), isNull);
    });
  });

  test('parseUpiAmount', () {
    expect(parseUpiAmount('150'), 15000);
    expect(parseUpiAmount('150.5'), 15050);
    expect(parseUpiAmount('0.01'), 1);
    expect(parseUpiAmount('0'), isNull);
    expect(parseUpiAmount('1,200'), isNull);
    expect(parseUpiAmount(null), isNull);
  });

  group('buildUpiPayUri', () {
    test('spaces are %20 and @ stays literal; a scanned QR is sent as scanned plus the amount', () {
      final m = buildUpiPayUri(UpiPayee.manual('ram@okaxis', 'Ram Stores'), amountPaise: 100, txnRef: 'BT1').toString();
      expect(m, contains('pa=ram@okaxis'));
      expect(m, contains('pn=Ram%20Stores'));
      const raw = 'upi://pay?pa=shop@icici&pn=Big%20Shop&mc=5812&sign=XYZ';
      expect(buildUpiPayUri(UpiPayee.fromQr(raw)!, amountPaise: 25000, txnRef: 'BT2').toString(), '$raw&am=250.00&cu=INR');
    });
    test('a typed payee gets amount with 2 decimals, INR, ref and note', () {
      final u = buildUpiPayUri(UpiPayee.manual('ravi@okaxis', 'Ravi'), amountPaise: 120050, txnRef: 'BT1', note: 'Dinner');
      expect(u.scheme, 'upi');
      expect(u.host, 'pay');
      expect(u.queryParameters, {'pa': 'ravi@okaxis', 'pn': 'Ravi', 'am': '1200.50', 'cu': 'INR', 'tr': 'BT1', 'tn': 'Dinner'});
    });
    test('a scanned QR keeps its own parameters', () {
      final p = UpiPayee.fromQr('upi://pay?pa=shop@icici&pn=Shop&mc=5812&tr=SHOPREF&tn=Bill')!;
      final q = buildUpiPayUri(p, amountPaise: 50000, txnRef: 'BT2', note: 'Mine').queryParameters;
      expect(q['tr'], 'SHOPREF');
      expect(q['tn'], 'Bill');
      expect(q['mc'], '5812');
      expect(q['am'], '500.00');
    });
    test('a signed QR is not changed except a missing amount', () {
      final p = UpiPayee.fromQr('upi://pay?pa=shop@icici&pn=Shop&mc=5812&sign=abc')!;
      final q = buildUpiPayUri(p, amountPaise: 50000, txnRef: 'BT3', note: 'Mine').queryParameters;
      expect(q.containsKey('tr'), isFalse);
      expect(q.containsKey('tn'), isFalse);
      expect(q['sign'], 'abc');
      expect(q['am'], '500.00');
    });
    test('a fixed QR amount is left as the QR has it', () {
      final p = UpiPayee.fromQr('upi://pay?pa=shop@icici&am=99.00')!;
      expect(buildUpiPayUri(p, amountPaise: 1, txnRef: 'x').queryParameters['am'], '99.00');
    });
  });

  group('UpiOutcome.parse', () {
    test('Paytm/GPay style success with the bank reference', () {
      final o = UpiOutcome.parse('txnId=PTM123&responseCode=00&Status=SUCCESS&txnRef=BT1&ApprovalRefNo=634829104472');
      expect(o.status, UpiStatus.success);
      expect(o.ref, '634829104472');
      expect(o.needsAsking, isFalse);
    });
    test('lower-case keys; no approval ref → txnId', () {
      final o = UpiOutcome.parse('status=success&txnId=AXI9876543');
      expect(o.status, UpiStatus.success);
      expect(o.ref, 'AXI9876543');
    });
    test('failure, submitted, empty and junk', () {
      expect(UpiOutcome.parse('Status=FAILURE&txnId=x').status, UpiStatus.failure);
      expect(UpiOutcome.parse('Status=SUBMITTED').status, UpiStatus.submitted);
      expect(UpiOutcome.parse('Status=SUBMITTED').needsAsking, isTrue);
      expect(UpiOutcome.parse(null).status, UpiStatus.noResult);
      expect(UpiOutcome.parse('').needsAsking, isTrue);
      expect(UpiOutcome.parse('weird').status, UpiStatus.noResult);
    });
    test('"null" reference values are ignored', () {
      expect(UpiOutcome.parse('Status=SUCCESS&ApprovalRefNo=null&txnId=T9T9T9T9').ref, 'T9T9T9T9');
      expect(UpiOutcome.parse('Status=SUCCESS&ApprovalRefNo=NA&txnId=0000000').ref, isNull);
    });
  });
}
