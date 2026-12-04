import 'package:flutter/material.dart';

import '../learn/learn_scope.dart';
import '../models/study_data.dart';
import '../state/study_controller.dart';
import '../theme/study_theme.dart';
import '../util/format.dart';
import '../widgets/study_widgets.dart';
import 'study_scope.dart';
import 'undone_work_page.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = StudyScope.of(context);
    final lessons = controller.lessonsOn(DateTime.now());
    final tasks = controller.openHomework.take(3).toList();
    final exams = controller.upcomingExams.take(3).toList();
    final average = controller.overallAverage;
    final openCount = controller.openHomework.length;
    final examCount = controller.upcomingExams.length;
    final overdueCount = controller.openHomework
        .where((h) => dateOnly(h.due).isBefore(dateOnly(DateTime.now())))
        .length;
    final scheme = Theme.of(context).colorScheme;
    final name = LearnScope.of(context).user?.name;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            HeroBanner(
              icon: Icons.waving_hand_outlined,
              title: name == null ? 'Բարի գալուստ' : 'Բարև, $name',
              subtitle: 'Այստեղ երևում են այսօրվա դասերը, չարված աշխատանքները և մոտակա քննությունները։',
              bottom: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  HeroChip(icon: Icons.today_outlined, label: formatDay(DateTime.now())),
                  HeroChip(
                    icon: Icons.menu_book_outlined,
                    label: lessons.isEmpty
                        ? 'Այսօր դասեր չկան'
                        : 'Այսօր՝ ${lessons.length} դաս',
                  ),
                  if (overdueCount > 0)
                    HeroChip(
                      icon: Icons.warning_amber_rounded,
                      label: 'Ուշացած՝ $overdueCount',
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final tiles = [
                  StatTile(
                    label: 'Միջին գնահատական',
                    value: formatPercent(average),
                    icon: Icons.school_outlined,
                    accent: scheme.primary,
                  ),
                  StatTile(
                    label: 'Չարված աշխատանք',
                    value: '$openCount',
                    icon: Icons.assignment_outlined,
                    accent: StudyTheme.warm(scheme),
                    tooltip: 'Դիտել բոլոր չարված աշխատանքները',
                    onTap: () =>
                        Navigator.of(context)
                            .push(MaterialPageRoute<void>(builder: (_) => const UndoneWorkPage())),
                  ),
                  StatTile(
                    label: 'Մոտակա քննություն',
                    value: '$examCount',
                    icon: Icons.event_note_outlined,
                    accent: StudyTheme.violet(scheme),
                  ),
                ];
                if (constraints.maxWidth < 700) {
                  return Column(
                    children: [
                      for (var i = 0; i < tiles.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        tiles[i],
                      ],
                    ],
                  );
                }
                return Row(
                  children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(child: tiles[i]),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            SectionHeader(
              title: 'Այսօրվա դասերը',
              action: TextButton(
                onPressed: () => NavScope.maybeOf(context)?.goTo(2),
                child: const Text('Օրացույց'),
              ),
            ),
            if (lessons.isEmpty)
              const EmptyHint(
                icon: Icons.menu_book_outlined,
                message: 'Այսօր դաս չկա։ Դաս ավելացրեք օրացույցից կամ առարկայի էջից։',
              )
            else
              for (final lesson in lessons) ...[
                _ClassCard(controller: controller, lesson: lesson),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 20),
            SectionHeader(
              title: 'Ինչ պետք է անել',
              action: TextButton(
                onPressed: () => NavScope.maybeOf(context)?.goTo(3),
                child: const Text('Աշխատանք'),
              ),
            ),
            if (tasks.isEmpty)
              const EmptyHint(
                icon: Icons.assignment_turned_in_outlined,
                message:
                    'Չարված աշխատանք չկա։ Նորը կերևա այստեղ։',
              )
            else
              for (final item in tasks) ...[
                _HomeworkCard(controller: controller, item: item),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 20),
            SectionHeader(
              title: 'Քննություններ',
              action: TextButton(
                onPressed: () => NavScope.maybeOf(context)?.goTo(2),
                child: const Text('Օրացույց'),
              ),
            ),
            if (exams.isEmpty)
              const EmptyHint(
                icon: Icons.event_available_outlined,
                message: 'Մոտակա քննություն չկա։',
              )
            else
              for (final item in exams) ...[
                _ExamCard(controller: controller, item: item),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _ClassCard extends StatelessWidget {
  const _ClassCard({required this.controller, required this.lesson});

  final StudyController controller;
  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final subject = controller.subjectById(lesson.subjectId);
    final place = [
      if (subject != null && subject.teacher.isNotEmpty) subject.teacher,
      if (subject != null && subject.room.isNotEmpty) subject.room,
      lesson.summary,
    ].where((part) => part.isNotEmpty).join(' · ');
    return StudyTile(
      color: subject?.color ?? Theme.of(context).colorScheme.primary,
      title: lesson.title,
      subtitle: [
        subject?.name ?? 'Առարկա',
        place,
      ].where((part) => part.isNotEmpty).join('\n'),
    );
  }
}

class _HomeworkCard extends StatelessWidget {
  const _HomeworkCard({required this.controller, required this.item});

  final StudyController controller;
  final HomeworkItem item;

  @override
  Widget build(BuildContext context) {
    final subject = controller.subjectById(item.subjectId);
    final overdue = dateOnly(item.due).isBefore(dateOnly(DateTime.now()));
    return StudyTile(
      color: subject?.color ?? Theme.of(context).colorScheme.primary,
      title: item.title,
      subtitle: '${subject?.name ?? 'Առարկա'} · ${dueLabel(item.due)}',
      trailing: overdue
          ? Icon(Icons.warning_amber_rounded, color: Theme.of(context).colorScheme.error)
          : null,
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.controller, required this.item});

  final StudyController controller;
  final ExamItem item;

  @override
  Widget build(BuildContext context) {
    final subject = controller.subjectById(item.subjectId);
    return StudyTile(
      color: subject?.color ?? Theme.of(context).colorScheme.primary,
      title: item.title,
      subtitle: [
        subject?.name ?? 'Առարկա',
        formatDayTime(item.when),
        item.location,
      ].where((part) => part.isNotEmpty).join(' · '),
    );
  }
}
