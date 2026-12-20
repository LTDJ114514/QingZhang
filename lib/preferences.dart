part of 'main.dart';

const themeNames = ['薄荷', '海蓝', '鸢尾', '玫瑰', '琥珀'];

class Options {
  const Options([this.raw = const {}]);
  final RowData raw;
  bool get monet => raw['monet'] ?? true;
  bool get compact => raw['compact'] ?? false;
  bool get avatars => raw['avatars'] ?? true;
  bool get breakdown => raw['breakdown'] ?? true;
  bool get mask => raw['mask'] ?? false;
  bool get widgetPeople => raw['widgetPeople'] ?? true;
  int get mode => raw['mode'] ?? 0;
  int get hue => raw['hue'] ?? 0;
  int get sort => raw['sort'] ?? 0;
  int get hour => raw['hour'] ?? 9;
  int get quickType => raw['quickType'] ?? 0;
  List<int> get amounts => (raw['amounts'] as String? ?? '5,10,20,50,100')
      .split(',')
      .map(int.parse)
      .toList();
}

_QingAppState? controller(BuildContext x) =>
    x.dependOnInheritedWidgetOfExactType<_PaletteScope>()?.state;
Options options(BuildContext x) => controller(x)?.opts ?? const Options();

extension Prefs on LedgerState {
  void change(String key, Object value) =>
      controller(context)?.patch(key, value);
  Widget section(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
    child: Text(
      title,
      style: TextStyle(
        fontSize: 15,
        color: c.primary,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
  Widget group(List<Widget> children) => Material(
    color: c.surfaceContainerLow,
    borderRadius: BorderRadius.circular(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  Widget toggle(String title, IconData icon, String name, bool on) =>
      SwitchListTile(
        secondary: Icon(icon),
        title: Text(title),
        value: on,
        onChanged: (v) => change(name, v),
      );
  Future<void> choice(
    String title,
    String key,
    List<String> items,
    int current,
  ) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (x) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: pad,
          children: [
            Text(title, style: Theme.of(x).textTheme.titleLarge),
            gap,
            for (final (i, label) in items.indexed)
              ListTile(
                title: Text(label),
                selected: i == current,
                trailing: i == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(x, i),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) change(key, picked);
  }

  Future<void> selectHour() => choice('提醒时间', 'hour', [
    for (int h = 0; h < 24; h++) '${h.toString().padLeft(2, '0')}:00',
  ], options(context).hour);
  Future<void> quickAmounts() async {
    String text = options(context).amounts.join('  ');
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (x) => StatefulBuilder(
        builder: (x, update) => AlertDialog(
          scrollable: true,
          title: const Text('快捷金额'),
          content: TextFormField(
            initialValue: text,
            autofocus: true,
            onChanged: (v) => text = v,
            decoration: InputDecoration(
              labelText: '元 · 空格分隔',
              errorText: error,
              errorMaxLines: 2,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(x, '5,10,20,50,100'),
              child: const Text('默认'),
            ),
            FilledButton(
              onPressed: () {
                final list = text
                    .trim()
                    .split(RegExp(r'[，,、\s]+'))
                    .map((v) => int.tryParse(v) ?? 0)
                    .toList();
                if (list.length > 8 ||
                    list.toSet().length != list.length ||
                    list.any((v) => v < 1 || v > 99999)) {
                  update(() => error = '请填 1 至 8 个不同的正整数，最大 99999');
                  return;
                }
                Navigator.pop(x, list.join(','));
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) change('amounts', result);
  }

  Future<void> pinWidget() async {
    try {
      if (await native<bool>('pin') != true) msg('长按桌面，选择小组件中的「轻账」');
    } catch (_) {
      msg('请从桌面的小组件列表添加');
    }
  }

  List<Widget> appearance() {
    final o = options(context);
    final dynamicOn = o.monet && controller(context)?.tones?.length == 65;
    final big =
        MediaQuery.textScalerOf(context).scale(14) > 19 ||
        MediaQuery.sizeOf(context).width < 360;
    final labels = ['系统', '浅色', '深色'];
    const sorts = ['待收金额', '最近往来', '提醒日期', '姓名'];
    return [
      section('外观'),
      group([
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (final (i, icon) in [
                  Icons.brightness_auto_outlined,
                  Icons.light_mode_outlined,
                  Icons.dark_mode_outlined,
                ].indexed)
                  ButtonSegment(
                    value: i,
                    label: Text(labels[i]),
                    icon: big ? null : Icon(icon),
                  ),
              ],
              selected: {o.mode},
              onSelectionChanged: (v) => change('mode', v.first),
            ),
          ),
        ),
        const PaletteSwitch(),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Wrap(
            alignment: WrapAlignment.spaceAround,
            spacing: 4,
            children: [
              for (int i = 0; i < themeNames.length; i++)
                Builder(
                  builder: (x) {
                    final scheme =
                        schemes[i * 4 +
                            (c.brightness == Brightness.dark ? 2 : 0)];
                    final active = !dynamicOn && o.hue == i;
                    return Semantics(
                      selected: active,
                      child: IconButton(
                        tooltip: themeNames[i],
                        onPressed: () => controller(
                          context,
                        )?.refresh({'hue': i, 'monet': false}),
                        icon: Container(
                          height: 36,
                          width: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(
                              active ? 12 : 24,
                            ),
                          ),
                          child: active
                              ? Icon(Icons.check, color: scheme.onPrimary)
                              : null,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ]),
      section('账本'),
      group([
        ListTile(
          leading: const Icon(Icons.sort),
          title: const Text('人员排序'),
          subtitle: Text(sorts[o.sort]),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => choice('人员排序', 'sort', sorts, o.sort),
        ),
        toggle('紧凑列表', Icons.density_small, 'compact', o.compact),
        toggle('显示头像', Icons.account_circle_outlined, 'avatars', o.avatars),
        toggle(
          '显示借出和实收汇总',
          Icons.view_agenda_outlined,
          'breakdown',
          o.breakdown,
        ),
      ]),
      section('快速记账'),
      group([
        ListTile(
          leading: const Icon(Icons.payments_outlined),
          title: const Text('快捷金额'),
          subtitle: Text(o.amounts.map((v) => '¥$v').join('  ')),
          trailing: const Icon(Icons.edit_outlined),
          onTap: quickAmounts,
        ),
        ListTile(
          leading: const Icon(Icons.add_circle_outline),
          title: const Text('默认记账类型'),
          subtitle: Text(types[o.quickType]),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              choice('默认类型', 'quickType', types.take(4).toList(), o.quickType),
        ),
      ]),
      section('桌面小组件'),
      Container(
        decoration: BoxDecoration(
          color: c.primaryContainer,
          borderRadius: BorderRadius.circular(24),
        ),
        padding: pad,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '轻账 · 待收回${o.widgetPeople && !locked ? ' · ${b.balance.values.where((v) => v > 0).length} 人' : ''}',
              style: TextStyle(color: c.onPrimaryContainer),
            ),
            if (o.mask || locked)
              Text(
                '••••',
                style: TextStyle(color: c.onPrimaryContainer, fontSize: 26),
              )
            else
              amount(b.total(), size: 26, color: c.onPrimaryContainer),
            gap,
            FilledButton.icon(
              onPressed: pinWidget,
              icon: const Icon(Icons.add),
              label: const Text('添加到桌面'),
            ),
          ],
        ),
      ),
      SwitchListTile(
        secondary: const Icon(Icons.visibility_off_outlined),
        title: const Text('隐藏桌面金额'),
        subtitle: locked ? const Text('应用锁已开启') : null,
        value: o.mask || locked,
        onChanged: locked ? null : (v) => change('mask', v),
      ),
      if (!locked)
        toggle('显示待收人数', Icons.group_outlined, 'widgetPeople', o.widgetPeople),
    ];
  }
}
