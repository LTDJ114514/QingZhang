import 'dart:convert';
import 'book.dart';

class LegacyLine {
  LegacyLine(
    this.line,
    this.name,
    this.date,
    this.type,
    this.n,
    this.memo,
    this.source, {
    this.check = false,
  });
  final int line, n;
  final String name, date, memo, source;
  int type;
  bool check, existing = false, repeated = false, include = true;
  int get signed => positive(type) ? n : -n;
  String get fingerprint => jsonEncode([name, date, n, positive(type)]);
}

class NoteDraft {
  final rows = <LegacyLine>[];
  final issues = <String>[];
  final expected = <String, int>{};
  final existingNames = <String, String>{};
  final originalBalances = <String, int>{};
  final confirmedNames = <String>{};
  List<String> get names => rows.map((r) => r.name).toSet().toList();
  Iterable<LegacyLine> get selected => rows.where((r) => r.include);
  int sourceBalance(String name) =>
      rows.where((r) => r.name == name).fold(0, (a, r) => a + r.signed);
  int delta(String name) =>
      selected.where((r) => r.name == name).fold(0, (a, r) => a + r.signed);
  int get additional => selected.fold(0, (a, r) => a + r.signed);
  bool mismatch(String name) =>
      expected.containsKey(name) && sourceBalance(name) != expected[name];
  String? get blocker {
    if (issues.isNotEmpty) return '有 ${issues.length} 行需要修正';
    if (rows.isEmpty) return '没有识别到流水';
    if (selected.isEmpty) return '没有选择新流水';
    for (final name in names) {
      if (mismatch(name)) return '$name 的原文余额不符';
      if (existingNames.containsKey(name) &&
          !confirmedNames.contains(name) &&
          selected.any((r) => r.name == name))
        return '请确认同名借款人';
    }
    if (selected.any((r) => r.check)) return '请核对标记的流水';
    return null;
  }

  void compare(Book b) {
    final seen = <String>{}, local = <String>{};
    for (final p in b.people) {
      existingNames[p['name']] = p['id'];
      originalBalances[p['name']] = b.total(p['id']);
    }
    for (final e in b.entries) {
      local.add(
        jsonEncode([
          b.person(e['p'])['name'],
          e['date'],
          e['n'],
          positive(e['t']),
        ]),
      );
    }
    for (final r in rows) {
      r.existing = local.contains(r.fingerprint);
      r.repeated = !seen.add(r.fingerprint);
      r.include = !r.existing;
      if (r.repeated || r.existing) r.check = true;
    }
  }

  Book merge(Book b) {
    final reason = blocker;
    if (reason != null) throw reason;
    final result = b.copy();
    final ids = Map.of(existingNames);
    final stamp = uid();
    for (final row in selected) {
      final key = ids.putIfAbsent(row.name, () {
        final id = 'legacy-$stamp-${row.line}';
        result.people.add({'id': id, 'name': row.name, 'tag': '', 'note': ''});
        return id;
      });
      result.entries.add({
        'id': '$stamp-${row.line.toString().padLeft(6, '0')}',
        'p': key,
        'date': row.date,
        'n': row.n,
        't': row.type,
        'tag': '旧账',
        'note': row.memo,
        'history': [],
        'files': [],
      });
    }
    result.validate();
    if (result.total() != b.total() + additional) throw '导入前后金额不符';
    return result;
  }
}

