part of 'main.dart';

class Editor extends StatefulWidget {
  final Book b;
  final String id;
  final int type;
  final RowData? old;
  final int? full;
  final String? target;
  const Editor(
    this.b,
    this.id,
    this.type,
    this.old,
    this.full,
    this.target, {
    super.key,
  });
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  late final Book b = widget.b;
  late final RowData? old = widget.old;
  late final String id = widget.id, keyId = old?['id'] ?? uid();
  late int t = old?['t'] ?? widget.type;
  late String value = old != null
      ? money(old!['n'])
      : widget.full == null
      ? ''
      : money(widget.full!);
  late String date = old?['date'] ?? today,
      tag = old?['tag'] ?? '',
      note = old?['note'] ?? '';
  late String? due = old?['due'], target = old?['target'] ?? widget.target;
  late List files = List.of(old?['files'] ?? []);
  String? error;
  bool fresh = true;
  int get delta => positive(t) ? cents(value) : -cents(value);
  int get base =>
      b.total(id) -
      (old == null ? 0 : (positive(old!['t']) ? 1 : -1) * (old!['n'] as int));
  void key(String k) {
    setState(() {
      error = null;
      if (k == '⌫') {
        if (value.isNotEmpty) value = value.substring(0, value.length - 1);
        fresh = false;
        return;
      }
      if (fresh) value = '';
      fresh = false;
      if (value.isEmpty && k == '.') value = '0';
      final v = value == '0' && k != '.' ? k : value + k;
      if (RegExp(r'^\d{1,10}(\.\d{0,2})?$').hasMatch(v)) value = v;
    });
  }

  Future<void> commit([bool remove = false]) async {
    final n = cents(value);
    if (!remove && n == 0) {
      setState(() => error = '请输入金额');
      return;
    }
    final next = b.copy();
    next.entries.removeWhere((e) => e['id'] == keyId);
    if (!remove) {
      final h = List.of(old?['history'] ?? []);
      if (old?['due'] != due && old != null)
        h.add('$today  ${old?['due'] ?? '无期限'} → ${due ?? '无期限'}');
      next.entries.add({
        'p': id,
        'id': keyId,
        't': t,
        'n': n,
        'date': date,
        'tag': tag,
        'note': note,
        'due': positive(t) ? due : null,
        'target': positive(t) ? null : target,
        'files': files,
        'history': h,
      });
    }
    try {
      next.validate();
      if (utf8.encode(next.encode()).length > 24000000)
        throw '账本已达 24 MB，请移除部分附件';
    } catch (e) {
      setState(() => error = e.toString());
      return;
    }
    if (remove || t >= 4) {
      if (!await confirm(
        context,
        remove ? '删除这条流水？' : '确认${types[t]}？',
        '${b.person(id)['name']} · ¥${money(remove ? old!['n'] : n)}',
        ok: remove ? '删除' : types[t],
      ))
        return;
    }
    if (mounted) Navigator.pop(context, next);
  }

  Future<void> attach() async {
    try {
      final f = await native<Map>('attach');
      if (f != null && mounted)
        setState(() => files.add(Map<String, dynamic>.from(f)));
    } catch (_) {
      if (mounted) setState(() => error = '附件读取失败，单个文件限 4 MB');
    }
  }

