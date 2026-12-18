import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/theme_component_ids.dart';
import '../../core/theme/theme_spec.dart';
import '../../core/localization/app_translation.dart';
import '../../data/models/rank_entry_model.dart';
import '../../data/repositories/rank_repository.dart';
import '../../shared/widgets/studicon_avatar.dart';
import '../../shared/widgets/screen_surface_box.dart';
import '../auth/auth_notifier.dart';
import '../settings/settings_notifier.dart';
import 'widgets/heatmap_grid.dart';
import 'widgets/study_calendar.dart';
import 'widgets/stats_summary_cards.dart';
import 'widgets/cumulative_and_quarter.dart';
import 'widgets/time_of_day_cards.dart';
import 'widgets/timeline_tab.dart';
import 'stats_derivations.dart';
import 'session_derivations.dart';

final rankRepositoryProvider = Provider<RankRepository>((ref) {
  return RankRepository();
});

class RanksScreen extends ConsumerStatefulWidget {
  const RanksScreen({super.key});

  @override
  ConsumerState<RanksScreen> createState() => _RanksScreenState();
}

/// Ranking scope: true = my category only, false = global/region
enum _RankScope { category, region }

/// Period shown by the per-subject series in the statistics tab.
enum _StatsRange { thisWeek, lastWeek, thisMonth, lastMonth }

