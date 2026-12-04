import 'package:flutter/material.dart';

import '../data/db/storage_exception.dart';
import '../logic/academics.dart';
import '../models/study_data.dart';
import '../theme/study_theme.dart';
import '../util/format.dart';
import '../widgets/study_widgets.dart';
import '../widgets/user_avatar.dart';
import 'learn_scope.dart';
import 'student_details.dart';

// ---------------------------------------------------------------------------
// Ադմինի վահանակ՝ մեկ սովորողի տվյալները։ Հասանելի է միայն ադմինին։
// Գաղտնաբառը երբեք չի ցուցադրվում (բազայում կա միայն աղով հեշը). ադմինը
// կարող է միայն սահմանել նորը։
// ---------------------------------------------------------------------------

class AdminStudentPage extends StatefulWidget {
  const AdminStudentPage({super.key, required this.userId});

  final String userId;

  @override
  State<AdminStudentPage> createState() => _AdminStudentPageState();
}

class _AdminStudentPageState extends State<AdminStudentPage> {
  Future<StudentDetails>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<StudentDetails> _load() => LearnScope.of(context).loadStudentDetails(widget.userId);

  void _reload() => setState(() => _future = _load());

  Future<void> _changePassword(StudentDetails student) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _PasswordDialog(userId: student.id, name: student.name),
    );
    if (changed == true && mounted) {
      showStudyMessage(context, '«${student.name}»-ի գաղտնաբառը փոխվեց։');
    }
  }

  Future<void> _setBlocked(StudentDetails student, bool blocked) async {
    final learn = LearnScope.of(context);
    final error = await learn.setAccountBlocked(student.id, blocked);
    if (!mounted) return;
    showStudyMessage(
      context,
      error ?? (blocked ? 'Հաշիվը արգելափակվեց։' : 'Հաշիվը ապաարգելափակվեց։'),
    );
    if (error == null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    if (!learn.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Սովորող')),
        body: const EmptyHint(
          icon: Icons.lock_outline,
          message: 'Այս բաժինը հասանելի է միայն ադմինին։',
        ),
      );
    }
    return FutureBuilder<StudentDetails>(
      future: _future,
      builder: (context, snapshot) {
        final student = snapshot.data;
        Widget body;
        if (snapshot.connectionState != ConnectionState.done && student == null) {
          body = const Center(child: CircularProgressIndicator());
        } else if (snapshot.hasError || student == null) {
          final error = snapshot.error;
          body = Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmptyHint(
                    icon: Icons.error_outline,
                    message: error is StorageException
                        ? error.message
                        : 'Չհաջողվեց բեռնել սովորողի տվյալները։',
                  ),
                  FilledButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Կրկին փորձել'),
                  ),
                ],
              ),
            ),
          );
        } else {
          body = _StudentView(
            student: student,
            allClosed: learn.adminOnlyLogin,
            onChanged: _reload,
            onChangePassword: () => _changePassword(student),
            onBlockedChanged: (value) => _setBlocked(student, value),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(student?.name ?? 'Սովորող'),
            actions: [
              IconButton(tooltip: 'Թարմացնել', onPressed: _reload, icon: const Icon(Icons.refresh)),
            ],
          ),
          body: body,
        );
      },
    );
  }
}

class _StudentView extends StatelessWidget {
  const _StudentView({
    required this.student,
    required this.allClosed,
    required this.onChanged,
    required this.onChangePassword,
    required this.onBlockedChanged,
  });

  final StudentDetails student;
  final bool allClosed;
  final VoidCallback onChanged;
  final VoidCallback onChangePassword;
  final ValueChanged<bool> onBlockedChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = student.profile;
    final open = student.openHomework;
    final done = student.doneHomework;
    final completion = student.homeworkCompletion;
    final mastery = student.averageMastery;
    final lastActivity = student.lastActivity;

