import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/speak_button.dart';
import '../data/grammar_repository.dart';
import 'grammar_detail_screen.dart';
import 'grammar_visual_widgets.dart';

class _TenseRef {
  final String group;
  final String name;
  final String viName;
  final String formula;
  final String signals;
  final String example;
  final String lessonId;
  final String timelineKey;

  const _TenseRef({
    required this.group,
    required this.name,
    required this.viName,
    required this.formula,
    required this.signals,
    required this.example,
    required this.lessonId,
    required this.timelineKey,
  });
}

class _IrregularVerbRef {
  final String v1;
  final String v2;
  final String v3;
  final String vi;
  final String group; // A-A-A, A-B-B, A-B-C, A-B-A

  const _IrregularVerbRef(this.v1, this.v2, this.v3, this.vi, this.group);
}

/// Offline Grammar Quick-Reference Toolkit:
/// 1) 12 English Tenses Chart (with direct jump to lessons)
/// 2) 55+ Essential Irregular Verbs (V1-V2-V3 with search & TTS)
/// 3) Sentence Construction & Verb Conjugation Rules Cheat-Sheet
class GrammarReferenceScreen extends StatefulWidget {
  final GrammarRepository grammarRepo;

  const GrammarReferenceScreen({super.key, required this.grammarRepo});

  @override
  State<GrammarReferenceScreen> createState() => _GrammarReferenceScreenState();
}

class _GrammarReferenceScreenState extends State<GrammarReferenceScreen> {
  String _verbQuery = '';
  String _verbGroup = 'ALL';

  static const List<_TenseRef> _tenses = [
    // Present
    _TenseRef(
      group: 'Hiện tại (Present)',
      name: 'Present Simple',
      viName: 'Hiện tại đơn',
      formula: 'S + V(s/es)  |  don\'t/doesn\'t + V',
      signals: 'always, usually, often, every day',
      example: 'She works at a hospital.',
      lessonId: 'gram-a1-present-simple',
      timelineKey: 'present_simple',
    ),
    _TenseRef(
      group: 'Hiện tại (Present)',
      name: 'Present Continuous',
      viName: 'Hiện tại tiếp diễn',
      formula: 'S + am/is/are + V-ing',
      signals: 'now, right now, at the moment, Look!',
      example: 'They are studying right now.',
      lessonId: 'gram-a1-present-continuous',
      timelineKey: 'present_continuous',
    ),
    _TenseRef(
      group: 'Hiện tại (Present)',
      name: 'Present Perfect',
      viName: 'Hiện tại hoàn thành',
      formula: 'S + have/has + V3/-ed',
      signals: 'since, for, already, yet, just, ever, never',
      example: 'I have lived here since 2020.',
      lessonId: 'gram-b1-present-perfect',
      timelineKey: 'present_perfect',
    ),
    _TenseRef(
      group: 'Hiện tại (Present)',
      name: 'Present Perfect Continuous',
      viName: 'Hiện tại hoàn thành tiếp diễn',
      formula: 'S + have/has + been + V-ing',
      signals: 'for, since, all morning, lately, how long',
      example: 'He has been waiting for an hour.',
      lessonId: 'gram-b1-present-perfect-continuous',
      timelineKey: 'present_perfect_continuous',
    ),
    // Past
    _TenseRef(
      group: 'Quá khứ (Past)',
      name: 'Past Simple',
      viName: 'Quá khứ đơn',
      formula: 'S + V2/-ed  |  didn\'t + V',
      signals: 'yesterday, last week, ago, in 2019',
      example: 'We visited Da Nang last summer.',
      lessonId: 'gram-a2-past-simple',
      timelineKey: 'past_simple',
    ),
    _TenseRef(
      group: 'Quá khứ (Past)',
      name: 'Past Continuous',
      viName: 'Quá khứ tiếp diễn',
      formula: 'S + was/were + V-ing',
      signals: 'at 8 PM yesterday, while, when (cắt ngang)',
      example: 'I was cooking when he arrived.',
      lessonId: 'gram-a2-past-continuous',
      timelineKey: 'past_continuous',
    ),
    _TenseRef(
      group: 'Quá khứ (Past)',
      name: 'Past Perfect',
      viName: 'Quá khứ hoàn thành',
      formula: 'S + had + V3/-ed',
      signals: 'before, after, by the time (trong quá khứ)',
      example: 'The train had left before we arrived.',
      lessonId: 'gram-b2-past-perfect',
      timelineKey: 'past_perfect',
    ),
    _TenseRef(
      group: 'Quá khứ (Past)',
      name: 'Past Perfect Continuous',
      viName: 'Quá khứ hoàn thành tiếp diễn',
      formula: 'S + had + been + V-ing',
      signals: 'for/since + trước một mốc quá khứ',
      example: 'She was tired because she had been running.',
      lessonId: 'gram-b2-past-perfect-continuous',
      timelineKey: 'past_perfect_continuous',
    ),
    // Future
    _TenseRef(
      group: 'Tương lai (Future)',
      name: 'Future Simple (will / going to)',
      viName: 'Tương lai đơn & Tương lai gần',
      formula: 'S + will + V  |  S + am/is/are going to + V',
      signals: 'tomorrow, next week, soon, I think',
      example: 'I will call you tomorrow.',
      lessonId: 'gram-a2-future',
      timelineKey: 'future_simple',
    ),
    _TenseRef(
      group: 'Tương lai (Future)',
      name: 'Future Continuous',
      viName: 'Tương lai tiếp diễn',
      formula: 'S + will + be + V-ing',
      signals: 'at this time tomorrow, at 9 PM tonight',
      example: 'At 8 PM tonight, I will be having dinner.',
      lessonId: 'gram-b2-future-continuous-perfect',
      timelineKey: 'future_continuous',
    ),
    _TenseRef(
      group: 'Tương lai (Future)',
      name: 'Future Perfect',
      viName: 'Tương lai hoàn thành',
      formula: 'S + will + have + V3/-ed',
      signals: 'by + mốc tương lai, by the time + HTĐ',
      example: 'By Friday, we will have finished the task.',
      lessonId: 'gram-b2-future-continuous-perfect',
      timelineKey: 'future_perfect',
    ),
    _TenseRef(
      group: 'Tương lai (Future)',
      name: 'Future Perfect Continuous',
      viName: 'Tương lai hoàn thành tiếp diễn',
      formula: 'S + will + have + been + V-ing',
      signals: 'by + mốc tương lai + for (thời lượng)',
      example: 'By June, they will have been living here for 5 years.',
      lessonId: 'gram-b2-future-continuous-perfect',
      timelineKey: 'future_perfect_continuous',
    ),
  ];

