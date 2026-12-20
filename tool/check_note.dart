import 'dart:io';
import '../lib/book.dart';
import '../lib/legacy.dart';

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('dart tool/check_note.dart 旧账.txt');
    exitCode = 64;
    return;
  }
  try {
    final d = parseNote(File(args.first).readAsStringSync());
    for (final m in d.issues) stderr.writeln(m);
    for (final name in d.names) {
      final rows = d.rows.where((r) => r.name == name);
      final amount = d.sourceBalance(name);
      final expected = d.expected[name];
      stdout.writeln(
        '$name  ${rows.length} 笔  ¥${money(amount)}  ${expected == null
            ? '未标余额'
            : expected == amount
            ? '一致'
            : '原文 ¥${money(expected)}，请核对'}',
      );
      for (final r in rows.where((r) => r.check)) {
        stdout.writeln(
          '  第 ${r.line} 行  ${r.source} → ${types[r.type]}${r.repeated ? ' · 疑似重复' : ''}',
        );
      }
    }
    stdout.writeln(
      '${d.names.length} 人  ${d.rows.length} 笔  ¥${money(d.additional)}',
    );
    if (d.issues.isNotEmpty || d.names.any(d.mismatch) || d.rows.isEmpty) {
      exitCode = 1;
      return;
    }
    if (d.blocker != null) {
      stdout.writeln('请在应用内确认标记行。');
      return;
    }
    d.merge(Book());
  } catch (e) {
    stderr.writeln(e);
    exitCode = 1;
  }
}
