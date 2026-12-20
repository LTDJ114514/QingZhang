part of 'main.dart';

extension Screens on LedgerState {
  Widget pane(List<Widget> children) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: c.primary,
      borderRadius: BorderRadius.circular(28),
    ),
    child: DefaultTextStyle(
      style: TextStyle(color: c.onPrimary, fontSize: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
  Widget pair(String title, int n) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title),
        const SizedBox(height: 4),
        hidden ? const Text('••••') : amount(n, size: 17),
      ],
    ),
  );
  Widget summary(String? id) => pane([
    Row(
      children: [
        Expanded(
          child: Text(
            id == null
                ? '待收回 · ${b.balance.values.where((n) => n > 0).length} 人'
                : '剩余欠款',
          ),
        ),
        IconButton(
          tooltip: hidden ? '显示金额' : '隐藏金额',
          color: c.onPrimary,
          onPressed: () => redraw(() => hidden = !hidden),
          icon: Icon(
            hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
        ),
      ],
    ),
    hidden
        ? const Text('••••', style: TextStyle(fontSize: 40))
        : amount(b.total(id), size: 42),
    if (options(context).breakdown) ...[
      gap,
      Row(
        children: [
          pair('借出及垫付', b.sum(0, id) + b.sum(2, id)),
          pair('实际收回', b.sum(1, id)),
        ],
      ),
    ],
    if (id != null) ...[
      gap,
      Wrap(
        spacing: 8,
        children: [
          FilledButton.tonalIcon(
            onPressed: () => edit(id),
            icon: Icon(icons[0]),
            label: const Text('借出'),
          ),
          FilledButton.tonalIcon(
            onPressed: b.total(id) == 0 ? null : () => edit(id, t: 1),
            icon: Icon(icons[1]),
            label: const Text('还款'),
          ),
          IconButton.filledTonal(
            tooltip: '全部结清',
            onPressed: b.total(id) > 0 ? () => settle(id) : null,
            icon: const Icon(Icons.done_all),
          ),
        ],
      ),
    ],
  ]);
  Widget tile(RowData p) {
    final String id = p['id'], name = p['name'];
    final open = b.open(id),
        due = open.where((r) => r['due'] != null).toList()
          ..sort((a, z) => a['due'].compareTo(z['due']));
    final alert = b.alerts()[id];
    final urgent = alert != null && alert.compareTo(today) <= 0;
    final status = open.isEmpty
        ? (b.rows(id).isEmpty ? '暂无流水' : '已结清')
        : urgent
        ? (due.isNotEmpty && due.first['due'].compareTo(today) <= 0
              ? b.status(due.first)
              : '长期未还')
        : due.isNotEmpty
        ? "${due.first['due']} 到期"
        : '${open.length} 笔待收';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => redraw(() {
            reset();
            personId = id;
          }),
          child: Padding(
            padding: options(context).compact
                ? const EdgeInsets.fromLTRB(12, 5, 6, 5)
                : const EdgeInsets.fromLTRB(12, 14, 6, 14),
            child: Row(
              children: [
                if (options(context).avatars &&
                    MediaQuery.sizeOf(context).width >= 360) ...[
                  CircleAvatar(
                    backgroundColor: c.secondaryContainer,
                    foregroundColor: c.onSecondaryContainer,
                    child: Text(name.characters.first),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        [status, p['tag']].where((s) => s != '').join(' · '),
                        style: TextStyle(
                          fontSize: 13,
                          color: urgent ? c.error : c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: hidden ? const Text('••••') : amount(b.total(id)),
                  ),
                ),
                action(
                  '快速记账 · $name',
                  Icons.add_circle_outline_rounded,
                  () => edit(id, t: options(context).quickType),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget line(RowData e) {
    final String id = e['id'], p = e['p'];
    final int t = e['t'];
    final info = [
      e['date'],
      if (positive(t)) b.status(e),
      if (e['target'] != null) '指定',
      if (e['due'] != null) '到期 ${e['due']}',
      if ((e['history'] as List).isNotEmpty) '改期 ${e['history'].length} 次',
      e['note'],
      e['tag'],
      if (e['files'].isNotEmpty) '附件 ${e['files'].length}',
    ].where((s) => s != '').join(' · ');
    return InkWell(
      onTap: () => edit(p, old: e),
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: options(context).compact ? 7 : 14,
        ),
        child: Row(
          children: [
            Icon(icons[t], color: c.primary),
            const SizedBox(width: 12),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      if (personId == null) b.person(p)['name'],
                      types[t],
                    ].join(' · '),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    info,
                    style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (hidden)
                    const Text('••••')
                  else ...[
                    amount(e['n'], prefix: positive(t) ? '+' : '−'),
                    amount(
                      b.running[id]!,
                      prefix: '余 ',
                      size: 13,
                      color: c.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
            if ((b.left[id] ?? 0) > 0)
              PopupMenuButton<int>(
                tooltip: '借款操作',
                onSelected: (v) {
                  if (v == 0) {
                    settle(p, id);
                  } else {
                    edit(p, t: v, target: id);
                  }
                },
                itemBuilder: (_) => [
                  for (final i in [1, 0, 4, 5])
                    PopupMenuItem(
                      value: i,
                      child: Text(
                        i == 0
                            ? '结清本笔'
                            : i == 1
                            ? '指定还款'
                            : types[i],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> records(String? id) {
    final home = id == null && tab == 0;
    final alerts = b.alerts();
    final sort = options(context).sort;
    final recent = {for (final e in b.entries) e['p']: e['date'] as String};
    final people =
        b.people.where((p) {
          final k = p['id'], n = b.total(k);
          return [p['name'], p['tag'], p['note']].join(' ').contains(query) &&
              (filter == -1 ||
                  filter == 0 && n > 0 ||
                  filter == 1 && (alerts[k] ?? '9999').compareTo(today) <= 0 ||
                  filter == 2 && n == 0);
        }).toList()..sort((a, z) {
          final String x = a['id'], y = z['id'];
          final diff = switch (sort) {
            1 => (recent[y] ?? '').compareTo(recent[x] ?? ''),
            2 => (alerts[x] ?? '9999').compareTo(alerts[y] ?? '9999'),
            3 => (a['name'] as String).compareTo(z['name']),
            _ => b.total(y).compareTo(b.total(x)),
          };
          return diff == 0 ? x.compareTo(y) : diff;
        });
    final rows = b
        .rows(id)
        .reversed
        .where(
          (e) =>
              [
                b.person(e['p'])['name'],
                e['tag'],
                e['note'],
                e['date'],
                money(e['n']),
              ].join(' ').contains(query) &&
              (filter == -1 ||
                  filter == e['t'] ||
                  filter == 6 && (b.left[e['id']] ?? 0) > 0),
        )
        .toList();
    final labels = home ? ['待收', '需提醒', '已清'] : [...types, '未结清'];
    return [
      if (tab == 0 && !search) ...[summary(id), gap],
      if (id != null && b.person(id)['note'] != '') Text(b.person(id)['note']),
      if (search)
        TextField(
          autofocus: true,
          onChanged: (v) => redraw(() => query = v.trim()),
          decoration: InputDecoration(
            hintText: home ? '姓名、标签、备注' : '姓名、日期、金额、标签',
            prefixIcon: const Icon(Icons.search),
          ),
        ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (int i = -1; i < labels.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  label: Text(i < 0 ? '全部' : labels[i]),
                  selected: filter == i,
                  onSelected: (_) => redraw(() => filter = i),
                ),
              ),
          ],
        ),
      ),
      gap,
      if (home) ...[
        for (final p in people) tile(p),
      ] else ...[
        for (int i = 0; i < rows.length; i++) ...[
          if (i == 0 ||
              rows[i]['date'].substring(0, 7) !=
                  rows[i - 1]['date'].substring(0, 7))
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                rows[i]['date'].substring(0, 7),
                style: TextStyle(color: c.primary, fontWeight: FontWeight.bold),
              ),
            ),
          line(rows[i]),
          const Divider(height: 1),
        ],
      ],
      if (home ? people.isEmpty : rows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Column(
            children: [
              Icon(
                home ? Icons.person_outline : Icons.receipt_long_outlined,
                size: 44,
                color: c.outline,
              ),
              gap,
              Text(
                home && b.people.isEmpty
                    ? '暂无借款人'
                    : !home && b.rows(id).isEmpty
                    ? '暂无流水'
                    : '无匹配记录',
              ),
              if (home && b.people.isEmpty)
                TextButton.icon(
                  onPressed: importLegacy,
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('导入旧账本'),
                ),
            ],
          ),
        ),
    ];
  }

  List<Widget> stats() {
    final now = DateTime.now();
    final months = [
      for (int i = 5; i >= 0; i--)
        day(DateTime(now.year, now.month - i)).substring(0, 7),
    ];
    int count(String m, int t) => b.entries
        .where((e) => e['date'].startsWith(m) && e['t'] == t)
        .fold<int>(0, (v, e) => v + (e['n'] as int));
    final data = [
      for (final m in months) (m, count(m, 0) + count(m, 2), count(m, 1)),
    ];
    final max = data.fold<int>(1, (v, e) => math.max(v, math.max(e.$2, e.$3)));
    return [
      pane([
        const Text('待收回'),
        gap,
        amount(b.total(), size: 38),
        gap,
        Row(
          children: [
            pair('减免', b.sum(4)),
            pair('坏账', b.sum(5)),
            pair('抵扣', b.sum(3)),
          ],
        ),
      ]),
      gap,
      Text('近六个月', style: Theme.of(context).textTheme.titleLarge),
      gap,
      for (final m in data) ...[
        Text(m.$1),
        for (final i in [0, 1])
          Row(
            children: [
              Icon(
                icons[i],
                size: 18,
                semanticLabel: i == 0 ? '借出及垫付' : '实际还款',
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LinearProgressIndicator(
                  value: (i == 0 ? m.$2 : m.$3) / max,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(8),
                  color: i == 0 ? c.primary : c.tertiary,
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 104,
                child: amount(i == 0 ? m.$2 : m.$3, size: 14),
              ),
            ],
          ),
        gap,
      ],
      for (int i = 0; i < types.length; i++)
        ListTile(
          leading: Icon(icons[i]),
          title: Text(types[i]),
          trailing: SizedBox(width: 106, child: amount(b.sum(i))),
          onTap: () => redraw(() {
            reset();
            tab = 1;
            filter = i;
          }),
        ),
    ];
  }

  Future<void> password(String op) async {
    String pw = '', again = '';
    bool mask = true;
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => StatefulBuilder(
        builder: (x, u) => AlertDialog(
          scrollable: true,
          title: Text(op == 'backup' ? '加密备份' : '恢复备份'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                obscureText: mask,
                onChanged: (v) => pw = v,
                decoration: InputDecoration(
                  labelText: '备份密码',
                  errorText: err,
                  suffixIcon: action(
                    '显示或隐藏密码',
                    mask ? Icons.visibility : Icons.visibility_off,
                    () => u(() => mask = !mask),
                  ),
                ),
              ),
              if (op == 'backup') ...[
                gap,
                TextField(
                  obscureText: mask,
                  onChanged: (v) => again = v,
                  decoration: const InputDecoration(labelText: '再次输入'),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(x),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (pw.length < 8 || op == 'backup' && pw != again) {
                  u(() => err = '至少 8 位，且两次输入一致');
                  return;
                }
                Navigator.pop(x, true);
              },
              child: const Text('选择文件'),
            ),
          ],
        ),
      ),
    );
    if (ok == true)
      await run(op, {'password': pw, 'book': op == 'backup' ? b.encode() : ''});
  }

  List<Widget> settings() => [
    ...appearance(),
    section('账本数据'),
    group([
      ListTile(
        leading: const Icon(Icons.note_add_outlined),
        title: const Text('导入旧账本'),
        trailing: const Icon(Icons.chevron_right),
        onTap: importLegacy,
      ),
      ...exports(),
    ]),
    section('安全与提醒'),
    group([
      SwitchListTile(
        secondary: const Icon(Icons.fingerprint),
        title: const Text('应用锁'),
        subtitle: const Text('指纹或系统锁屏密码'),
        value: locked,
        onChanged: (v) => run('lock', v),
      ),
      SwitchListTile(
        secondary: const Icon(Icons.notifications_outlined),
        title: const Text('到期及长期未还提醒'),
        subtitle: Text(
          '每天 ${options(context).hour.toString().padLeft(2, '0')}:00 检查',
        ),
        value: notify,
        onChanged: (v) => run('notify', v),
      ),
      if (notify)
        ListTile(
          leading: const Icon(Icons.schedule),
          title: const Text('提醒时间'),
          trailing: Text('${options(context).hour}:00'),
          onTap: () => selectHour(),
        ),
      ListTile(
        leading: const Icon(Icons.event_repeat),
        title: const Text('长期未还'),
        trailing: DropdownButton<int>(
          value: b.days,
          items: [
            for (final i in {7, 14, 30, 60, 90, b.days})
              DropdownMenuItem(value: i, child: Text('$i 天')),
          ],
          onChanged: (v) {
            if (v != null) save(b.copy()..days = v);
          },
        ),
      ),
    ]),
  ];
  List<Widget> exports() => [
    for (final item in [
      ('backup', '备份账本', Icons.backup_outlined),
      ('restore', '恢复备份', Icons.restore),
      ('excel', '导出 Excel', Icons.table_view_outlined),
    ])
      ListTile(
        leading: Icon(item.$3),
        title: Text(item.$2),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          if (item.$1 == 'excel') {
            if (await confirm(
              context,
              '导出明细？',
              'Excel 文件含姓名、金额与备注，未加密。',
              ok: '导出',
            ))
              await run('excel', [
                ['日期', '借款人', '类型', '变动金额', '当时余额', '到期日', '标签', '备注', '延期记录'],
                for (final e in b.entries)
                  [
                    e['date'],
                    b.person(e['p'])['name'],
                    types[e['t']],
                    money((positive(e['t']) ? 1 : -1) * e['n'] as int),
                    money(b.running[e['id']]!),
                    e['due'] ?? '',
                    e['tag'],
                    e['note'],
                    e['history'].join(' / '),
                  ],
              ]);
          } else {
            password(item.$1);
          }
        },
      ),
  ];
}
