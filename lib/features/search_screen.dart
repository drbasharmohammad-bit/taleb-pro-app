import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/html_text.dart';
import '../design_system/theme.dart';
import '../design_system/widgets.dart';

const int _maxResults = 100;
const int _maxRecents = 8;

/// تطبيع عربي للبحث: إزالة التشكيل والتطويل وتوحيد صور الحروف.
String normalizeArabic(String input) {
  var s = input.toLowerCase();
  // تشكيل وحركات وعلامات قرآنية وتطويل.
  s = s.replaceAll(RegExp(r'[\u064B-\u0652\u0670\u0640\u06D6-\u06ED]'), '');
  s = s
      .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}

class _IndexedQuestion {
  const _IndexedQuestion(this.question, this.haystack);
  final QuestionItem question;
  final String haystack;
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;

  String _query = '';
  String? _subjectFilter;
  bool _sessionsOnly = false;
  QuestionStyle? _styleFilter;

  List<String> _recents = const [];
  Branch? _recentsBranch;

  BranchData? _indexedData;
  List<_IndexedQuestion> _index = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _ensureIndex(BranchData data) {
    if (identical(_indexedData, data)) return;
    _indexedData = data;
    _index = [
      for (final q in data.allQuestions)
        _IndexedQuestion(
          q,
          normalizeArabic(
            '${plainText(q.titleHtml)} ${q.subjectName} '
            '${q.path.join(' ')} ${q.examSessions.join(' ')}',
          ),
        ),
    ];
  }