  Future<void> more() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (x) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.viewInsetsOf(x).bottom + 16,
          ),
          child: StatefulBuilder(
            builder: (x, refresh) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: note,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.notes),
                    labelText: '备注',
                  ),
                  onChanged: (s) => note = s,
                ),
                gap,
                TextFormField(
                  initialValue: tag,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.sell_outlined),
                    labelText: '标签 · 空格分隔',
                  ),
                  onChanged: (s) => tag = s,
                ),
                gap,
                for (final f in files)
                  ListTile(
                    leading: const Icon(Icons.attach_file),
                    title: Text(f['name']),
                    onTap: () async {
                      try {
                        await native('view', f);
                      } catch (_) {
                        if (mounted) setState(() => error = '无法打开附件');
                      }
                    },
                    trailing: action(
                      '移除',
                      Icons.close,
                      () => refresh(() => files.remove(f)),
                    ),
                  ),
                for (final h in old?['history'] ?? [])
                  ListTile(leading: const Icon(Icons.history), title: Text(h)),
                if (old != null && !positive(t))
                  for (final item in b.splits[keyId]!.entries)
                    Builder(
                      builder: (_) {
                        final loan = b.entries.firstWhere(
                          (l) => l['id'] == item.key,
                        );
                        return ListTile(
                          title: Text("${loan['date']} · ¥${money(loan['n'])}"),
                          subtitle: Text('已抵扣 ¥${money(item.value)}'),
                        );
                      },
                    ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        await attach();
                        if (x.mounted) refresh(() {});
                      },
                      icon: const Icon(Icons.attach_file),
                      label: const Text('添加附件'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(x),
                      child: const Text('完成'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final loans = b
        .rows(id)
        .where(
          (e) =>
              positive(e['t']) &&
              ((b.left[e['id']] ?? 0) > 0 ||
                  e['id'] == target ||
                  (b.splits[keyId] ?? {}).containsKey(e['id'])),
        )
        .toList();
    final compact =
        MediaQuery.sizeOf(context).width < 365 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    return Scaffold(
      appBar: AppBar(
        title: Text(b.person(id)['name'], overflow: TextOverflow.ellipsis),
        actions: [
          if (old != null)
            action('删除', Icons.delete_outline, () => commit(true)),
          action('备注、标签和附件', Icons.more_horiz, more),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: pad,
              children: [
                if (old == null && t < 4)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: [
                        for (int i = 0; i < 4; i++)
                          ButtonSegment(
                            value: i,
                            label: Text(types[i]),
                            icon: compact ? null : Icon(icons[i], size: 18),
                          ),
                      ],
                      selected: {t},
                      onSelectionChanged: (v) => setState(() {
                        t = v.first;
                        error = null;
                      }),
                    ),
                  )
                else
                  Text(types[t], style: Theme.of(context).textTheme.titleLarge),
                gap,
                Semantics(
                  liveRegion: true,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      child: Text(
                        '¥ ${value.isEmpty ? '0' : value}',
                        style: TextStyle(
                          fontSize: 50,
                          fontWeight: FontWeight.bold,
                          color: c.primary,
                        ),
                      ),
                    ),
                  ),
                ),
                Text('记后待收  ¥${money(base + delta)}', textAlign: TextAlign.end),
                gap,
                Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text(date),
                      onPressed: () async {
                        final d = await pickDay(context, date);
                        if (d != null && mounted) setState(() => date = d);
                      },
                    ),
                    if (positive(t))
                      TextButton.icon(
                        icon: const Icon(Icons.event_repeat, size: 18),
                        label: Text(due == null ? '到期日' : '至 $due'),
                        onPressed: () async {
                          final d = await pickDay(context, due, future: true);
                          if (d != null && mounted) setState(() => due = d);
                        },
                      ),
                    if (positive(t) && due != null)
                      action(
                        '清除到期日',
                        Icons.close,
                        () => setState(() => due = null),
                      ),
                    Badge(
                      isLabelVisible:
                          files.isNotEmpty || note.isNotEmpty || tag.isNotEmpty,
                      child: action('附件与备注', Icons.attach_file, more),
                    ),
                  ],
                ),
                if (!positive(t))
                  DropdownButton<String>(
                    isExpanded: true,
                    value: target ?? '',
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('自动抵扣 · 最早优先'),
                      ),
                      for (final (index, e) in loans.indexed)
                        DropdownMenuItem(
                          value: e['id'],
                          child: Text(
                            "#${index + 1}  ${e['date']}  ¥${money(e['n'])} · 余 ${money(b.left[e['id']]!)} ${e['note']}",
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (s) =>
                        setState(() => target = s == '' ? null : s),
                  ),

                gap,
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 4,
                  children: [
                    for (final n in options(context).amounts)
                      ActionChip(
                        label: Text('¥$n'),
                        onPressed: () => setState(() {
                          value = '$n';
                          fresh = true;
                          error = null;
                        }),
                      ),
                  ],
                ),
                gap,
                SizedBox(
                  height: (MediaQuery.sizeOf(context).height - 770).clamp(
                    0.0,
                    110.0,
                  ),
                ),
                for (int r = 0; r < 4; r++)
                  Row(
                    children: [
                      for (final k in [
                        '1',
                        '2',
                        '3',
                        '4',
                        '5',
                        '6',
                        '7',
                        '8',
                        '9',
                        '.',
                        '0',
                        '⌫',
                      ].skip(r * 3).take(3))
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                backgroundColor: c.surfaceContainerHigh,
                                foregroundColor: c.onSurface,
                                minimumSize: const Size(0, 56),
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onPressed: () => key(k),
                              onLongPress: k == '⌫'
                                  ? () => setState(() => value = '')
                                  : null,
                              child: k == '⌫'
                                  ? const Icon(
                                      Icons.backspace_outlined,
                                      semanticLabel: '退格',
                                    )
                                  : Text(
                                      k,
                                      style: const TextStyle(fontSize: 24),
                                    ),
                            ),
                          ),
                        ),
                    ],
                  ),
                gap,
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(error!, style: TextStyle(color: c.error)),
                  ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  onPressed: () => commit(),
                  icon: const Icon(Icons.check),
                  label: Text(old == null ? '确认${types[t]}' : '保存修改'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