class _RanksScreenState extends ConsumerState<RanksScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedPeriod = 'day';
  _RankScope _rankScope = _RankScope.category;
  int? _myRank;
  List<RankEntryModel> _ranks = [];
  Map<String, double> _subjectDistribution = {};
  _StatsRange _statsRange = _StatsRange.thisWeek;
  Map<String, Map<String, int>> _subjectDailyMs = {};
  bool _isLoadingSeries = true;
  DateTime _calendarMonth = DateTime.now();
  Map<String, int> _calendarStudyMs = {};

  /// Daily totals for the same range as the subject series, used by the
  /// comparisons, the maxima and the cumulative card.
  Map<String, int> _rangeDailyMs = {};
  bool _isLoadingDerived = true;
  DateTime? _recordStart;
  DateTime? _recordEnd;
  bool _isLoadingCalendar = true;
  int _calendarRequest = 0;
  Map<String, List<int>> _hourlyLogs = {};

  /// Sessions of the visible range, used by the time-of-day cards.
  List<StudySession> _sessions = [];
  bool _isLoadingTimeOfDay = true;
  bool _isLoadingRanks = true;

  /// True when the category board was empty and the region board is shown.
  bool _ranksFellBackToRegion = false;
  bool _isLoadingStats = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    final savedScope =
        ref.read(sharedPreferencesProvider)?.getString('rank_scope');
    _rankScope =
        savedScope == 'region' ? _RankScope.region : _RankScope.category;
    _loadRanks();
    _loadUserStats();
    _loadCalendarMonth();
    _loadHourlyMap();
    _loadSubjectSeries();
    _loadDerivedRange();
    _loadTimeOfDay();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRanks() async {
    setState(() => _isLoadingRanks = true);
    final repo = ref.read(rankRepositoryProvider);
    final user = ref.read(authStateProvider).user;

    // In category mode, filter by the user's category; in region mode use 0 (global).
    final effectiveCategoryId =
        _rankScope == _RankScope.category ? (user?.categoryId ?? 0) : 0;

    // Rank inside the country the user actually picked: the previous hardcoded
    // default showed a Brazilian board even for someone in another country.
    final countryId = ref.read(settingsNotifierProvider).selectedCountry.id;

    var ranks = await repo.fetchGlobalRanks(
      period: _selectedPeriod,
      categoryId: effectiveCategoryId,
      countryId: countryId,
    );
    var fellBackToRegion = false;
    // An empty category board used to leave the whole tab blank even though the
    // region has data — the oldest board was global, so that read as "rankings
    // disappeared". Show the region board and say so instead of showing nothing.
    if (ranks.isEmpty && effectiveCategoryId != 0) {
      final regionRanks = await repo.fetchGlobalRanks(
        period: _selectedPeriod,
        categoryId: 0,
        countryId: countryId,
      );
      if (regionRanks.isNotEmpty) {
        ranks = regionRanks;
        fellBackToRegion = true;
      }
    }

    final myRank = await repo.fetchMyCategoryRank(
      categoryId: effectiveCategoryId,
      countryId: countryId,
    );

    if (mounted) {
      setState(() {
        _ranks = ranks;
        _myRank = myRank;
        _ranksFellBackToRegion = fellBackToRegion;
        _isLoadingRanks = false;
      });
    }
  }

  /// Country and category the board was requested for, shown in the empty state
  /// so an empty result is identifiable instead of looking like a dead screen.
  String _rankScopeQueryLabel() {
    final country = ref.read(settingsNotifierProvider).selectedCountry;
    final parts = <String>[country.formattedName];
    if (_rankScope == _RankScope.category) {
      final category = ref.read(authStateProvider).user?.categoryName;
      if (category != null && category.isNotEmpty) parts.add(category);
    } else {
      parts.add('Region');
    }
    return parts.join(' · ');
  }

  Future<void> _loadUserStats() async {
    setState(() => _isLoadingStats = true);
    final user = ref.read(authStateProvider).user;
    if (user == null) {
      if (mounted) setState(() => _isLoadingStats = false);
      return;
    }

    final repo = ref.read(rankRepositoryProvider);
    final now = DateTime.now();
    final firstDayMonth = DateTime(now.year, now.month, 1);
    final lastDayMonth = DateTime(now.year, now.month + 1, 0);

    final startStr = DateFormat('yyyy-MM-dd').format(firstDayMonth);
    final endStr = DateFormat('yyyy-MM-dd').format(lastDayMonth);

    final data = await repo.fetchUserStats(
      userId: user.id,
      startDate: startStr,
      endDate: endStr,
    );

    final rawLogs = data['ls'];
    final subjectMap = <String, double>{};

    if (rawLogs is List) {
      for (final log in rawLogs) {
        if (log is Map<String, dynamic>) {
          final dtStr = log['dt'] as String? ?? '';
          final ms = (log['sm'] as int? ?? 0);
          final hours = ms / 3600000.0;
          if (dtStr.isEmpty) continue;

          // 'sb' lives on each session inside 'ls', never on the day object, so
          // reading it at day level collapsed the whole month into one 'Geral' slice.
          final sessions = log['ls'];
          var attributedToSubject = false;
          if (sessions is List) {
            for (final session in sessions) {
              if (session is! Map<String, dynamic>) continue;
              final subject = (session['sb'] as String? ?? '').trim();
              if (subject.isEmpty) continue;
              final sessionHours = (session['sm'] as int? ?? 0) / 3600000.0;
              subjectMap[subject] = (subjectMap[subject] ?? 0.0) + sessionHours;
              attributedToSubject = true;
            }
          }
          if (!attributedToSubject && hours > 0) {
            subjectMap['Geral'] = (subjectMap['Geral'] ?? 0.0) + hours;
          }
        }
      }
    }

    if (mounted) {
      setState(() {
        _subjectDistribution = subjectMap;
        _isLoadingStats = false;
      });
    }
  }

  Future<void> _loadCalendarMonth() async {
    final request = ++_calendarRequest;
    setState(() => _isLoadingCalendar = true);
    final user = ref.read(authStateProvider).user;
    if (user == null) {
      if (mounted) setState(() => _isLoadingCalendar = false);
      return;
    }
    final month = _calendarMonth;
    final firstQuarterMonth = ((month.month - 1) ~/ 3) * 3 + 1;
    final firstDay = DateTime(month.year, firstQuarterMonth, 1);
    final lastDay = DateTime(month.year, firstQuarterMonth + 3, 0);
    final repo = ref.read(rankRepositoryProvider);
    try {
      final byDay = await repo.fetchDailyStudyMs(
        userId: user.id,
        startDate: DateFormat('yyyy-MM-dd').format(firstDay),
        endDate: DateFormat('yyyy-MM-dd').format(lastDay),
      );
      if (mounted && request == _calendarRequest) {
        setState(() => _calendarStudyMs = byDay);
      }
    } catch (_) {
      // Keep the last confirmed map; loading must still terminate.
    } finally {
      if (mounted && request == _calendarRequest) {
        setState(() => _isLoadingCalendar = false);
      }
    }
  }

  /// Real 24h x 30d map: the previous widget was drawn from a hardcoded day.
  Future<void> _loadHourlyMap() async {
    final user = ref.read(authStateProvider).user;
    if (user == null) return;
    final repo = ref.read(rankRepositoryProvider);
    final now = DateTime.now();
    final byDay = await repo.fetchHourlyStudyMinutes(
      userId: user.id,
      startDate: DateFormat('yyyy-MM-dd')
          .format(now.subtract(const Duration(days: 29))),
      endDate: DateFormat('yyyy-MM-dd').format(now),
    );
    if (mounted) setState(() => _hourlyLogs = byDay);
  }

  /// Daily totals for comparisons, maxima and the cumulative card.
  ///
  /// Uses the same range as the subject series so every card on the tab talks
  /// about the same window.
  (DateTime, DateTime) _recordBounds() {
    final (start, end) = _statsRangeBounds();
    final isWeek = _statsRange == _StatsRange.thisWeek ||
        _statsRange == _StatsRange.lastWeek;
    final startWithPrevious = isWeek
        ? start.subtract(const Duration(days: 7))
        : DateTime(start.year, start.month - 1, 1);
    return (startWithPrevious, end);
  }

  Future<void> _loadDerivedRange() async {
    final user = ref.read(authStateProvider).user;
    if (user == null) {
      if (mounted) setState(() => _isLoadingDerived = false);
      return;
    }
    setState(() => _isLoadingDerived = true);
    final (recordStart, recordEnd) = _recordBounds();
    final now = DateTime.now();
    final comparisonStart = DateTime(now.year, now.month - 1, 1);
    final requestStart =
        recordStart.isBefore(comparisonStart) ? recordStart : comparisonStart;
    final requestEnd = recordEnd.isAfter(now) ? recordEnd : now;
    final repo = ref.read(rankRepositoryProvider);
    final byDay = await repo.fetchDailyStudyMs(
      userId: user.id,
      startDate: DateFormat('yyyy-MM-dd').format(requestStart),
      endDate: DateFormat('yyyy-MM-dd').format(requestEnd),
    );
    if (mounted) {
      setState(() {
        _rangeDailyMs = byDay;
        _recordStart = recordStart;
        _recordEnd = recordEnd;
        _isLoadingDerived = false;
      });
    }
  }

  /// Sessions of the visible range for the time-of-day cards.
  Future<void> _loadTimeOfDay() async {
    final user = ref.read(authStateProvider).user;
    if (user == null) {
      if (mounted) setState(() => _isLoadingTimeOfDay = false);
      return;
    }
    setState(() => _isLoadingTimeOfDay = true);
    final (start, end) = _statsRangeBounds();
    final repo = ref.read(rankRepositoryProvider);
    final sessions = await repo.fetchStudySessions(
      userId: user.id,
      startDate: DateFormat('yyyy-MM-dd').format(start),
      endDate: DateFormat('yyyy-MM-dd').format(end),
    );
    if (mounted) {
      setState(() {
        _sessions = sessions;
        _isLoadingTimeOfDay = false;
      });
    }
  }

  /// Per-subject series with period navigation, stacked per day.
  Widget _buildSubjectSeriesCard(BuildContext context, AppTranslation t) {
    final (start, end) = _statsRangeBounds();

    final days = <String>[];
    for (var day = DateTime(start.year, start.month, start.day);
        !day.isAfter(DateTime(end.year, end.month, end.day));
        day = day.add(const Duration(days: 1))) {
      days.add(DateFormat('yyyy-MM-dd').format(day));
    }

    final totals = <String, int>{};
    for (final day in days) {
      final buckets = _subjectDailyMs[day];
      if (buckets == null) continue;
      buckets.forEach((subject, ms) {
        totals[subject] = (totals[subject] ?? 0) + ms;
      });
    }

    final ranked = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    const maxSlices = 5;
    final top = ranked.take(maxSlices).map((entry) => entry.key).toList();
    final hasOthers = ranked.length > maxSlices;

    final palette = <Color>[
      context.appPrimary,
      AppColors.flame,
      AppColors.success,
      AppColors.warning,
      context.appAccent,
    ];
    final colorOf = <String, Color>{
      for (var i = 0; i < top.length; i++) top[i]: palette[i % palette.length],
    };
    const othersColor = AppColors.error;

    String labelOf(String key) => key == RankRepository.unknownSubjectKey
        ? t.tr('general', fallback: 'General')
        : key;

    var maxHours = 1.0;
    final groups = <BarChartGroupData>[];
    for (var i = 0; i < days.length; i++) {
      final buckets = _subjectDailyMs[days[i]] ?? const <String, int>{};
      final stack = <BarChartRodStackItem>[];
      var from = 0.0;

      for (final subject in top) {
        final hours = (buckets[subject] ?? 0) / 3600000.0;
        if (hours <= 0) continue;
        stack.add(BarChartRodStackItem(from, from + hours, colorOf[subject]!));
        from += hours;
      }
      if (hasOthers) {
        var others = 0.0;
        for (final entry in ranked.skip(maxSlices)) {
          others += (buckets[entry.key] ?? 0) / 3600000.0;
        }
        if (others > 0) {
          stack.add(BarChartRodStackItem(from, from + others, othersColor));
          from += others;
        }
      }
      if (from > maxHours) maxHours = from;

      groups.add(BarChartGroupData(
        x: i,
        barRods: [
          BarChartRodData(
            toY: from,
            width: days.length > 15 ? 7 : 20,
            rodStackItems: stack,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ));
    }

    final hasData = totals.isNotEmpty;
    final weekdayNames = [
      t.tr('day_mon_short', fallback: 'Seg'),
      t.tr('day_tue_short', fallback: 'Ter'),
      t.tr('day_wed_short', fallback: 'Qua'),
      t.tr('day_thu_short', fallback: 'Qui'),
      t.tr('day_fri_short', fallback: 'Sex'),
      t.tr('day_sat_short', fallback: 'Sáb'),
      t.tr('day_sun_short', fallback: 'Dom'),
    ];

    return Expanded(
      child: ScreenSurfaceBox(
        screenId: ThemeComponentIds.screenRanks,
        surfaceId: ThemeSurfaceIds.cards,
        fallbackColor: context.appCard,
        fallbackBorderColor: context.appBorder,
        borderRadius: 16,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.tr('analytics_stacked_bar_subject_name',
                  fallback: 'Study time by subject'),
              style: AppTextStyles.titleMedium
                  .copyWith(color: context.appTextPrimary),
            ),
            const SizedBox(height: 10),
            // Period navigation: any week or month, including the past ones.
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _StatsRange.values.map((range) {
                final selected = _statsRange == range;
                return ChoiceChip(
                  label: Text(
                    _statsRangeLabel(range, t),
                    style: TextStyle(
                      fontSize: 11,
                      color: selected
                          ? Theme.of(context).colorScheme.onPrimary
                          : context.appTextMuted,
                    ),
                  ),
                  selected: selected,
                  selectedColor: context.appPrimary,
                  backgroundColor: context.appCard,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    if (_statsRange == range) return;
                    setState(() => _statsRange = range);
                    _loadSubjectSeries();
                    _loadDerivedRange();
                    _loadTimeOfDay();
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _isLoadingSeries
                  ? const Center(child: CircularProgressIndicator())
                  : !hasData
                      ? Center(
                          child: Text(
                            t.tr('no_study_records',
                                fallback: 'Nenhum registro de estudo'),
                            style: TextStyle(color: context.appTextSecondary),
                          ),
                        )
                      : BarChart(
                          BarChartData(
                            alignment: BarChartAlignment.spaceAround,
                            maxY: maxHours * 1.2,
                            barTouchData: BarTouchData(enabled: false),
                            titlesData: FlTitlesData(
                              show: true,
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (value, meta) {
                                    final index = value.toInt();
                                    if (index < 0 || index >= days.length) {
                                      return const Text('');
                                    }
                                    final date = DateTime.parse(days[index]);
                                    if (days.length <= 7) {
                                      return Text(
                                        weekdayNames[(date.weekday - 1) % 7],
                                        style: TextStyle(
                                            color: context.appTextSecondary,
                                            fontSize: 12),
                                      );
                                    }
                                    // Only some day numbers, to stay readable.
                                    if (date.day % 5 != 0 &&
                                        index != days.length - 1 &&
                                        date.day != 1) {
                                      return const Text('');
                                    }
                                    return Text(
                                      '${date.day}',
                                      style: TextStyle(
                                          color: context.appTextSecondary,
                                          fontSize: 11),
                                    );
                                  },
                                ),
                              ),
                              leftTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false)),
                              topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false)),
                            ),
                            borderData: FlBorderData(show: false),
                            barGroups: groups,
                          ),
                        ),
            ),
            if (hasData && top.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  for (final subject in top)
                    _seriesLegendItem(
                        context, labelOf(subject), colorOf[subject]!),
                  if (hasOthers)
                    _seriesLegendItem(context,
                        t.tr('others', fallback: 'Others'), othersColor),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _seriesLegendItem(BuildContext context, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(color: context.appTextSecondary, fontSize: 11),
        ),
      ],
    );
  }

  /// Start and end dates of the period currently selected in the series.
  (DateTime, DateTime) _statsRangeBounds() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    switch (_statsRange) {
      case _StatsRange.thisWeek:
        return (monday, monday.add(const Duration(days: 6)));
      case _StatsRange.lastWeek:
        final last = monday.subtract(const Duration(days: 7));
        return (last, last.add(const Duration(days: 6)));
      case _StatsRange.thisMonth:
        return (
          DateTime(today.year, today.month, 1),
          DateTime(today.year, today.month + 1, 0)
        );
      case _StatsRange.lastMonth:
        return (
          DateTime(today.year, today.month - 1, 1),
          DateTime(today.year, today.month, 0)
        );
    }
  }

  String _statsRangeLabel(_StatsRange range, AppTranslation t) {
    switch (range) {
      case _StatsRange.thisWeek:
        return t.tr('analytics_stairs_info_this_week', fallback: 'This week');
      case _StatsRange.lastWeek:
        return t.tr('analytics_stairs_info_last_week', fallback: 'Last week');
      case _StatsRange.thisMonth:
        return t.tr('analytics_stairs_info_this_month', fallback: 'This month');
      case _StatsRange.lastMonth:
        return t.tr('analytics_stairs_info_last_month', fallback: 'Last month');
    }
  }

  Future<void> _loadSubjectSeries() async {
    final user = ref.read(authStateProvider).user;
    if (user == null) return;
    setState(() => _isLoadingSeries = true);

    final repo = ref.read(rankRepositoryProvider);
    final (start, end) = _statsRangeBounds();
    final byDay = await repo.fetchSubjectDailyMs(
      userId: user.id,
      startDate: DateFormat('yyyy-MM-dd').format(start),
      endDate: DateFormat('yyyy-MM-dd').format(end),
    );

    if (mounted) {
      setState(() {
        _subjectDailyMs = byDay;
        _isLoadingSeries = false;
      });
    }
  }

  String _formatMs(int ms) {
    final mins = ms ~/ 60000;
    final h = mins ~/ 60;
    final m = mins % 60;
    return '${h}h ${m}m';
  }

  Widget _buildPodiumItem({
    required RankEntryModel member,
    required String badgeImage,
    required double height,
    required Color color,
  }) {
    return SizedBox(
      width: 120,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Stack(
            alignment: Alignment.topRight,
            children: [
              StudiconAvatar(studiconId: member.studiconId, size: 70),
              Image.asset(badgeImage,
                  width: 28,
                  height: 28,
                  errorBuilder: (_, __, ___) => const Icon(Icons.emoji_events,
                      color: Colors.amber, size: 24)),
            ],
          ),
          const SizedBox(height: 8),
          Tooltip(
            message: member.userName,
            child: Text(
              member.userName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.appTextPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _formatMs(member.studyMs),
            style: TextStyle(
                color: color, fontWeight: FontWeight.w800, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Container(
            width: 100,
            height: height,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(12)),
              border: Border.all(color: color),
            ),
            child: Center(
              child: Text(
                '#${member.rank}',
                style: TextStyle(
                    color: color, fontSize: 24, fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = [
      context.appPrimary,
      AppColors.flame,
      AppColors.success,
      AppColors.warning,
      context.appAccent,
    ];

    final visibleSubjects =
        _subjectDistribution.entries.where((entry) => entry.value > 0).toList();
    double totalSubjectHours = visibleSubjects.fold(
      0.0,
      (total, entry) => total + entry.value,
    );
    if (totalSubjectHours == 0) totalSubjectHours = 1.0;

    int colorIdx = 0;
    final pieSections = visibleSubjects.map((e) {
      final percentage = (e.value / totalSubjectHours * 100).round();
      final color = colors[colorIdx % colors.length];
      colorIdx++;
      return PieChartSectionData(
        color: color,
        value: e.value,
        title: '$percentage%',
        radius: 60,
        titleStyle: TextStyle(
          color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
              ? Colors.white
              : Colors.black,
          fontWeight: FontWeight.bold,
        ),
      );
    }).toList();

    final t = ref.watch(appTranslationProvider);
    final palette = context.palette;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(t.tr('ranks', fallback: 'Rankings & Estatísticas'),
            style: AppTextStyles.titleLarge
                .copyWith(color: context.appTextPrimary)),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: palette.primary,
          labelColor: palette.textPrimary,
          unselectedLabelColor: palette.textSecondary,
          tabs: [
            Tab(text: t.tr('ranks', fallback: 'Rankings Globais')),
            Tab(text: t.tr('stats', fallback: 'Estatísticas & Mapa 24h')),
            Tab(text: t.tr('calendar', fallback: 'Calendário Mensal')),
            Tab(text: t.tr('timeline_title', fallback: 'Linha do tempo')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Global Rankings & Podium
          Column(
            children: [
              // Period Selector Bar & Scope Toggle
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                color: context.appSurface,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final controls = <Widget>[
                      ChoiceChip(
                        label: Text(t.tr('today', fallback: 'Hoje')),
                        selected: _selectedPeriod == 'day',
                        selectedColor: context.appPrimary,
                        backgroundColor: context.appCard,
                        labelStyle: TextStyle(
                            color: _selectedPeriod == 'day'
                                ? onPrimary
                                : context.appTextMuted),
                        onSelected: (_) {
                          setState(() => _selectedPeriod = 'day');
                          _loadRanks();
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(t.tr('this_week', fallback: 'Esta Semana')),
                        selected: _selectedPeriod == 'week',
                        selectedColor: context.appPrimary,
                        backgroundColor: context.appCard,
                        labelStyle: TextStyle(
                            color: _selectedPeriod == 'week'
                                ? onPrimary
                                : context.appTextMuted),
                        onSelected: (_) {
                          setState(() => _selectedPeriod = 'week');
                          _loadRanks();
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(t.tr('this_month', fallback: 'Este Mês')),
                        selected: _selectedPeriod == 'month',
                        selectedColor: context.appPrimary,
                        backgroundColor: context.appCard,
                        labelStyle: TextStyle(
                            color: _selectedPeriod == 'month'
                                ? onPrimary
                                : context.appTextMuted),
                        onSelected: (_) {
                          setState(() => _selectedPeriod = 'month');
                          _loadRanks();
                        },
                      ),
                      if (constraints.maxWidth >= 720)
                        const Spacer()
                      else
                        const SizedBox(width: 12),
                      _ScopeToggle(
                        scope: _rankScope,
                        categoryName:
                            ref.watch(authStateProvider).user?.categoryName ??
                                '',
                        onChanged: (scope) {
                          ref
                              .read(sharedPreferencesProvider)
                              ?.setString('rank_scope', scope.name);
                          setState(() => _rankScope = scope);
                          _loadRanks();
                        },
                      ),
                      const SizedBox(width: 12),
                      if (_myRank != null && _myRank! > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: context.appPrimary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: context.appPrimary),
                          ),
                          child: Text(
                            '${t.tr("my_position", fallback: "Minha Posição")}: #$_myRank',
                            style: TextStyle(
                              color: context.appPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                    ];
                    if (constraints.maxWidth < 720) {
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: controls,
                        ),
                      );
                    }
                    return Row(children: controls);
                  },
                ),
              ),
              if (_ranksFellBackToRegion)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: Text(
                    t.tr('ranks_empty_category_fallback',
                        fallback:
                            'Your category has no records in this period — showing your region board.'),
                    style: TextStyle(color: context.appTextMuted, fontSize: 12),
                  ),
                ),
              Expanded(
                child: _isLoadingRanks
                    ? const Center(child: CircularProgressIndicator())
                    : _ranks.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    t.tr('no_ranks',
                                        fallback:
                                            'No rankings available right now.'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: context.appTextSecondary),
                                  ),
                                  const SizedBox(height: 8),
                                  // Name the scope that was queried: without it an
                                  // empty board and a failed load look identical.
                                  Text(
                                    _rankScopeQueryLabel(),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: context.appTextMuted,
                                        fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.all(32),
                            children: [
                              if (_ranks.length >= 3)
                                SizedBox(
                                  height: 290,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      _buildPodiumItem(
                                        member: _ranks[1],
                                        badgeImage:
                                            'assets/images/ic_silver.png',
                                        height: 110,
                                        color: const Color(0xFFC0C0C0),
                                      ),
                                      const SizedBox(width: 24),
                                      _buildPodiumItem(
                                        member: _ranks[0],
                                        badgeImage: 'assets/images/ic_gold.png',
                                        height: 140,
                                        color: const Color(0xFFFFD700),
                                      ),
                                      const SizedBox(width: 24),
                                      _buildPodiumItem(
                                        member: _ranks[2],
                                        badgeImage:
                                            'assets/images/ic_bronze.png',
                                        height: 90,
                                        color: const Color(0xFFCD7F32),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 32),
                              Text(t.tr('ranking', fallback: 'Top Estudantes'),
                                  style: AppTextStyles.titleMedium
                                      .copyWith(color: context.appTextPrimary)),
                              const SizedBox(height: 12),
                              ..._ranks.skip(3).map((rank) {
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  color: context.appCard,
                                  child: ListTile(
                                    leading: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 32,
                                          child: Text(
                                            '#${rank.rank}',
                                            style: TextStyle(
                                              color: context.appTextMuted,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        StudiconAvatar(
                                          studiconId: rank.studiconId,
                                          size: 36,
                                        ),
                                      ],
                                    ),
                                    title: Text(
                                      rank.userName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: context.appTextPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(rank.categoryName,
                                        style: TextStyle(
                                            color: context.appTextSecondary,
                                            fontSize: 12)),
                                    trailing: Text(
                                      _formatMs(rank.studyMs),
                                      style: TextStyle(
                                        color: context.appPrimary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
              ),
            ],
          ),

          // Tab 2: Statistics & fl_chart Graphs
          _isLoadingStats
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 380,
                        child: Row(
                          children: [
                            // Per-subject series with period navigation
                            _buildSubjectSeriesCard(context, t),
                            const SizedBox(width: 24),

                            // Subject Distribution Pie Chart
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: context.appCard,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: context.appBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.tr('subject_distribution',
                                          fallback: 'Distribuição por Matéria'),
                                      style: AppTextStyles.titleMedium.copyWith(
                                          color: context.appTextPrimary),
                                    ),
                                    const SizedBox(height: 24),
                                    Expanded(
                                      child: pieSections.isEmpty
                                          ? Center(
                                              child: Text(
                                                t.tr('no_data',
                                                    fallback:
                                                        'Nenhum dado registrado esta semana.'),
                                                style: TextStyle(
                                                    color: context
                                                        .appTextSecondary),
                                              ),
                                            )
                                          : PieChart(
                                              PieChartData(
                                                sectionsSpace: 4,
                                                centerSpaceRadius: 50,
                                                sections: pieSections,
                                              ),
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Derived summaries: comparisons, records and cumulative.
                      if (_isLoadingDerived)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else ...[
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 900;
                            final cards = [
                              StatsComparisonCard(
                                comparisons: StatsDerivations.comparePeriods(
                                  _rangeDailyMs,
                                  now: DateTime.now(),
                                ),
                              ),
                              StatsMaximaCard(
                                maxima: StatsDerivations.maxima(
                                  _rangeDailyMs,
                                  start: _recordStart,
                                  end: _recordEnd,
                                ),
                              ),
                            ];
                            if (!wide) {
                              return Column(
                                children: [
                                  for (final card in cards) ...[
                                    card,
                                    const SizedBox(height: 24),
                                  ],
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: cards[0]),
                                const SizedBox(width: 24),
                                Expanded(child: cards[1]),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                        CumulativeSubjectCard(
                          series: StatsDerivations.cumulativeBySubject(
                            _subjectDailyMs,
                          ),
                        ),
                        const SizedBox(height: 24),
                        QuarterlyCalendar(
                          quarterDays: StatsDerivations.quarterDays(
                            _calendarStudyMs,
                            month: _calendarMonth,
                          ),
                          month: _calendarMonth,
                          isLoading: _isLoadingCalendar,
                          onMonthChanged: (month) {
                            setState(() => _calendarMonth = month);
                            _loadCalendarMonth();
                          },
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Time of day: average start/end, regularity and the
                      // start-against-end scatter.
                      if (_isLoadingTimeOfDay)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 900;
                            final avg = AvgTimesCard(
                              stats: TimeOfDayStats.fromSessions(_sessions),
                            );
                            final scatter = SessionScatterCard(
                              points: scatterPoints(_sessions),
                            );
                            if (!wide) {
                              return Column(
                                children: [
                                  avg,
                                  const SizedBox(height: 24),
                                  scatter,
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: avg),
                                const SizedBox(width: 24),
                                Expanded(child: scatter),
                              ],
                            );
                          },
                        ),
                      const SizedBox(height: 24),

                      // 24h Heatmap Component
                      ScreenSurfaceBox(
                        screenId: ThemeComponentIds.screenRanks,
                        surfaceId: ThemeSurfaceIds.cards,
                        fallbackColor: context.appCard,
                        fallbackBorderColor: context.appBorder,
                        borderRadius: 16,
                        padding: const EdgeInsets.all(24),
                        child: HeatmapGrid(hourlyLogs: _hourlyLogs),
                      ),
                    ],
                  ),
                ),

          // Tab 3: Monthly Study Calendar
          SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ScreenSurfaceBox(
              screenId: ThemeComponentIds.screenRanks,
              surfaceId: ThemeSurfaceIds.containers,
              fallbackColor: context.appSurface,
              fallbackBorderColor: context.appBorder,
              borderRadius: 16,
              padding: const EdgeInsets.all(24),
              child: StudyCalendar(
                dailyStudyTimeMs: _calendarStudyMs,
                month: _calendarMonth,
                isLoading: _isLoadingCalendar,
                onMonthChanged: (month) {
                  setState(() => _calendarMonth = month);
                  _loadCalendarMonth();
                },
              ),
            ),
          ),
          TimelineTab(
            repository: ref.watch(rankRepositoryProvider),
            userId: ref.watch(authStateProvider).user?.id ?? 0,
          ),
        ],
      ),
    );
  }
}

class _ScopeToggle extends ConsumerWidget {
  final _RankScope scope;
  final String categoryName;
  final ValueChanged<_RankScope> onChanged;

  const _ScopeToggle({
    required this.scope,
    required this.categoryName,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(appTranslationProvider);
    final catLabel = categoryName.trim().isNotEmpty
        ? categoryName.trim()
        : t.tr('my_category', fallback: 'Minha Categoria');

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.appCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.appBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildOption(
            context,
            isSelected: scope == _RankScope.category,
            icon: Icons.school_rounded,
            label: catLabel,
            onTap: () => onChanged(_RankScope.category),
          ),
          const SizedBox(width: 2),
          _buildOption(
            context,
            isSelected: scope == _RankScope.region,
            icon: Icons.public_rounded,
            label: t.tr('region_scope', fallback: 'Região'),
            onTap: () => onChanged(_RankScope.region),
          ),
        ],
      ),
    );
  }

  Widget _buildOption(
    BuildContext context, {
    required bool isSelected,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? context.appPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected
                  ? Theme.of(context).colorScheme.onPrimary
                  : context.appTextSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? Theme.of(context).colorScheme.onPrimary
                    : context.appTextSecondary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