final _date = RegExp(r'^(\d{4})[年./-](\d{1,2})[月./-](\d{1,2})日?');
final _entry = RegExp(r'^([^\d+\-=]*?)[:：]?[¥￥]?(\d{1,10}(?:\.\d{1,2})?)元?$');
// The OCR stage only cleans visible punctuation and headings. It deliberately
// leaves ambiguous amounts, dates and names to the review screen.
String cleanNoteText(String text) {
  final lines = const LineSplitter()
      .convert(text.replaceFirst('\ufeff', ''))
      .map(_tidy)
      .toList();
  final start = lines.indexWhere(
    (s) => RegExp(r'^(?:一[、.,])?[\.、,]?(?:他人欠我|别人欠我)$').hasMatch(s),
  );
  if (start > 0 &&
      !lines
          .take(start)
          .any(
            (s) => RegExp(
              r'\d+(?:元|块)|借款\d|还款\d|20\d\d[./年-]\d{1,2}[./月-]\d{1,2}.+\d|我欠|借入',
            ).hasMatch(s),
          ))
    lines.fillRange(0, start, '');
  return lines
      .map((line) {
        var s = line.replaceFirst(
          RegExp(r'^[。.、,，→▴◆\*“”]+(?=[\d一借还金当他])'),
          '',
        );
        s = s.replaceFirst(RegExp(r'^[卜亻](?=20\d\d|金额:|借款日期|还款状态|当前欠)'), '');
        s = s.replaceFirstMapped(
          RegExp(r'^(20\d{2})[·,、](\d{1,2})[·,.、](\d{1,2})'),
          (m) => '${m[1]}.${m[2]}.${m[3]}',
        );
        s = s.replaceFirstMapped(
          RegExp(r'^(20\d{2})\.(\d{1,2})[·,、](\d{1,2})'),
          (m) => '${m[1]}.${m[2]}.${m[3]}',
        );
        s = s.replaceFirst(RegExp(r'^[身河憐](?=还款状态:|借款日期:)'), '');
        s = s.replaceFirst(RegExp(r'^[方](?=20\d{2}[.年])'), '');
        return s.replaceAll('車費', '车费').replaceAll('车費', '车费');
      })
      .join('\n');
}

final _heading = RegExp(r'^(?:[一二三四五六七八九十\d]+[、.])?(?:他人欠我|别人欠我|我借出的|借出记录)$');
final _opposite = RegExp(r'^(?:[一二三四五六七八九十\d]+[、.])?(?:我欠|本人欠|借入|欠他人)');
final _balance = RegExp(r'^(?:当前欠款|剩余欠款|当前余额|合计欠款|尚欠|还欠|余额)[:：]?');
final _number = RegExp(r'^\d{1,10}(?:\.\d{1,2})?$');
int? statedBalance(String input) {
  final formula = input
      .replaceFirst(RegExp(r'[(（]截至[^)）]*[)）]$'), '')
      .replaceAll(RegExp(r'[元¥￥]'), '')
      .replaceFirst(RegExp(r'^[:·]+'), '');
  final result = formula.split('=').last;
  if (_number.hasMatch(result)) return cents(result);
  // An unlabelled expression is summed, never passed to an evaluator.
  if (!formula.contains('=') &&
      RegExp(
        r'^\d{1,10}(?:\.\d{1,2})?(?:[+-]\d{1,10}(?:\.\d{1,2})?)+$',
      ).hasMatch(formula)) {
    int sum = 0;
    for (final m in RegExp(r'([+-]?)(\d+(?:\.\d+)?)').allMatches(formula)) {
      sum += (m[1] == '-' ? -1 : 1) * cents(m[2]!);
    }
    return sum;
  }
  return null;
}

String _tidy(String raw) {
  final buf = StringBuffer();
  for (final ch in raw.runes) {
    if (ch >= 0xff01 && ch <= 0xff5e) {
      buf.writeCharCode(ch - 0xfee0);
    } else {
      buf.writeCharCode(ch);
    }
  }
  return buf
      .toString()
      .trim()
      .replaceFirst(RegExp(r'^[\s▶▸►▷▹▻>•·➤‣›»●▏▪]+'), '')
      .trim();
}