    final (statusLabel, statusIcon) = student.blocked
        ? ('Արգելափակված', Icons.block)
        : allClosed
        ? ('Մուտքը փակ է բոլոր սովորողների համար', Icons.lock_outline)
        : ('Ակտիվ', Icons.verified_outlined);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // ------------------------- Գլխամաս -------------------------
            Container(
              decoration: BoxDecoration(
                gradient: studyHeroGradient(scheme),
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.all(22),
              child: Wrap(
                spacing: 24,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AvatarEditor(
                    userId: student.id,
                    name: student.name,
                    avatar: student.avatar,
                    onChanged: onChanged,
                    foreground: Colors.white,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          student.name,
                          style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            HeroChip(icon: statusIcon, label: statusLabel),
                            HeroChip(
                              icon: Icons.event_outlined,
                              label: student.createdAt == null
                                  ? 'Սովորող'
                                  : 'Սովորող · հաշիվը ստեղծվել է ${formatDate(student.createdAt!.toLocal())}',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ------------------------- Ցուցանիշներ -------------------------
            _TileGrid(
              minTileWidth: 300,
              tiles: [
                StatTile(
                  label: 'Միջին գնահատական (GPA)',
                  value: formatPercent(student.gpa),
                  icon: Icons.school_outlined,
                  accent: scheme.primary,
                ),
                StatTile(
                  label: 'Չարված աշխատանք',
                  value: '${open.length}',
                  icon: Icons.assignment_outlined,
                  accent: StudyTheme.warm(scheme),
                ),
                StatTile(
                  label: 'Փորձի միավոր',
                  value: profile == null
                      ? notAvailable
                      : '${profile.xp} XP · մակ. ${profile.level}',
                  icon: Icons.bolt_outlined,
                  accent: StudyTheme.violet(scheme),
                ),
                StatTile(
                  label: 'Ճշտություն',
                  value: student.accuracy == null
                      ? notAvailable
                      : '${student.accuracy!.toStringAsFixed(0)}%',
                  icon: Icons.track_changes_outlined,
                  accent: StudyTheme.success(scheme),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ------------------------- Մուտք և անվտանգություն -------------------------
            const SectionHeader(title: 'Մուտք և անվտանգություն'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: const IconBadge(icon: Icons.badge_outlined, size: 40),
                    title: const Text('Մուտքանուն'),
                    subtitle: SelectableText(student.name),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: const IconBadge(icon: Icons.password_outlined, size: 40),
                    title: const Text('Գաղտնաբառ'),
                    subtitle: const Text(
                      'Պահվում է միայն գաղտնագրված (աղով հեշ) տեսքով և չի կարող դիտվել։ '
                      'Կարող եք սահմանել նոր գաղտնաբառ։',
                    ),
                    trailing: OutlinedButton(
                      onPressed: onChangePassword,
                      child: const Text('Փոխել'),
                    ),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    activeTrackColor: scheme.error,
                    secondary: IconBadge(
                      icon: student.blocked ? Icons.block : Icons.verified_user_outlined,
                      color: student.blocked ? scheme.error : StudyTheme.success(scheme),
                      size: 40,
                    ),
                    title: const Text('Հաշիվը արգելափակված է'),
                    subtitle: Text(
                      student.blocked
                          ? 'Սովորողը չի կարող մուտք գործել, մինչև դուք չապաարգելափակեք։'
                          : 'Սովորողը կարող է մուտք գործել։',
                    ),
                    value: student.blocked,
                    onChanged: onBlockedChanged,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ------------------------- Առաջընթաց -------------------------
            const SectionHeader(title: 'Ակադեմիական առաջընթաց'),
            _TileGrid(
              minTileWidth: 200,
              tiles: [
                _Fact(
                  icon: Icons.task_alt,
                  label: 'Արված աշխատանքներ',
                  value: completion == null
                      ? notAvailable
                      : '${done.length}/${student.study.homework.length} · ${(completion * 100).round()}%',
                  progress: completion,
                ),
                _Fact(
                  icon: Icons.psychology_outlined,
                  label: 'Միջին յուրացում',
                  value: mastery == null ? notAvailable : '${(mastery * 100).round()}%',
                  progress: mastery,
                ),
                _Fact(
                  icon: Icons.menu_book_outlined,
                  label: 'Ավարտված դասեր',
                  value: profile == null ? notAvailable : '${profile.history.length}',
                ),
                _Fact(
                  icon: Icons.emoji_events_outlined,
                  label: 'Ձեռքբերումներ',
                  value: profile == null ? notAvailable : '${profile.achievements.length}',
                ),
                _Fact(
                  icon: Icons.history,
                  label: 'Վերջին ակտիվություն',
                  value: lastActivity == null ? notAvailable : formatDate(lastActivity),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ------------------------- Առարկաներ -------------------------
            SectionHeader(title: 'Առարկաներ (${student.study.subjects.length})'),
            if (student.study.subjects.isEmpty)
              const EmptyHint(
                icon: Icons.menu_book_outlined,
                message: 'Սովորողը դեռ առարկաներ չի ավելացրել։',
              )
            else
              for (final subject in student.study.subjects)
                _Spaced(
                  child: _SubjectRow(subject: subject, average: student.averageFor(subject.id)),
                ),
            if (student.chosenSubjects.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Ուսուցման առարկաներ', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in student.chosenSubjects)
                    Chip(
                      avatar: CircleAvatar(backgroundColor: Color(s.colorValue)),
                      label: Text(s.title),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),

            // ------------------------- Աշխատանքներ -------------------------
            SectionHeader(title: 'Չարված աշխատանքներ (${open.length})'),
            if (open.isEmpty)
              const EmptyHint(icon: Icons.task_alt, message: 'Չարված աշխատանք չկա։')
            else
              for (final item in open)
                _Spaced(
                  child: _HomeworkRow(student: student, item: item),
                ),
            const SizedBox(height: 12),
            SectionHeader(title: 'Արված աշխատանքներ (${done.length})'),
            if (done.isEmpty)
              const EmptyHint(icon: Icons.assignment_outlined, message: 'Արված աշխատանք դեռ չկա։')
            else
              for (final item in done)
                _Spaced(
                  child: _HomeworkRow(student: student, item: item),
                ),
          ],
        ),
      ),
    );
  }
}

class _Spaced extends StatelessWidget {
  const _Spaced({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 10), child: child);
}

class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles, this.minTileWidth = 180});

  final List<Widget> tiles;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final fit = ((constraints.maxWidth + gap) / (minTileWidth + gap)).floor();
        final columns = fit.clamp(1, tiles.length > 4 ? 3 : 4);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final t in tiles) SizedBox(width: width, child: t)],
        );
      },
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value, this.progress});

  final IconData icon;
  final String label;
  final String value;

  /// 0..1՝ ցույց տալու համար առաջընթացի գիծ (`null`՝ առանց գծի)։
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(value, style: theme.textTheme.titleLarge),
            if (progress != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: progress!.clamp(0, 1), minHeight: 6),
              ),
            ] else
              const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({required this.subject, required this.average});

  final Subject subject;
  final double? average;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (subject.teacher.isNotEmpty) subject.teacher,
      '${formatNumber(subject.credits)} կրեդիտ',
    ].join(' · ');
    return StudyTile(
      color: subject.color,
      title: subject.name,
      subtitle: details,
      trailing: Text(
        average == null
            ? 'Գնահատական չկա'
            : '${formatPercent(average)} ${Academics.letter(average!)}',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _HomeworkRow extends StatelessWidget {
  const _HomeworkRow({required this.student, required this.item});

  final StudentDetails student;
  final HomeworkItem item;

  @override
  Widget build(BuildContext context) {
    final subject = student.subjectById(item.subjectId);
    final scheme = Theme.of(context).colorScheme;
    final overdue = !item.done && dateOnly(item.due).isBefore(dateOnly(DateTime.now()));
    return StudyTile(
      color: subject?.color ?? scheme.primary,
      title: item.title,
      subtitle: [
        subject?.name ?? 'Առարկա',
        '${priorityLabel(item.priority)} · ${statusLabel(item.status)}',
        item.done ? 'Վերջնաժամկետ՝ ${formatDay(item.due)}' : dueLabel(item.due),
        if (item.notes.trim().isNotEmpty) item.notes,
      ].join('\n'),
      trailing: overdue ? Icon(Icons.warning_amber_rounded, color: scheme.error) : null,
    );
  }
}

// ---------------------------------------------------------------------------
// Նոր գաղտնաբառի սահմանում
// ---------------------------------------------------------------------------

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.userId, required this.name});

  final String userId;
  final String name;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  var _hidden = true;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final learn = LearnScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await learn.resetPassword(widget.userId, _password.text, _confirm.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final toggle = IconButton(
      tooltip: _hidden ? 'Ցույց տալ' : 'Թաքցնել',
      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
      onPressed: () => setState(() => _hidden = !_hidden),
    );
    return AlertDialog(
      title: Text('Նոր գաղտնաբառ՝ ${widget.name}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Հին գաղտնաբառը հնարավոր չէ դիտել։ Սահմանեք նորը և հաղորդեք սովորողին։',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _password,
                autofocus: true,
                obscureText: _hidden,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Նոր գաղտնաբառ (առնվազն 4 նիշ)',
                  suffixIcon: toggle,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirm,
                obscureText: _hidden,
                enableSuggestions: false,
                autocorrect: false,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(labelText: 'Կրկնեք գաղտնաբառը'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Չեղարկել'),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Պահել')),
      ],
    );
  }
}
