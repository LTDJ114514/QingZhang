import 'dart:io';

import '../lib/book.dart';
import '../lib/legacy.dart';

void main(List<String> args) {
  var passes = 0;
  void check(bool result) {
    if (!result) throw StateError('failed at ${passes + 1}');
    passes++;
  }

  const sample = '''债
姓名
▶借款日期:年月日
▶金额:元
▶还款状态:
一、他人欠我
小蓝
▶借款日期:
▸2025年２月１２日借款金额１０元
▸2025.2.12借出50元
▶还款状态:
▸2025.2.12还款30元
▶当前欠
款:10+50-
30=3
0元（截至2025.2.12）
姓名：小青
借款日期：2025年3月9日
金额：2.5元
还款状态：''';
  final d = parseNote(sample);
  check(d.issues.isEmpty && d.rows.length == 4 && d.expected['小蓝'] == 3000);
  final b = Book();
  final imported = d.merge(b);
  check(
    imported.people.length == 2 && imported.total() == 3250 && b.total() == 0,
  );
  check(imported.splits.values.single.length == 2);
  final again = parseNote(sample, current: imported);
  check(again.selected.isEmpty && again.blocker != null);
  check(parseNote(sample.replaceFirst('借出50', '借出51')).mismatch('小蓝'));
  check(parseNote('小蓝\n2025/02/30借款10元').issues.isNotEmpty);
  check(parseNote('小蓝\n2025-01-01借款1.234元').issues.isNotEmpty);
  check(
    parseNote('小蓝\n2025-01-01借款10元\n二、我欠别人\n王明\n2025-01-01借款50元').blocker !=
        null,
  );
  check(parseNote('小蓝\n2025-01-01借款10元\n2025.2.2借入20元').issues.isNotEmpty);
  check(parseNote('小蓝\n2025.1.1借款10元\n2025.1.1借款10元').rows.last.check);
  final mix = parseNote(
    '小蓝\n2025/01/01借款100元\n2025/02/01车费支付22元\n2025/03/01酬劳5元\n2025/04/01高速费18元',
  );
  check(
    mix.additional == 9100 &&
        mix.blocker != null &&
        mix.rows.where((r) => r.check).length == 3,
  );
  final partial = parseNote(
    '小蓝\n2025.2.12借款50元\n2025.5.2还款5元',
    current: imported,
  );
  check(partial.blocker != null && partial.selected.length == 1);
  partial.confirmedNames.add('小蓝');
  check(partial.merge(imported).total() == 2750 && imported.total() == 3250);
  bool blocked = false;
  try {
    parseNote('姓名:测试甲\n2025.2.1还款50元').merge(b);
  } on String {
    blocked = true;
  }
  check(blocked && b.entries.isEmpty);
  check(parseNote('小蓝\n2025.01.01借款10元\n小蓝\n2025.01.02还款1元').issues.isNotEmpty);
  check(
    parseNote('小蓝\n2025.01.01借款10元\n2025.2.1借款10元\n当前欠款:20元').blocker == null,
  );
  check(parseNote('小青\n2025年4月1日借出1,200.88元（房租）').rows.first.memo == '房租');
  check(parseNote('小青\n2025.4.1借出1,200.88元').additional == 120088);
  check(parseNote('小青\n2025.4.1借出1,20元').issues.isNotEmpty);
  check(parseNote('小青\n2025.4.1借出10元还款5元').issues.isNotEmpty);
  check(parseNote('小青\n2025.1.1 +100元\n2025.2.2 -20元').additional == 8000);
  check(
    parseNote('小青\n2025.1.1借出50元\n还款日期：2025.1.2\n金额:40元').additional == 1000,
  );
  check(parseNote('小青\n2025.1.1借出50元\n还款状态:已结清').blocker != null);
  check(parseNote('小青\n025.1.1借出50元').issues.isNotEmpty);
  final partialYear = parseNote('小青\n2025.1.1借出50元\n025.2.1还款5元');
  check(
    partialYear.rows.last.check && partialYear.rows.last.date == '2025-02-01',
  );
  check(
    parseNote('小青\n2025，1，2借出10元\n2025.1.3还款1元\n剩余欠款:10-1').blocker == null,
  );
  check(
    parseNote('小青\n2025.1.1借出10元\n2025.1.3还款1元\n剩余欠款:10-2').blocker != null,
  );
  check(parseNote('2025.1.1借款10元\n他人欠我\n小青\n2025.2.1借出20元').issues.isNotEmpty);
  check(
    parseNote('小青\n2025.1.1借款10元\n2025.1.1还款10元\n当前欠款:0元').merge(b).total() ==
        0,
  );
  check(
    parseNote('小青\n2025.1.1借款10元\n2025.1.1还款10元\n当前欠款:0元').rows.length == 2,
  );
  if (args.length > 1) {
    final actual = parseNote(File(args[1]).readAsStringSync());
    final wanted = parseNote(File(args.first).readAsStringSync());
    check(actual.issues.isEmpty && actual.rows.length == wanted.rows.length);
    for (final (i, r) in wanted.rows.indexed) {
      final other = actual.rows[i];
      if (r.type != other.type ||
          r.fingerprint != other.fingerprint ||
          r.memo != other.memo)
        throw StateError('OCR mismatch: $i');
    }
    check(actual.additional == wanted.additional);
  }
  print('$passes legacy checks passed');
}
