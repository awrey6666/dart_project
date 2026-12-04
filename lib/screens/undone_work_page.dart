import 'package:flutter/material.dart';

import '../models/study_data.dart';
import '../theme/study_theme.dart';
import '../util/format.dart';
import '../widgets/editors.dart';
import '../widgets/study_widgets.dart';
import 'study_scope.dart';

/// Մուտք գործած սովորողի բոլոր չարված աշխատանքները։
///
/// Տվյալները գալիս են [StudyController]-ից, որը բեռնում է միայն ընթացիկ
/// սովորողի պլանը բազայից, ուստի ուրիշի աշխատանքները այստեղ չեն երևում։
class UndoneWorkPage extends StatefulWidget {
  const UndoneWorkPage({super.key});

  @override
  State<UndoneWorkPage> createState() => _UndoneWorkPageState();
}

class _UndoneWorkPageState extends State<UndoneWorkPage> {
  @override
  void initState() {
    super.initState();
    // Բացելիս թարմացվում է բազայից (ոչ թե ցույց տրվում հին պատճենը)։
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) StudyScope.of(context).reload();
    });
  }

  Future<void> _open(HomeworkItem item) async {
    final controller = StudyScope.of(context);
    final edited = await showHomeworkEditor(context, subjects: controller.subjects, existing: item);
    if (edited == null || !mounted) return;
    final message = await controller.saveHomework(edited);
    if (mounted) showStudyMessage(context, message);
  }

  Future<void> _advance(HomeworkItem item) async {
    final controller = StudyScope.of(context);
    final next = item.status == TaskStatus.todo ? TaskStatus.doing : TaskStatus.done;
    final message = await controller.setHomeworkStatus(item.id, next);
    if (!mounted) return;
    showStudyMessage(
      context,
      message ?? (next == TaskStatus.done ? '«${item.title}» նշվեց արված։' : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = StudyScope.of(context);
    final items = controller.openHomework;
    final scheme = Theme.of(context).colorScheme;

    Widget body;
    if (controller.userId == null) {
      body = const EmptyHint(
        icon: Icons.lock_outline,
        message: 'Մուտք գործեք, որպեսզի տեսնեք ձեր աշխատանքները։',
      );
    } else if (controller.loading && items.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (controller.loadError != null) {
      body = _Message(
        icon: Icons.error_outline,
        color: scheme.error,
        message: controller.loadError!,
        action: FilledButton.icon(
          onPressed: controller.reload,
          icon: const Icon(Icons.refresh),
          label: const Text('Կրկին փորձել'),
        ),
      );
    } else if (items.isEmpty) {
      body = _Message(
        icon: Icons.task_alt,
        color: scheme.primary,
        message: 'Չարված աշխատանք չկա։ Բոլոր աշխատանքները արված են։',
        action: OutlinedButton.icon(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Վերադառնալ գլխավոր'),
        ),
      );
    } else {
      final overdue = items.where(_isOverdue).length;
      body = RefreshIndicator(
        onRefresh: controller.reload,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          itemCount: items.length + 1,
          separatorBuilder: (context, index) => SizedBox(height: index == 0 ? 16 : 12),
          itemBuilder: (context, index) {
            if (index == 0) {
              final doing = items.where((h) => h.status == TaskStatus.doing).length;
              return HeroBanner(
                icon: Icons.pending_actions_outlined,
                title: 'Ընդամենը ${items.length} աշխատանք',
                subtitle: overdue == 0
                    ? 'Սեղմեք աշխատանքը՝ մանրամասները դիտելու և խմբագրելու համար։'
                    : 'Որից $overdue-ը ուշացած է։ Սեղմեք աշխատանքը՝ մանրամասները դիտելու համար։',
                bottom: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    HeroChip(
                      icon: Icons.radio_button_unchecked,
                      label: 'Չսկսված՝ ${items.length - doing}',
                    ),
                    HeroChip(icon: Icons.timelapse, label: 'Ընթացքում՝ $doing'),
                    if (overdue > 0)
                      HeroChip(icon: Icons.warning_amber_rounded, label: 'Ուշացած՝ $overdue'),
                  ],
                ),
              );
            }
            final item = items[index - 1];
            return _UndoneTile(
              item: item,
              subject: controller.subjectById(item.subjectId),
              onTap: () => _open(item),
              onAdvance: () => _advance(item),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Չարված աշխատանք'),
        actions: [
          IconButton(
            tooltip: 'Թարմացնել',
            onPressed: controller.loading || controller.userId == null ? null : controller.reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: controller.loading && items.isNotEmpty
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: body),
      ),
    );
  }
}

bool _isOverdue(HomeworkItem item) =>
    !item.done && dateOnly(item.due).isBefore(dateOnly(DateTime.now()));

class _UndoneTile extends StatelessWidget {
  const _UndoneTile({
    required this.item,
    required this.subject,
    required this.onTap,
    required this.onAdvance,
  });

  final HomeworkItem item;
  final Subject? subject;
  final VoidCallback onTap;
  final VoidCallback onAdvance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overdue = _isOverdue(item);
    final color = subject?.color ?? scheme.primary;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: overdue
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(StudyTheme.radiusLarge),
              side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
            )
          : null,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 0, 14),
                child: Container(
                  width: 5,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: Text(item.title, style: theme.textTheme.titleMedium)),
                          Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subject?.name ?? 'Առարկա',
                        style: TextStyle(color: color, fontWeight: FontWeight.w700),
                      ),
                      if (item.notes.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          item.notes,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _Badge(
                            icon: overdue ? Icons.warning_amber_rounded : Icons.event_outlined,
                            text: dueLabel(item.due),
                            color: overdue ? scheme.error : scheme.onSurfaceVariant,
                          ),
                          _Badge(
                            icon: Icons.flag_outlined,
                            text: 'Կարևորություն՝ ${priorityLabel(item.priority)}',
                            color: scheme.onSurfaceVariant,
                          ),
                          _Badge(
                            icon: item.status == TaskStatus.doing
                                ? Icons.timelapse
                                : Icons.radio_button_unchecked,
                            text: statusLabel(item.status),
                            color: item.status == TaskStatus.doing
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: onAdvance,
                          icon: Icon(
                            item.status == TaskStatus.todo ? Icons.play_arrow : Icons.check,
                            size: 18,
                          ),
                          label: Text(item.status == TaskStatus.todo ? 'Սկսել' : 'Նշել արված'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.color,
    required this.message,
    required this.action,
  });

  final IconData icon;
  final Color color;
  final String message;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 44, color: color),
            ),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 20),
            action,
          ],
        ),
      ),
    );
  }
}
