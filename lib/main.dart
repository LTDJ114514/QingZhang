import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'book.dart';
import 'legacy.dart';
part 'monet.dart';
part 'preferences.dart';
part 'migration.dart';
part 'entry.dart';
part 'screens.dart';
part 'palette.dart';

const channel = MethodChannel('qing/local');
Future<T?> native<T>(String op, [dynamic args]) =>
    channel.invokeMethod<T>(op, args);
const icons = [
  Icons.north_east_rounded,
  Icons.south_west_rounded,
  Icons.receipt_long_outlined,
  Icons.swap_horiz,
  Icons.remove_circle_outline,
  Icons.money_off,
];
const pad = EdgeInsets.all(16);
const gap = SizedBox(height: 12);
ThemeData theme(Brightness b, bool high, [List<int>? tones, int hue = 0]) {
  final c = resolvePalette(b, high, tones, hue);
  return ThemeData(
    colorScheme: c,
    useMaterial3: true,
    scaffoldBackgroundColor: c.surface,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      centerTitle: false,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: c.onSurface,
      ),
    ),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size.square(48))),
    ),
    splashFactory: InkRipple.splashFactory,
  );
}

void main() => runApp(const QingApp());
Widget action(String label, IconData icon, VoidCallback? tap) =>
    IconButton(tooltip: label, onPressed: tap, icon: Icon(icon));
Widget amount(int n, {double size = 18, Color? color, String prefix = '¥'}) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        '$prefix${money(n)}',
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
Future<bool> confirm(
  BuildContext ctx,
  String title,
  String detail, {
  String ok = '确认',
}) async =>
    await showDialog<bool>(
      context: ctx,
      builder: (x) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(x),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(x, true),
            child: Text(ok),
          ),
        ],
      ),
    ) ??
    false;
Future<String?> pickDay(
  BuildContext ctx,
  String? current, {
  bool future = false,
}) async {
  final date = await showDatePicker(
    context: ctx,
    initialDate: DateTime.parse(current ?? today),
    firstDate: DateTime(1900),
    lastDate: future ? DateTime(2200) : DateTime.now(),
  );
  return date == null ? null : day(date);
}

class Ledger extends StatefulWidget {
  const Ledger({super.key});
  @override
  State<Ledger> createState() => LedgerState();
}

class LedgerState extends State<Ledger> {
  Book b = Book();
  Book? previous;
  int tab = 0, filter = -1;
  bool loading = true,
      failed = false,
      busy = false,
      hidden = false,
      locked = false,
      notify = false,
      search = false;
  String? personId;
  String query = '';
  ColorScheme get c => Theme.of(context).colorScheme;
  @override
  void initState() {
    super.initState();
    load();
  }