NoteDraft parseNote(String text, {Book? current}) {
  final draft = NoteDraft();
  if (utf8.encode(text).length > 1048576) throw '文件限 1 MB';
  final lines = const LineSplitter()
      .convert(cleanNoteText(text))
      .map(_tidy)
      .toList();
  final years = lines
      .map((s) => RegExp(r'^(20\d{2})[年./-]').firstMatch(s)?[1])
      .whereType<String>()
      .toSet();
  String? person, pending;
  var pendingAt = 0;
  bool pendingCheck = false;
  bool repay = false;
  final names = <String>{};
  void report(int i, String why) =>
      draft.issues.add('第 ${i + 1} 行 · $why  ${lines[i]}');
  void flush() {
    if (pending != null) report(pendingAt, '缺少金额');
    pending = null;
  }

  if (lines.length > 12000) throw '请按人分批导入';
  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    if (raw.isEmpty) continue;
    if (raw.length > 4096) {
      report(i, '单行过长');
      continue;
    }
    var s = raw.replaceAll(RegExp(r'\s+'), '');
    if (_opposite.hasMatch(s)) {
      report(i, '仅支持他人欠我，请移除本段');
      break;
    }
    if (s == '▶' || s == '»' || s == '•') continue;
    if (_heading.hasMatch(s) ||
        s == '债' ||
        s == '姓名' ||
        s == '姓名:' ||
        s == '借款日期:年月日' ||
        s == '金额:元' ||
        s == '债务')
      continue;
    if (s == '借款日期:' || s == '借款记录:' || s == '借款日期') {
      repay = false;
      continue;
    }
    if (RegExp('^还款(状态|记录):?(未还|部分归还|未还款|部分还款)?\$').hasMatch(s)) {
      repay = true;
      continue;
    }
    if (s == '还款状态:未还清') {
      repay = true;
      continue;
    }
    if (person != null && RegExp(r'^还款状态:(已结清|已还清|结清)$').hasMatch(s)) {
      draft.expected[person] = 0;
      repay = true;
      continue;
    }
    if (s == '当前欠' && i + 1 < lines.length && lines[i + 1].startsWith('款'))
      s += lines[++i];
    if (_balance.hasMatch(s)) {
      flush();
      final at = i;
      var formula = s.replaceFirst(_balance, '');
      while (i + 1 < lines.length &&
          !formula.contains('元') &&
          !formula.contains('截至')) {
        final more = lines[i + 1].replaceAll(RegExp(r'\s+'), '');
        if (more.isEmpty ||
            !RegExp(r'^[\d+.\-=]').hasMatch(more) ||
            _date.hasMatch(more) &&
                more.contains(RegExp('[一-龥]')) &&
                !more.contains('截至'))
          break;
        formula += more;
        i++;
      }
      final value = statedBalance(formula);
      if (person == null ||
          value == null ||
          draft.expected.containsKey(person) &&
              draft.expected[person] != value) {
        report(at, '请检查余额');
        continue;
      }
      draft.expected[person] = value;
      continue;
    }
    final explicit = RegExp(r'^(?:借款人|姓名|名字)\s*:\s*(.+)$').firstMatch(raw);
    if (explicit != null ||
        RegExp(r'^[\u3400-\u9fffA-Za-z·]{2,16}$').hasMatch(s) &&
            !s.contains(RegExp('借款|还款|金额|日期|备注|欠款|垫付|到期|收款|合计|结清|抵扣'))) {
      flush();
      person = (explicit?.group(1) ?? raw).trim();
      if (!names.add(person)) report(i, '姓名重复，合并前请保留一个姓名标题或改名');
      repay = false;
      continue;
    }
    if (person == null) {
      report(i, '缺少借款人');
      continue;
    }
    if (s.startsWith('还款日期:')) {
      repay = true;
      s = s.substring(5);
    }
    if (s.startsWith('借出日期:')) s = '借款日期:' + s.substring(5);
    final loanLabel = s.startsWith('借款日期:');
    if (loanLabel) {
      repay = false;
      s = s.substring(5);
    }
    var repair = false;
    // A clipped year is only proposed if a full year elsewhere corroborates it.
    final short = RegExp(r'^(?:境|0)?(0\d\d)(?=[年.·/、,-])').firstMatch(s);
    if (short != null && years.contains('2${short[1]}')) {
      s = '2${short[1]}' + s.substring(short.end);
      s = s.replaceFirstMapped(
        RegExp(r'^(20\d{2})[·,.、](\d{1,2})[·,.、](\d{1,2})'),
        (m) => '${m[1]}.${m[2]}.${m[3]}',
      );
      repair = true;
    }
    var date = '';
    final match = _date.firstMatch(s);
    if (match != null) {
      flush();
      date =
          '${match[1]}-${match[2]!.padLeft(2, '0')}-${match[3]!.padLeft(2, '0')}';
      if (!dateOk(date) ||
          date.compareTo(today) > 0 ||
          date.compareTo('1900-01-01') < 0) {
        report(i, '日期无效或尚未发生');
        continue;
      }
      s = s.substring(match.end).replaceFirst(RegExp('^[:，,]'), '');
      if (s.startsWith('还款状态:')) {
        report(i, '日期后缺少金额');
        continue;
      }
      if (s.startsWith('金额:')) s = s.replaceFirst('金额:', '金额');
      if (s.isEmpty) {
        pending = date;
        pendingAt = i;
        pendingCheck = repair;
        continue;
      }
    } else if (pending != null &&
        RegExp('^(金额|借款金额|还款金额|归还|借出|还款|借款|抵扣|垫付)').hasMatch(s)) {
      date = pending!;
      repair = pendingCheck;
      pending = null;
    } else {
      report(i, '未识别日期或内容');
      continue;
    }
    if (s.startsWith('金额') && repay) s = '还款' + s.substring(2);
    // Keep trailing notes, but never silently accept a second transaction.
    String trailing = '';
    final suffix = RegExp(r'(?<=元)(?:\(([^()]+)\)|备注[:：](.+))$').firstMatch(s);
    if (suffix != null && !suffix[0]!.contains(RegExp(r'\d+元|借款|还款'))) {
      trailing = suffix[1] ?? suffix[2] ?? '';
      s = s.substring(0, suffix.start);
    }
    s = s.replaceFirstMapped(
      RegExp(r'(?<!\d)(\d{1,3}(?:,\d{3})+)(?=(?:\.\d{1,2})?元?$)'),
      (m) => m[1]!.replaceAll(',', ''),
    );
    if (s.startsWith('+')) s = '借出' + s.substring(1);
    if (s.startsWith('-')) s = '还款' + s.substring(1);
    final entry = _entry.firstMatch(s);
    if (entry == null || cents(entry[2]!) <= 0) {
      report(i, '金额或格式有误');
      continue;
    }
    final desc = entry[1]!.replaceAll(':', '');
    bool check = repair;
    int t;
    if (RegExp(r'^(借款金额|借出金额|借出|借款|借给|金额|借|转出|借走|借了)$').hasMatch(desc)) {
      t = 0;
    } else if (RegExp(
      r'^(还款金额|还款|收回|归还|已还|还|收款|还了|收到还款|收回借款|转回)$',
    ).hasMatch(desc)) {
      t = 1;
    } else if (desc.startsWith('垫付')) {
      t = 2;
    } else if (desc.startsWith('抵扣')) {
      t = 3;
    } else if (desc == '减免') {
      t = 4;
    } else if (desc == '坏账') {
      t = 5;
    } else if (desc == '酬劳' || desc == '车费支付') {
      t = 3;
      check = true;
    } else if (RegExp(r'^(货拉拉车费补?|高速费|共享单车|车费|饭费|代付)$').hasMatch(desc)) {
      t = 2;
      check = true;
    } else if (desc.contains(RegExp('借入|欠他|我欠|还给|借进'))) {
      report(i, '方向不明确');
      continue;
    } else {
      t = repay ? 1 : 0;
      check = true;
    }
    final memo =
        RegExp(r'^(借款金额|借出金额|借出|借款|金额|还款|已还|还款金额|归还|抵扣|减免|坏账)$').hasMatch(desc)
        ? ''
        : desc;
    draft.rows.add(
      LegacyLine(
        i + 1,
        person,
        date,
        t,
        cents(entry[2]!),
        [memo, trailing].where((s) => s.isNotEmpty).join(' · '),
        repair ? '日期建议 $date · $raw' : raw,
        check: check,
      ),
    );
    if (draft.rows.length > 3000) throw '单次最多 3000 笔，请按人分批导入';
  }
  flush();
  for (final name in names) {
    if (!draft.rows.any((r) => r.name == name))
      draft.issues.add('$name · 未识别到流水');
  }
  draft.compare(current ?? Book());
  return draft;
}