  Future<void> _loadRecents(Branch branch) async {
    _recentsBranch = branch;
    try {
      final raw = await ref
          .read(userStoreProvider)
          .getSetting('recent_searches_${branch.id}');
      if (!mounted || _recentsBranch != branch) return;
      var list = <String>[];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          list = decoded.map((e) => '$e').where((e) => e.isNotEmpty).toList();
        }
      }
      setState(() => _recents = list);
    } catch (_) {
      // عمليات البحث الحديثة تحسين اختياري؛ فشل قراءتها لا يعطّل البحث.
      if (mounted) setState(() => _recents = const []);
    }
  }

  Future<void> _saveRecent(Branch branch, String term) async {
    final t = term.trim();
    if (t.isEmpty) return;
    final next = <String>[
      t,
      ..._recents.where((e) => normalizeArabic(e) != normalizeArabic(t)),
    ].take(_maxRecents).toList();
    setState(() => _recents = next);
    try {
      await ref
          .read(userStoreProvider)
          .setSetting('recent_searches_${branch.id}', jsonEncode(next));
    } catch (_) {
      // تجاهل صامت: البحث نفسه يعمل بلا حفظ الحديث.
    }
  }

  Future<void> _clearRecents(Branch branch) async {
    setState(() => _recents = const []);
    try {
      await ref
          .read(userStoreProvider)
          .setSetting('recent_searches_${branch.id}', '[]');
    } catch (_) {}
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  void _applyTerm(String term) {
    _debounce?.cancel();
    _controller.text = term;
    _controller.selection =
        TextSelection.collapsed(offset: _controller.text.length);
    setState(() => _query = term.trim());
  }

  void _clearFilters() {
    setState(() {
      _subjectFilter = null;
      _sessionsOnly = false;
      _styleFilter = null;
    });
  }

  bool get _hasFilters =>
      _subjectFilter != null || _sessionsOnly || _styleFilter != null;

  @override
  Widget build(BuildContext context) {
    final branch = ref.watch(selectedBranchProvider);
    final dataAsync = ref.watch(branchDataProvider(branch));

    if (_recentsBranch != branch) {
      // تحميل حديث الفرع الحالي دون تعطيل البناء.
      Future.microtask(() => _loadRecents(branch));
    }

    return Scaffold(
      appBar: AppBar(title: Text('بحث — ${branch.title}')),
      body: dataAsync.when(
        loading: () => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 14),
              Text('جارٍ تجهيز فهرس البحث…'),
            ],
          ),
        ),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline,
                    size: 52, color: Theme.of(context).colorScheme.error),
                const SizedBox(height: 14),
                Text('تعذّر تحميل محتوى الفرع للبحث.\n$e',
                    textAlign: TextAlign.center),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () =>
                      ref.invalidate(branchDataProvider(branch)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
        data: (data) => _buildBody(context, branch, data),
      ),
    );
  }

  Widget _buildBody(BuildContext context, Branch branch, BranchData data) {
    _ensureIndex(data);
    final theme = Theme.of(context);
    final subjects = data.subjects.map((s) => s.name).toList();

    // تطبيق البحث والفلاتر.
    final tokens = normalizeArabic(_query)
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toList();
    final hasQuery = tokens.isNotEmpty;
    final matches = <QuestionItem>[];
    var totalMatches = 0;
    if (hasQuery) {
      for (final item in _index) {
        final q = item.question;
        if (_subjectFilter != null && q.subjectName != _subjectFilter) {
          continue;
        }
        if (_sessionsOnly && q.examSessions.isEmpty) continue;
        if (_styleFilter != null && q.style != _styleFilter) continue;
        var ok = true;
        for (final t in tokens) {
          if (!item.haystack.contains(t)) {
            ok = false;
            break;
          }
        }
        if (!ok) continue;
        totalMatches++;
        if (matches.length < _maxResults) matches.add(q);
      }
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: SearchField(
                controller: _controller,
                autofocus: true,
                hint: 'ابحث في أسئلة ${branch.title}…',
                onChanged: _onQueryChanged,
                onSubmitted: (v) {
                  _debounce?.cancel();
                  setState(() => _query = v.trim());
                  _saveRecent(branch, v);
                },
              ),
            ),
            _buildFilters(context, subjects),
            const Divider(height: 1),
            Expanded(
              child: !hasQuery
                  ? _buildIdle(context, branch, data)
                  : matches.isEmpty
                      ? _buildNoResults(context)
                      : _buildResults(
                          context, branch, matches, totalMatches),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters(BuildContext context, List<String> subjects) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  value: _subjectFilter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'المادة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('كل المواد'),
                    ),
                    for (final s in subjects)
                      DropdownMenuItem<String?>(
                        value: s,
                        child: Text(s, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _subjectFilter = v),
                ),
              ),
              const SizedBox(width: 10),
              FilterChip(
                label: const Text('دورات فقط'),
                avatar: const Icon(Icons.school_outlined, size: 18),
                selected: _sessionsOnly,
                onSelected: (v) => setState(() => _sessionsOnly = v),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('كل الأنماط'),
                  selected: _styleFilter == null,
                  onSelected: (_) => setState(() => _styleFilter = null),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('اختر الصحيحة'),
                  selected: _styleFilter == QuestionStyle.chooseCorrect,
                  onSelected: (_) => setState(
                      () => _styleFilter = QuestionStyle.chooseCorrect),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('اختر الخاطئة'),
                  selected: _styleFilter == QuestionStyle.chooseIncorrect,
                  onSelected: (_) => setState(
                      () => _styleFilter = QuestionStyle.chooseIncorrect),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('كشف الإجابة'),
                  selected: _styleFilter == QuestionStyle.reveal,
                  onSelected: (_) =>
                      setState(() => _styleFilter = QuestionStyle.reveal),
                ),
                if (_hasFilters) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _clearFilters,
                    icon: const Icon(Icons.filter_alt_off_outlined),
                    label: const Text('إزالة الفلاتر'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIdle(BuildContext context, Branch branch, BranchData data) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.manage_search,
                    color: theme.colorScheme.onSecondaryContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'تبحث في ${data.totalQuestions} سؤالًا من ${branch.title} '
                    'محليًا بلا إنترنت. البحث يتجاهل التشكيل ويوحّد أ/إ/آ وة/ه وي/ى، '
                    'ويعرض أول $_maxResults نتيجة كحد أقصى.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_recents.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text('عمليات بحث حديثة',
                    style: theme.textTheme.titleMedium),
              ),
              TextButton.icon(
                onPressed: () => _clearRecents(branch),
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('مسح الكل'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final term in _recents)
                ActionChip(
                  avatar: const Icon(Icons.history, size: 18),
                  label: Text(term),
                  onPressed: () => _applyTerm(term),
                ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 24),
          Icon(Icons.search,
              size: 52, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            'اكتب كلمة من السؤال أو اسم الدرس للبدء.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNoResults(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off,
                size: 56, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 14),
            Text('لا نتائج لـ«$_query»', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'جرّب كلمات أقل أو صياغة أخرى من نص السؤال'
              '${_hasFilters ? '، أو أزل الفلاتر الحالية لأنها قد تحجب النتائج' : ''}.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_hasFilters) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: const Text('إزالة الفلاتر'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResults(
    BuildContext context,
    Branch branch,
    List<QuestionItem> matches,
    int totalMatches,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Text(
            totalMatches > matches.length
                ? 'عرض أول ${matches.length} من $totalMatches نتيجة — ضيّق البحث أو الفلاتر لرؤية الباقي.'
                : '$totalMatches نتيجة',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            itemCount: matches.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final q = matches[i];
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    _saveRecent(branch, _query);
                    context.push(
                      '/question/${q.branch.id}/${q.categoryId}/${q.questionId}',
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HtmlText(
                          html: q.titleHtml,
                          style: theme.textTheme.bodyLarge,
                          maxLines: 2,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Chip(
                              avatar: CircleAvatar(
                                backgroundColor: subjectColor(q.subjectName, brightness: Theme.of(context).brightness),
                                radius: 6,
                              ),
                              label: Text(q.subjectName),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (q.path.isNotEmpty)
                              Chip(
                                avatar:
                                    const Icon(Icons.route_outlined, size: 16),
                                label: Text(q.path.join(' › ')),
                                visualDensity: VisualDensity.compact,
                              ),
                            if (q.examSessions.isNotEmpty)
                              Chip(
                                avatar: const Icon(Icons.school_outlined,
                                    size: 16),
                                label:
                                    Text('دورة: ${q.examSessions.join('، ')}'),
                                visualDensity: VisualDensity.compact,
                              ),
                            Chip(
                              label: Text(_styleLabel(q.style)),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _styleLabel(QuestionStyle style) => switch (style) {
        QuestionStyle.chooseCorrect => 'اختر الصحيحة',
        QuestionStyle.chooseIncorrect => 'اختر الخاطئة',
        QuestionStyle.reveal => 'كشف الإجابة',
        QuestionStyle.unknown => 'نمط غير محدد',
      };
}
