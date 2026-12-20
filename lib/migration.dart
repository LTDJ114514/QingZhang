part of 'main.dart';

extension ImportLegacy on LedgerState {
  Future<void> importLegacy() async {
    if (busy) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    final result = await Navigator.push<Book>(
      context,
      MaterialPageRoute(builder: (_) => ImportNote(b)),
    );
    if (!mounted || result == null) return;
    if (await save(result) && mounted)
      redraw(() {
        reset();
        tab = 0;
      });
  }
}

class ImportNote extends StatefulWidget {
  const ImportNote(this.book, {super.key, this.initialText = ''});
  final Book book;
  final String initialText;
  @override
  State<ImportNote> createState() => _ImportState();
}

class _ImportState extends State<ImportNote> {
  late final source = TextEditingController(text: widget.initialText);
  NoteDraft? draft;
  String? error;
  bool flagged = false, reading = false, scanned = false;
  @override
  void dispose() {
    source.dispose();
    super.dispose();
  }

  Future<void> choose(bool paste, {bool scan = false}) async {
    if (reading) return;
    setState(() => reading = true);
    try {
      final text = paste
          ? (await Clipboard.getData(Clipboard.kTextPlain))?.text
          : await native<String>(scan ? 'scanNote' : 'noteText');
      if (text == null || !mounted) return;
      if (source.text.trim().isNotEmpty &&
          !await confirm(context, '替换输入内容？', '尚未导入的编辑会被替换。'))
        return;
      if (mounted)
        setState(() {
          source.text = cleanNoteText(text);
          scanned = scan;
          error = null;
        });
    } catch (_) {
      if (mounted)
        setState(
          () => error = scan ? '未能识别，请选择清晰的账本截图' : '请使用 UTF-8 的 TXT 文件，最大 1 MB',
        );
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  void preview() {
    FocusScope.of(context).unfocus();
    try {
      final d = parseNote(source.text, current: widget.book);
      setState(() {
        error = null;
        draft = d;
        flagged = d.selected.any((r) => r.check);
      });
    } catch (e) {
      setState(() => error = e is String ? e : '无法识别，请检查原文');
    }
  }

  Future<void> commit(NoteDraft d) async {
    try {
      final next = d.merge(widget.book);
      final size = utf8.encode(next.encode()).length;
      if (size > 24000000) throw '导入后超过 24 MB，请先清理附件';
      final skip = d.rows.length - d.selected.length;
      final after = next.total();
      if (!await confirm(
        context,
        '导入 ${d.selected.length} 笔？',
        '${skip > 0 ? '跳过 $skip 笔\n' : ''}待收回   ¥${money(widget.book.total())} → ¥${money(after)}\n\n保留原流水，按日期重新分配自动还款。',
        ok: '导入',
      ))
        return;
      if (mounted) Navigator.pop(context, next);
    } catch (e) {
      if (mounted) setState(() => error = e is String ? e : '请核对日期和还款顺序');
    }
  }

  Future<void> fix(int line) async {
    final lines = const LineSplitter().convert(source.text);
    if (line < 1 || line > lines.length) {
      back();
      return;
    }
    String value = lines[line - 1];
    final edit = await showDialog<String>(
      context: context,
      builder: (x) => AlertDialog(
        scrollable: true,
        title: Text('第 $line 行'),
        content: TextFormField(
          initialValue: value,
          autofocus: true,
          maxLines: 4,
          onChanged: (s) => value = s,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(x),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(x, value),
            child: const Text('重新识别'),
          ),
        ],
      ),
    );
    if (edit == null || !mounted) return;
    lines[line - 1] = edit;
    source.text = lines.join('\n');
    preview();
  }

  Future<void> inspect(LegacyLine r) async {
    final type = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (x) => SafeArea(
        child: SingleChildScrollView(
          padding: pad,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(r.name, style: Theme.of(x).textTheme.titleLarge),
              gap,
              TextButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: Text('第 ${r.line} 行 · ${r.source}'),
                onPressed: () => Navigator.pop(x, -2),
              ),
              if (r.existing || r.repeated)
                Text(
                  r.existing ? '已有同日同方向同金额流水' : '原文中另有同日同方向同金额流水',
                  style: TextStyle(color: Theme.of(x).colorScheme.error),
                ),
              gap,
              for (int i = 0; i < types.length; i++)
                ListTile(
                  leading: Icon(icons[i]),
                  title: Text(types[i]),
                  trailing: Text('${positive(i) ? '+' : '−'}¥${money(r.n)}'),
                  selected: r.type == i,
                  onTap: () => Navigator.pop(x, i),
                ),
              TextButton.icon(
                icon: const Icon(Icons.skip_next_outlined),
                label: const Text('跳过这笔'),
                onPressed: () => Navigator.pop(x, -1),
              ),
            ],
          ),
        ),
      ),
    );
    if (type == null || !mounted) return;
    if (type == -2) {
      await fix(r.line);
      return;
    }
    if (type >= 0 && positive(type) != positive(r.type)) {
      final existing = widget.book.entries.any(
        (e) =>
            e['p'] == draft!.existingNames[r.name] &&
            e['date'] == r.date &&
            e['n'] == r.n &&
            positive(e['t']) == positive(type),
      );
      final repeated = draft!.rows.any(
        (o) =>
            o != r &&
            o.name == r.name &&
            o.date == r.date &&
            o.n == r.n &&
            positive(o.type) == positive(type),
      );
      if ((existing || repeated) &&
          !await confirm(context, '疑似重复', '已有同日同方向同金额流水，仍要导入吗？', ok: '保留'))
        return;
      r.existing = existing;
      r.repeated = repeated;
    }
    if (!mounted) return;
    setState(() {
      error = null;
      r.include = type >= 0;
      if (r.include) {
        r.type = type;
        r.check = false;
      }
      if (!draft!.selected.any((l) => l.check)) flagged = false;
    });
  }

  void back() => setState(() {
    error = null;
    draft = null;
  });
  Widget input() => ListView(
    padding: pad,
    children: [
      Wrap(
        spacing: 8,
        children: [
          FilledButton.tonalIcon(
            onPressed: () => choose(false, scan: true),
            icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('截图'),
          ),
          OutlinedButton.icon(
            onPressed: () => choose(false),
            icon: const Icon(Icons.folder_open),
            label: const Text('TXT'),
          ),
          OutlinedButton.icon(
            onPressed: () => choose(true),
            icon: const Icon(Icons.content_paste),
            label: const Text('粘贴'),
          ),
        ],
      ),
      gap,
      if (reading) const LinearProgressIndicator(),
      if (scanned) const Text('请核对姓名、日期和小数点。'),
      TextField(
        readOnly: reading,
        controller: source,
        autocorrect: false,
        enableSuggestions: false,
        minLines: 10,
        maxLines: 18,
        keyboardType: TextInputType.multiline,
        decoration: const InputDecoration(
          alignLabelWithHint: true,
          labelText: '他人欠我',
          hintText: '林小雨\n2026.2.14 借出 50元\n2026.2.16 还款 20元\n当前欠款 30元',
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
      ),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      gap,
      FilledButton.icon(
        onPressed: reading ? null : preview,
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('识别并核对'),
      ),
    ],
  );
  Widget review(NoteDraft d) {
    final c = Theme.of(context).colorScheme;
    final count = d.selected.where((r) => r.check).length;
    final skipped = d.rows.where((r) => !r.include).length;
    final names = d.names;
    final rows = d.rows.where((r) => !flagged || r.check && r.include).toList();
    final reason = error ?? d.blocker;
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: pad,
            itemCount: 1 + rows.length,
            itemBuilder: (context, index) {
              if (index == 0)
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: c.primary,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '导入后待收 · ${d.selected.length} 笔新增',
                            style: TextStyle(color: c.onPrimary),
                          ),
                          amount(
                            widget.book.total() + d.additional,
                            size: 34,
                            color: c.onPrimary,
                          ),
                          if (skipped > 0)
                            Text(
                              '已跳过 $skipped 笔',
                              style: TextStyle(color: c.onPrimary),
                            ),
                        ],
                      ),
                    ),
                    gap,
                    if (d.issues.isNotEmpty) ...[
                      for (final issue in d.issues.take(6))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            issue,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.error),
                          ),
                          trailing: const Icon(Icons.edit_note),
                          onTap: () {
                            final ln = RegExp(r'^第 (\d+) 行').firstMatch(issue);
                            if (ln == null) {
                              back();
                            } else {
                              fix(int.parse(ln[1]!));
                            }
                          },
                        ),
                      TextButton.icon(
                        onPressed: back,
                        icon: const Icon(Icons.edit_note),
                        label: Text('修改原文 · ${d.issues.length} 处'),
                      ),
                    ],
                    for (final name in names) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            '${d.rows.where((r) => r.name == name).length} 笔',
                            if (d.expected[name] == null)
                              '未标余额'
                            else if (d.mismatch(name))
                              '原文 ¥${money(d.expected[name]!)} · 不符'
                            else
                              '余额一致',
                            if (d.existingNames.containsKey(name))
                              '合并后 ¥${money(d.originalBalances[name]! + d.delta(name))}',
                          ].join(' · '),
                          style: TextStyle(
                            color: d.mismatch(name)
                                ? c.error
                                : c.onSurfaceVariant,
                          ),
                        ),
                        trailing: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .38,
                          ),
                          child: amount(d.sourceBalance(name)),
                        ),
                      ),
                      if (d.existingNames.containsKey(name) &&
                          d.selected.any((r) => r.name == name))
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: d.confirmedNames.contains(name),
                          title: Text('合并至已有的「$name」'),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              d.confirmedNames.add(name);
                            } else {
                              d.confirmedNames.remove(name);
                            }
                          }),
                        ),
                    ],
                    const Divider(),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          showCheckmark: false,
                          selected: !flagged,
                          label: Text('全部 ${d.rows.length}'),
                          onSelected: (_) => setState(() => flagged = false),
                        ),
                        ChoiceChip(
                          showCheckmark: false,
                          selected: flagged,
                          label: Text('待核对 $count'),
                          onSelected: count == 0
                              ? null
                              : (_) => setState(() => flagged = true),
                        ),
                      ],
                    ),
                  ],
                );
              final r = rows[index - 1];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => inspect(r),
                leading: Icon(
                  !r.include
                      ? Icons.skip_next_outlined
                      : r.check
                      ? Icons.help_outline
                      : icons[r.type],
                  color: r.check && r.include ? c.error : c.primary,
                ),
                title: Text(
                  '${r.name} · ${types[r.type]}  ${positive(r.type) ? '+' : '−'}¥${money(r.n)}',
                ),
                subtitle: Text(
                  [
                    if (!r.include) '跳过',
                    if (r.existing) '账本疑似已有' else if (r.repeated) '原文疑似重复',
                    r.source,
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.chevron_right),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (reason != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    reason,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.onSurfaceVariant),
                  ),
                ),
              FilledButton.icon(
                onPressed: d.blocker == null ? () => commit(d) : null,
                icon: const Icon(Icons.playlist_add_check),
                label: Text('导入 ${d.selected.length} 笔'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: draft == null,
    onPopInvokedWithResult: (did, _) {
      if (!did) back();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(draft == null ? '导入旧账本' : '核对流水'),
        leading: draft == null ? null : action('修改原文', Icons.arrow_back, back),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 710),
            child: draft == null ? input() : review(draft!),
          ),
        ),
      ),
    ),
  );
}
