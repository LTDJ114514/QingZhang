import '../lib/book.dart';

void main() {
  int passes = 0;
  void expect(bool test) {
    if (!test) throw StateError('failure #$passes');
    passes++;
  }

  Book b = Book()
    ..people.addAll([
      for (final s in ['a', 'b']) {'name': s, 'id': s, 'tag': ''},
    ]);
  void add(int t, int n, {String p = 'a', String? target, String? due}) {
    b.entries.add({
      'id': b.entries.length.toString().padLeft(4, '0'),
      'date': '2024-01-01',
      'n': n,
      't': t,
      'target': target,
      'due': due,
      'files': [],
      'tag': '',
      'note': '',
      'history': [],
      'p': p,
    });
    b.validate();
  }

  add(0, 1000);
  add(0, 5000);
  add(1, 3000);
  expect(b.total() == 3000 && b.left['0000'] == 0 && b.left['0001'] == 3000);
  add(2, 900);
  add(1, 100, target: '0003');
  expect(b.left['0003'] == 800);
  add(4, 200);
  add(5, 500);
  expect(b.total() == 3100 && b.sum(1) == 3100);
  add(0, 2000, p: 'b', due: '2024-01-02');
  expect(b.alerts()['b'] == '2024-01-02');
  add(1, 3100);
  expect(b.total('a') == 0 && b.total() == 2000);
  final copy = b.copy();
  copy.entries.removeAt(3);
  bool blocked = false;
  try {
    copy.validate();
  } catch (_) {
    blocked = true;
  }
  expect(blocked);
  expect(cents('42.07') == 4207 && cents('2.5') == 250 && cents('0.001') == 0);
  expect(money(-1) == '-0.01');
  b = Book()..people.add({'name': 'a', 'id': 'a', 'tag': ''});
  // Generated test fixture, independent of any personal ledger.
  for (int i = 0; i < 60; i++) {
    add(0, 1255);
  }
  for (int i = 0; i < 10; i++) {
    add(1, 2700);
  }
  expect(b.entries.length == 70 && b.total() == 48300);
  expect(Book.read(b.encode()).total() == 48300);
  b.entries.first['n'] = 1455;
  b.validate();
  expect(b.total() == 48500);
  try {
    add(1, 48501);
    throw StateError('overpayment');
  } on String {
    passes++;
  }
  print('$passes checks passed');
}
