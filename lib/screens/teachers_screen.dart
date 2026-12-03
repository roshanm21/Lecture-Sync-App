import 'package:flutter/material.dart';

import '../core/model_manager.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class TeachersScreen extends StatefulWidget {
  const TeachersScreen({super.key});

  @override
  State<TeachersScreen> createState() => _TeachersScreenState();
}

class _TeachersScreenState extends State<TeachersScreen> {
  final s = Services.I;
  List<Teacher> _teachers = [];
  List<ModelSpec> _models = [];
  Map<int, int> _clips = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await s.db.teachers();
    final m = await s.models.installed();
    final c = await s.db.clipCounts();
    if (mounted) {
      setState(() {
        _teachers = t;
        _models = m;
        _clips = c;
      });
    }
  }

  Future<void> _add() async {
    final n = await askText(context, title: 'New teacher', hint: 'name');
    if (n == null || n.isEmpty) return;
    await s.db.addTeacher(n);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('TEACHERS'),
        actions: [
          IconButton(icon: const Icon(Icons.add), onPressed: _add),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Text(
            'Each teacher learns separately: corrected words get boosted, '
            'repeated fixes become auto-corrections, and corrected sentences '
            'are saved as training clips.',
            style: Retro.small(),
          ),
          const SizedBox(height: 12),
          for (final t in _teachers)
            GestureDetector(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        TeacherDetailScreen(teacher: t, models: _models),
                  ),
                );
                _load();
              },
              child: RetroPanel(
                child: Row(
                  children: [
                    const Icon(Icons.person, color: Retro.green),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.name, style: Retro.body()),
                          Text(
                            'model: ${_modelName(t.modelId)} · '
                            '${t.hotwords.length} boosted words · '
                            '${_clips[t.id] ?? 0} clips',
                            style: Retro.small(),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Retro.dim),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _modelName(String? id) {
    if (id == null) return 'default';
    for (final m in _models) {
      if (m.id == id) return m.name;
    }
    return 'missing!';
  }
}

class TeacherDetailScreen extends StatefulWidget {
  const TeacherDetailScreen(
      {super.key, required this.teacher, required this.models});
  final Teacher teacher;
  final List<ModelSpec> models;

  @override
  State<TeacherDetailScreen> createState() => _TeacherDetailScreenState();
}

class _TeacherDetailScreenState extends State<TeacherDetailScreen> {
  final s = Services.I;
  List<Rule> _rules = [];

  Teacher get t => widget.teacher;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await s.db.rules(t.id);
    if (mounted) setState(() => _rules = r);
  }

  Future<void> _save() async {
    await s.db.updateTeacher(t);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final th = s.settings.ruleThreshold;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.name.toUpperCase()),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () async {
              if (!await askConfirm(context, 'Delete teacher',
                  'Delete ${t.name} and everything learned?')) {
                return;
              }
              await s.db.deleteTeacher(t.id);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          RetroPanel(
            title: 'name',
            child: Row(
              children: [
                Expanded(child: Text(t.name, style: Retro.body())),
                RetroButton(
                  label: 'Rename',
                  small: true,
                  onTap: () async {
                    final n = await askText(context,
                        title: 'Rename', initial: t.name);
                    if (n != null && n.isNotEmpty) {
                      t.name = n;
                      await _save();
                    }
                  },
                ),
              ],
            ),
          ),
          RetroPanel(
            title: 'speech model',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _modelChip(null, 'Default'),
                for (final m in widget.models) _modelChip(m.id, m.name),
              ],
            ),
          ),
          RetroPanel(
            title: 'boosted words (${t.hotwords.length})',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t.hotwords.isEmpty
                      ? 'none yet: they are added when you fix words'
                      : t.hotwords.join(', ').toLowerCase(),
                  style: Retro.body(Retro.glow, 20),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: RetroButton(
                    label: 'Edit list',
                    small: true,
                    onTap: () async {
                      final txt = await askText(
                        context,
                        title: 'One word / phrase per line',
                        initial: t.hotwords.join('\n').toLowerCase(),
                        maxLines: 10,
                      );
                      if (txt == null) return;
                      t.hotwords = txt
                          .split('\n')
                          .map((e) => e.trim().toUpperCase())
                          .where((e) => e.isNotEmpty)
                          .toSet()
                          .toList();
                      await _save();
                    },
                  ),
                ),
              ],
            ),
          ),
          RetroPanel(
            title: 'learned fixes',
            child: _rules.isEmpty
                ? Text('none yet', style: Retro.body(Retro.dim))
                : Column(
                    children: [
                      for (final r in _rules)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '"${r.wrong}" -> "${r.right}"  x${r.count}'
                                '${r.count >= th ? '  AUTO' : ''}',
                                style: Retro.body(
                                    r.count >= th ? Retro.glow : Retro.dim, 20),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, color: Retro.dim),
                              onPressed: () async {
                                await s.db.deleteRule(r.id);
                                _load();
                              },
                            ),
                          ],
                        ),
                    ],
                  ),
          ),
          Text(
            'A fix becomes AUTO after it is made $th times.',
            style: Retro.small(),
          ),
        ],
      ),
    );
  }

  Widget _modelChip(String? id, String label) {
    final on = t.modelId == id;
    return RetroButton(
      label: label,
      small: true,
      face: on ? Retro.green : Retro.panelHi,
      side: on ? Retro.greenDark : Retro.greenDeep,
      textColor: on ? Retro.bg : Retro.glow,
      onTap: () async {
        t.modelId = id;
        await _save();
      },
    );
  }
}
