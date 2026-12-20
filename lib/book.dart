import 'dart:convert';

typedef RowData = Map<String, dynamic>;
const types = ['借出', '还款', '垫付', '抵扣', '减免', '坏账'];
bool positive(int t) => t == 0 || t == 2;
String day(DateTime t) => t.toIso8601String().substring(0, 10);
String get today => day(DateTime.now());
String money(int n) =>
    '${n < 0 ? '-' : ''}${n.abs() ~/ 100}.${(n.abs() % 100).toString().padLeft(2, '0')}';
int cents(String s) {
  if (!RegExp(r'^\d{1,10}(\.\d{0,2})?$').hasMatch(s)) return 0;
  final a = s.split('.');
  return int.parse(a.first) * 100 +
      (a.length == 1 ? 0 : int.parse(a.last.padRight(2, '0')));
}

String uid() => DateTime.now().microsecondsSinceEpoch.toString();
bool dateOk(String s) =>
    DateTime.tryParse(s) != null && day(DateTime.parse(s)) == s;
int span(String a, String b) => DateTime.parse(
  a + 'T00:00:00Z',
).difference(DateTime.parse(b + 'T00:00:00Z')).inDays;

class Book {
  final List<RowData> people = [], entries = [];
  int days = 30;
  Book();
  Book.read(String s) {
    final b = jsonDecode(s);
    if (b['version'] != 1) throw '不支持的备份版本';
    people.addAll((b['people'] as List).cast<RowData>());
    entries.addAll((b['entries'] as List).cast<RowData>());
    days = b['days'];
    validate();
  }
  String encode() => jsonEncode({
    'version': 1,
    'people': people,
    'entries': entries,
    'days': days,
  });
  Book copy() => Book.read(encode());
  RowData person(String id) => people.firstWhere((p) => p['id'] == id);
  List<RowData> rows([String? id]) =>
      entries.where((e) => id == null || e['p'] == id).toList();
  final left = <String, int>{},
      balance = <String, int>{},
      running = <String, int>{};
  final splits = <String, Map<String, int>>{};
  final lastPay = <String, String>{};
  int total([String? id]) =>
      id == null ? balance.values.fold(0, (a, b) => a + b) : balance[id] ?? 0;
  int sum(int t, [String? id]) => rows(
    id,
  ).where((e) => e['t'] == t).fold<int>(0, (s, e) => s + (e['n'] as int));
  List<RowData> open([String? id]) =>
      rows(id).where((e) => (left[e['id']] ?? 0) > 0).toList();
  String status(RowData e) {
    final n = left[e['id']];
    if (n == 0) return '已结清';
    if (n == null) return '';
    if (e['due'] != null) {
      final d = span(today, e['due']);
      if (d > 0) return '逾期 $d 天';
      if (d == 0) return '今天到期';
    }
    return n == e['n'] ? '未还' : '部分归还';
  }

  // Rebuild deterministic FIFO allocations after every historical edit.
  void validate() {
    left.clear();
    running.clear();
    balance.clear();
    splits.clear();
    lastPay.clear();
    final ids = <String>{};
    if (days < 1 || days > 3650) throw '提醒天数无效';
    for (final p in people) {
      if (!ids.add(p['id']) ||
          (p['name'] as String).trim().isEmpty ||
          p['tag'] is! String)
        throw '借款人信息无效';
      balance[p['id']] = 0;
    }
    entries.sort(
      (a, b) =>
          ('${a['date']}/${a['id']}').compareTo('${b['date']}/${b['id']}'),
    );
    final loans = <String, List<String>>{};
    final seen = <String>{};
    for (final e in entries) {
      final String id = e['id'], p = e['p'], date = e['date'];
      final int t = e['t'], n = e['n'];
      if (!seen.add(id) ||
          !ids.contains(p) ||
          t < 0 ||
          t >= types.length ||
          n <= 0 ||
          n > 999999999999 ||
          !dateOk(date) ||
          date.compareTo(today) > 0 ||
          e['note'] is! String ||
          e['tag'] is! String)
        throw '请检查日期、金额和借款人';
      if (e['due'] != null &&
          (!dateOk(e['due']) || date.compareTo(e['due']) > 0))
        throw '到期日不能早于借出日';
      for (final f in e['files'] as List) {
        if (f['name'] is! String || f['data'] is! String) throw '附件无效';
      }
      for (final h in e['history'] as List) {
        if (h is! String) throw '延期记录无效';
      }
      if (positive(t)) {
        (loans[p] ??= []).add(id);
        left[id] = n;
      } else {
        int remain = n;
        final String? target = e['target'];
        final parts = <String, int>{};
        for (final k in loans[p] ?? <String>[]) {
          if (target != null && target != k) continue;
          final available = left[k]!;
          if (available == 0) continue;
          final use = remain < available ? remain : available;
          parts[k] = use;
          left[k] = available - use;
          remain -= use;
          if (remain == 0) break;
        }
        if (remain > 0) throw '$date 的${types[t]}超出可抵扣余额，请检查日期或指定借款';
        splits[id] = parts;
        if (t == 1 || t == 3) lastPay[p] = date;
      }
      running[id] = balance[p] = balance[p]! + (positive(t) ? n : -n);
    }
  }

  Map<String, String> alerts() {
    final result = <String, String>{};
    for (final e in open()) {
      final String p = e['p'];
      final String last = lastPay[p] ?? e['date'];
      final start = last.compareTo(e['date']) > 0 ? last : e['date'] as String;
      var at = day(DateTime.parse(start).add(Duration(days: days)));
      if (e['due'] != null && at.compareTo(e['due']) > 0) at = e['due'];
      if (!result.containsKey(p) || at.compareTo(result[p]!) < 0)
        result[p] = at;
    }
    return result;
  }

  List<RowData> get pending => people
      .where((p) => (alerts()[p['id']] ?? '9999').compareTo(today) <= 0)
      .toList();
}