  static const List<_IrregularVerbRef> _irregularVerbs = [
    // A-A-A
    _IrregularVerbRef('cost', 'cost', 'cost', 'trị giá', 'A-A-A'),
    _IrregularVerbRef('cut', 'cut', 'cut', 'cắt', 'A-A-A'),
    _IrregularVerbRef('hit', 'hit', 'hit', 'đánh, va vào', 'A-A-A'),
    _IrregularVerbRef('hurt', 'hurt', 'hurt', 'làm đau', 'A-A-A'),
    _IrregularVerbRef('let', 'let', 'let', 'cho phép', 'A-A-A'),
    _IrregularVerbRef('put', 'put', 'put', 'đặt, để', 'A-A-A'),
    _IrregularVerbRef('read', 'read', 'read', 'đọc (V2/V3 đọc /red/)', 'A-A-A'),
    _IrregularVerbRef('set', 'set', 'set', 'đặt, thiết lập', 'A-A-A'),
    _IrregularVerbRef('shut', 'shut', 'shut', 'đóng lại', 'A-A-A'),
    // A-B-A
    _IrregularVerbRef('become', 'became', 'become', 'trở nên', 'A-B-A'),
    _IrregularVerbRef('come', 'came', 'come', 'đến', 'A-B-A'),
    _IrregularVerbRef('run', 'ran', 'run', 'chạy', 'A-B-A'),
    // A-B-B
    _IrregularVerbRef('bring', 'brought', 'brought', 'mang theo', 'A-B-B'),
    _IrregularVerbRef('build', 'built', 'built', 'xây dựng', 'A-B-B'),
    _IrregularVerbRef('buy', 'bought', 'bought', 'mua', 'A-B-B'),
    _IrregularVerbRef('catch', 'caught', 'caught', 'bắt kịp', 'A-B-B'),
    _IrregularVerbRef('feel', 'felt', 'felt', 'cảm thấy', 'A-B-B'),
    _IrregularVerbRef('find', 'found', 'found', 'tìm thấy', 'A-B-B'),
    _IrregularVerbRef('get', 'got', 'got', 'nhận được, trở nên', 'A-B-B'),
    _IrregularVerbRef('have', 'had', 'had', 'có', 'A-B-B'),
    _IrregularVerbRef('hear', 'heard', 'heard', 'nghe', 'A-B-B'),
    _IrregularVerbRef('hold', 'held', 'held', 'cầm, tổ chức', 'A-B-B'),
    _IrregularVerbRef('keep', 'kept', 'kept', 'giữ', 'A-B-B'),
    _IrregularVerbRef('leave', 'left', 'left', 'rời đi', 'A-B-B'),
    _IrregularVerbRef('lend', 'lent', 'lent', 'cho mượn', 'A-B-B'),
    _IrregularVerbRef('lose', 'lost', 'lost', 'làm mất, thua', 'A-B-B'),
    _IrregularVerbRef('make', 'made', 'made', 'làm, tạo ra', 'A-B-B'),
    _IrregularVerbRef('mean', 'meant', 'meant', 'có nghĩa là', 'A-B-B'),
    _IrregularVerbRef('meet', 'met', 'met', 'gặp gỡ', 'A-B-B'),
    _IrregularVerbRef('pay', 'paid', 'paid', 'trả tiền', 'A-B-B'),
    _IrregularVerbRef('say', 'said', 'said', 'nói', 'A-B-B'),
    _IrregularVerbRef('sell', 'sold', 'sold', 'bán', 'A-B-B'),
    _IrregularVerbRef('send', 'sent', 'sent', 'gửi', 'A-B-B'),
    _IrregularVerbRef('sit', 'sat', 'sat', 'ngồi', 'A-B-B'),
    _IrregularVerbRef('sleep', 'slept', 'slept', 'ngủ', 'A-B-B'),
    _IrregularVerbRef('spend', 'spent', 'spent', 'dành (thời gian/tiền)', 'A-B-B'),
    _IrregularVerbRef('stand', 'stood', 'stood', 'đứng', 'A-B-B'),
    _IrregularVerbRef('teach', 'taught', 'taught', 'dạy', 'A-B-B'),
    _IrregularVerbRef('tell', 'told', 'told', 'kể, bảo', 'A-B-B'),
    _IrregularVerbRef('think', 'thought', 'thought', 'nghĩ', 'A-B-B'),
    _IrregularVerbRef('understand', 'understood', 'understood', 'hiểu', 'A-B-B'),
    _IrregularVerbRef('win', 'won', 'won', 'chiến thắng', 'A-B-B'),
    // A-B-C
    _IrregularVerbRef('be', 'was / were', 'been', 'thì, là, ở', 'A-B-C'),
    _IrregularVerbRef('begin', 'began', 'begun', 'bắt đầu', 'A-B-C'),
    _IrregularVerbRef('break', 'broke', 'broken', 'làm vỡ', 'A-B-C'),
    _IrregularVerbRef('choose', 'chose', 'chosen', 'chọn', 'A-B-C'),
    _IrregularVerbRef('do', 'did', 'done', 'làm', 'A-B-C'),
    _IrregularVerbRef('drink', 'drank', 'drunk', 'uống', 'A-B-C'),
    _IrregularVerbRef('drive', 'drove', 'driven', 'lái xe', 'A-B-C'),
    _IrregularVerbRef('eat', 'ate', 'eaten', 'ăn', 'A-B-C'),
    _IrregularVerbRef('fall', 'fell', 'fallen', 'ngã, rơi', 'A-B-C'),
    _IrregularVerbRef('fly', 'flew', 'flown', 'bay', 'A-B-C'),
    _IrregularVerbRef('forget', 'forgot', 'forgotten', 'quên', 'A-B-C'),
    _IrregularVerbRef('give', 'gave', 'given', 'cho, tặng', 'A-B-C'),
    _IrregularVerbRef('go', 'went', 'gone', 'đi', 'A-B-C'),
    _IrregularVerbRef('grow', 'grew', 'grown', 'lớn lên, trồng', 'A-B-C'),
    _IrregularVerbRef('know', 'knew', 'known', 'biết', 'A-B-C'),
    _IrregularVerbRef('see', 'saw', 'seen', 'nhìn thấy', 'A-B-C'),
    _IrregularVerbRef('show', 'showed', 'shown', 'cho xem', 'A-B-C'),
    _IrregularVerbRef('speak', 'spoke', 'spoken', 'nói (ngôn ngữ)', 'A-B-C'),
    _IrregularVerbRef('swim', 'swam', 'swum', 'bơi', 'A-B-C'),
    _IrregularVerbRef('take', 'took', 'taken', 'lấy, mang, tốn', 'A-B-C'),
    _IrregularVerbRef('wear', 'wore', 'worn', 'mặc, đeo', 'A-B-C'),
    _IrregularVerbRef('write', 'wrote', 'written', 'viết', 'A-B-C'),
  ];