  void msg(String text, {bool undo = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: undo
              ? SnackBarAction(label: '撤销', onPressed: rollback)
              : null,
        ),
      );
  }

  Future<void> load() async {
    try {
      final data = await native<Map>('load');
      locked = data!['lock'];
      notify = data['notify'];
      b = Book.read(data['book']);
      try {
        await native(
          'widgetCount',
          b.balance.values.where((v) => v > 0).length,
        );
      } on PlatformException {
        /* A disabled launcher must not block opening the ledger. */
      }
      if (mounted)
        setState(() {
          loading = false;
          failed = false;
        });
    } catch (_) {
      if (mounted)
        setState(() {
          loading = false;
          failed = true;
        });
    }
  }

  Future<bool> save(Book next, {bool undo = true}) async {
    if (busy) return false;
    setState(() => busy = true);
    try {
      next.validate();
      final encoded = next.encode();
      if (utf8.encode(encoded).length > 24000000) throw '账本已达 24 MB，请移除部分附件';
      final alerts = next.alerts().values.toList()..sort();
      await native('save', {
        'book': encoded,
        'total': money(next.total()),
        'count': next.balance.values.where((v) => v > 0).length,
        'next': alerts.firstOrNull ?? '',
      });
      if (!mounted) return false;
      setState(() {
        previous = undo ? b : null;
        b = next;
        if (!b.balance.containsKey(personId)) personId = null;
      });
      msg(undo ? '已保存' : '已撤销', undo: undo);
      return true;
    } catch (e) {
      msg(e is String ? e : '保存失败，原账目已保留');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void rollback() {
    if (previous != null) save(previous!, undo: false);
  }

  Future<void> person([RowData? p]) async {
    var name = p?['name'] as String? ?? '',
        tag = p?['tag'] as String? ?? '',
        note = p?['note'] as String? ?? '';
    String? error;
    final result = await showDialog<int>(
      context: context,
      builder: (x) => StatefulBuilder(
        builder: (x, update) => AlertDialog(
          title: Text(p == null ? '新增借款人' : '编辑借款人'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: name,
                autofocus: p == null,
                onChanged: (v) => name = v.trim(),
                decoration: InputDecoration(labelText: '姓名', errorText: error),
              ),
              gap,
              TextFormField(
                initialValue: tag,
                onChanged: (v) => tag = v.trim(),
                decoration: const InputDecoration(
                  labelText: '标签',
                  hintText: '空格分隔',
                ),
              ),
              gap,
              TextFormField(
                initialValue: note,
                onChanged: (v) => note = v.trim(),
                decoration: const InputDecoration(labelText: '备注'),
              ),
            ],
          ),
          actions: [
            if (p != null)
              action('删除借款人', Icons.delete_outline, () => Navigator.pop(x, 0)),
            TextButton(
              onPressed: () => Navigator.pop(x),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (name.isEmpty ||
                    b.people.any(
                      (r) => r['name'] == name && r['id'] != p?['id'],
                    )) {
                  update(() => error = '请填写不重复的姓名');
                  return;
                }
                Navigator.pop(x, 1);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    final next = b.copy();
    final String id = p?['id'] ?? uid();
    if (result == 0) {
      if (b.rows(id).isNotEmpty) {
        msg('还有关联流水，无法删除');
        return;
      }
      if (!await confirm(context, '删除借款人？', name)) return;
    }
    next.people.removeWhere((r) => r['id'] == id);
    if (result == 1)
      next.people.insert(0, {'name': name, 'id': id, 'tag': tag, 'note': note});
    if (await save(next) && p == null && mounted) {
      setState(() {
        reset();
        personId = id;
        tab = 0;
      });
    }
  }

  void redraw(VoidCallback fn) => setState(fn);
  void reset() {
    query = '';
    search = false;
    filter = -1;

    personId = null;
  }

  Future<void> edit(
    String id, {
    int t = 0,
    RowData? old,
    int? full,
    String? target,
  }) async {
    ScaffoldMessenger.of(context).clearSnackBars();
    final result = await Navigator.push<Book>(
      context,
      MaterialPageRoute(builder: (_) => Editor(b, id, t, old, full, target)),
    );
    if (result != null) await save(result);
  }

  Future<void> settle(String id, [String? target]) async {
    final n = target == null ? b.total(id) : b.left[target]!;
    if (n <= 0 ||
        !await confirm(
          context,
          '确认已收到 ¥${money(n)}？',
          '${b.person(id)['name']} · ${target == null ? '全部结清' : '结清本笔'}',
          ok: '结清',
        ))
      return;
    final next = b.copy();
    next.entries.add({
      'p': id,
      'id': uid(),
      'date': today,
      't': 1,
      'n': n,
      'target': target,
      'note': '结清',
      'tag': '',
      'files': [],
      'history': [],
    });
    await save(next);
  }

  Future<void> tools(String id) async {
    final p = b.person(id);
    final r = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (x) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, title, icon) in [
              (0, '编辑借款人', Icons.person_outline),
              (1, '分享对账单', Icons.ios_share),
              (2, '全部结清', Icons.done_all),
              (3, '欠款减免', Icons.remove_circle_outline),
              (4, '记为坏账', Icons.money_off),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(title),
                enabled: i < 2 || b.total(id) > 0,
                onTap: () => Navigator.pop(x, i),
              ),
          ],
        ),
      ),
    );
    if (!mounted || r == null) return;
    if (r == 0) person(p);
    if (r == 1)
      run('share', {
        'name': p['name'],
        'total': money(b.total(id)),
        'date': today,
        'lines': [
          for (final e in b.rows(id))
            [
              e['date'],
              types[e['t']],
              (positive(e['t']) ? '+' : '-') + money(e['n']),
              money(b.running[e['id']]!),
            ],
        ],
      });
    if (r == 2) settle(id);
    if (r > 2) edit(id, t: r + 1);
  }

  Future<void> run(String op, [dynamic args]) async {
    try {
      final value = await native(op, args);
      if (!mounted || value == null) return;
      if (op == 'restore') {
        final next = Book.read(value);
        if (await confirm(
          context,
          '恢复备份？',
          '${next.people.length} 人 · ${next.entries.length} 笔流水\n将替换当前账本。',
          ok: '恢复',
        ))
          await save(next);
      } else if (op == 'lock' || op == 'notify') {
        if (op == 'notify' && args == true && value == false) msg('未开启通知权限');
        setState(() {
          if (op == 'lock') {
            locked = value;
          } else {
            notify = value;
          }
        });
      } else if (op == 'backup' || op == 'excel')
        msg('导出完成');
    } catch (e) {
      msg(e is PlatformException ? e.message ?? '操作失败' : '文件无效或无法读取');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading || failed)
      return Scaffold(
        body: Center(
          child: loading
              ? const CircularProgressIndicator()
              : FilledButton(onPressed: load, child: const Text('重新读取账本')),
        ),
      );
    final id = personId;
    final wide =
        MediaQuery.sizeOf(context).width >= 760 &&
        MediaQuery.textScalerOf(context).scale(14) < 24;
    final names = ['账本', '流水', '统计', '设置'];
    final symbols = [
      Icons.people_alt_outlined,
      Icons.receipt_long_outlined,
      Icons.bar_chart_rounded,
      Icons.tune_rounded,
    ];
    void go(int i) => setState(() {
      reset();
      tab = i;
    });
    final body = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 710),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
          key: PageStorageKey('$tab/$id'),
          children: tab == 3
              ? settings()
              : tab == 2
              ? stats()
              : records(id),
        ),
      ),
    );
    return PopScope(
      canPop: id == null && tab == 0 && !search,
      onPopInvokedWithResult: (did, _) {
        if (!did) {
          if (search) {
            setState(() {
              query = '';
              search = false;
            });
          } else {
            go(0);
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: id == null
              ? null
              : action('返回', Icons.arrow_back, () => go(0)),
          title: Text(
            id == null ? (tab == 0 ? '轻账' : names[tab]) : b.person(id)['name'],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (!busy && tab == 0 && id == null && b.people.isNotEmpty)
              action('新增借款人', Icons.person_add_alt_1_outlined, () => person()),
            if (!busy && previous != null)
              action('撤销', Icons.undo_rounded, rollback),
            if (tab < 2)
              action(
                '搜索',
                search ? Icons.close : Icons.search,
                () => setState(() {
                  search = !search;
                  query = '';
                }),
              ),
            if (!busy && id != null)
              action('更多', Icons.more_vert, () => tools(id)),
          ],
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: busy,
            child: wide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: tab,
                        onDestinationSelected: go,
                        labelType: NavigationRailLabelType.all,
                        destinations: [
                          for (int i = 0; i < 4; i++)
                            NavigationRailDestination(
                              icon: Icon(symbols[i]),
                              label: Text(names[i]),
                            ),
                        ],
                      ),
                      Expanded(child: body),
                    ],
                  )
                : body,
          ),
        ),
        bottomNavigationBar: wide || id != null
            ? null
            : NavigationBar(
                height: 72,
                selectedIndex: tab,
                onDestinationSelected: go,
                destinations: [
                  for (int i = 0; i < 4; i++)
                    NavigationDestination(
                      icon: Icon(symbols[i]),
                      label: names[i],
                    ),
                ],
              ),
        floatingActionButton: tab != 0 || id != null || b.people.isNotEmpty
            ? null
            : FloatingActionButton.extended(
                onPressed: () => person(),
                icon: const Icon(Icons.add),
                label: const Text('借款人'),
              ),
      ),
    );
  }
}