  Future<void> _openLessonById(String lessonId) async {
    final lesson = await widget.grammarRepo.getLessonById(lessonId);
    if (lesson == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarDetailScreen(
          lesson: lesson,
          grammarRepo: widget.grammarRepo,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sổ tay tra cứu ngữ pháp'),
          bottom: const TabBar(
            tabs: [
              Tab(text: '12 Thì'),
              Tab(text: 'Bất quy tắc'),
              Tab(text: 'Đặt câu'),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              _buildTensesTab(context),
              _buildIrregularVerbsTab(context),
              _buildSentenceGuideTab(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTensesTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final groups = [
      'Hiện tại (Present)',
      'Quá khứ (Past)',
      'Tương lai (Future)',
    ];

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ResponsiveContainer(
          maxWidth: 860,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final group in groups) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 8),
                  child: Text(
                    group,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
                for (final t in _tenses.where((e) => e.group == group))
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${t.viName} (${t.name})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => _openLessonById(t.lessonId),
                                child: const Text('Học bài →'),
                              ),
                            ],
                          ),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withValues(
                                alpha: 0.08,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              t.formula,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TenseTimelineWidget(
                            timelineKey: t.timelineKey,
                            compact: true,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Dấu hiệu: ${t.signals}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'VD: ${t.example}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              SpeakButton(text: t.example, iconSize: 18),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIrregularVerbsTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final q = _verbQuery.trim().toLowerCase();
    final filtered = _irregularVerbs.where((v) {
      if (_verbGroup != 'ALL' && v.group != _verbGroup) return false;
      if (q.isEmpty) return true;
      return v.v1.contains(q) ||
          v.v2.contains(q) ||
          v.v3.contains(q) ||
          v.vi.toLowerCase().contains(q);
    }).toList();

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ResponsiveContainer(
          maxWidth: 860,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                onChanged: (v) => setState(() => _verbQuery = v),
                decoration: const InputDecoration(
                  hintText: 'Tìm động từ (vd: go, went, viết...)',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final g in ['ALL', 'A-A-A', 'A-B-B', 'A-B-C', 'A-B-A'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(g == 'ALL' ? 'Tất cả (${_irregularVerbs.length})' : 'Nhóm $g'),
                          selected: _verbGroup == g,
                          onSelected: (_) => setState(() => _verbGroup = g),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              for (final v in filtered)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(
                      '${v.v1}  →  ${v.v2}  →  ${v.v3}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                      ),
                    ),
                    subtitle: Text(
                      '${v.vi}  ·  Nhóm ${v.group}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    trailing: SpeakButton(
                      text: '${v.v1}, ${v.v2}, ${v.v3}',
                      iconSize: 20,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSentenceGuideTab(BuildContext context) {
    Widget card(String title, List<String> bullets) {
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(height: 8),
              for (final b in bullets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• $b', style: const TextStyle(height: 1.45)),
                ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ResponsiveContainer(
          maxWidth: 860,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              card('1. Trật tự câu khẳng định chuẩn (S – V – O)', [
                'Chủ ngữ (S) + Động từ (V) + Tân ngữ (O) + Cách thức + Nơi chốn + Thời gian.',
                'VD: She reads English books quietly at home every evening.',
                'Tính từ LUÔN đứng trước danh từ: a small blue house (không viết a house small).',
              ]),
              card('2. Đặt câu Phủ định (-) & Câu hỏi (?)', [
                'Với To be (am/is/are/was/were): thêm "not" sau To be; đảo To be lên đầu để hỏi.',
                'Với động từ thường: mượn trợ động từ do/does (hiện tại) hoặc did (quá khứ), động từ chính QUAY VỀ NGUYÊN MẪU.',
                'Câu hỏi Wh-: Từ để hỏi (What/Where/When/Why/How) + Trợ động từ + S + V-inf?',
              ]),
              card('3. Vị trí trạng từ tần suất (always, usually, often, never)', [
                'Đứng TRƯỚC động từ thường: I usually wake up at 6 a.m.',
                'Đứng SAU động từ To be: He is never late for work.',
                'Đứng GIỮA trợ động từ và động từ chính: She has already finished.',
              ]),
              card('4. Quy tắc biến đổi đuôi động từ nhanh', [
                'Thêm -es sau -o, -s, -sh, -ch, -x, -z (goes, watches, fixes).',
                'Phụ âm + y → đổi y thành i + -es / -ed (studies, studied); giữ y khi thêm -ing (studying).',
                'Tận cùng -e câm → bỏ e trước -ing (make → making, write → writing).',
                '1 âm tiết CVC (phụ âm-nguyên âm-phụ âm) → gấp đôi phụ âm cuối (run → running, stop → stopped).',
              ]),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ],
    );
  }
}
