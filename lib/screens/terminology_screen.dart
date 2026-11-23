import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
// lib/screens/terminology_screen.dart

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';

class TerminologyScreen extends StatefulWidget {
  const TerminologyScreen({super.key});

  @override
  State<TerminologyScreen> createState() => _TerminologyScreenState();
}

class _TerminologyScreenState extends State<TerminologyScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();

  List<dynamic> _allTerms = [];
  List<dynamic> _filteredTerms = [];
  bool _isLoading = true;
  String _selectedCategory = 'all';
  String _searchQuery = '';

  // خيارات التصنيفات
  final Map<String, String> _categories = {
    'all': 'الكل (شامل)',
    'nav_errors': 'أخطاء الملاحة والـ GPS',
    'power_errors': 'أعطال البطارية والطاقة',
    'camera_errors': 'مشاكل الكاميرا والجمبل',
    'transmission_errors': 'أعطال الإرسال والتشويش',
    'weather_hazards': 'أخطار الطقس والرياح',
    'bomber_hardware_fails': 'أعطال الهيكل والمقنبل',
    'aerodynamics': 'ديناميكا وفيزياء الطيران',
    'avionics': 'العتاد والإلكترونيات',
    'communications': 'الاتصالات والترددات',
    'flight_modes': 'أوضاع الطيران',
    'tactics': 'الملاحة والطبوغرافيا',
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadTerms();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadTerms({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    try {
      final data = await _apiService.getTerminology(
        category: _selectedCategory,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _allTerms = data;
          _applyFilter();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyFilter() {
    setState(() {
      _filteredTerms = _allTerms.where((t) {
        final eng = (t['english'] ?? '').toString().toLowerCase();
        final ar = (t['arabic'] ?? '').toString().toLowerCase();
        final query = _searchQuery.toLowerCase().trim();
        return eng.contains(query) || ar.contains(query);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!AppPermissions.has(AppPermissions.viewTerminology)) {
      return ScrollAwareScaffold(
        child: Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          appBar: AppBar(
            title: const Text('عدم الوصول'),
            backgroundColor: const Color(0xFF1E293B),
          ),
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'ليس لديك صلاحية الدخول إلى قاموس المصطلحات وتحدي السرعة.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          title: Row(
            children: const [
              Icon(Icons.translate, color: Color(0xFFFF9800)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'قاموس المصطلحات والأوامر',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: [
            if (ApiService.currentUser?['role'] == 'owner') ...[
              IconButton(
                icon: const Icon(Icons.tune, color: Color(0xFFFF9800)),
                tooltip: 'إعدادات التحدي',
                onPressed: () =>
                    Navigator.pushNamed(context, '/owner_challenge_settings'),
              ),
              IconButton(
                icon: const Icon(
                  Icons.analytics_outlined,
                  color: Color(0xFFFF9800),
                ),
                tooltip: 'سجلات المتدربين',
                onPressed: () =>
                    Navigator.pushNamed(context, '/owner_challenge_reports'),
              ),
            ],
          ],
          backgroundColor: const Color(0xFF1E293B),
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFFFF9800),
            labelColor: const Color(0xFFFF9800),
            unselectedLabelColor: Colors.white60,
            tabs: const [
              Tab(icon: Icon(Icons.menu_book), text: 'القاموس المبوب'),
              Tab(icon: Icon(Icons.flip), text: 'البطاقات الذكية'),
              Tab(icon: Icon(Icons.flash_on), text: 'تحدي السرعة'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF9800)),
              )
            : TabBarView(
                controller: _tabController,
                children: [
                  _buildGlossaryView(),
                  _buildFlashcardsView(),
                  _buildQuizView(),
                ],
              ),
      ),
    );
  }

  // ==========================================================================
  // النمط 1: القاموس التكتيكي المبوب والبحث
  // ==========================================================================
  Widget _buildGlossaryView() {
    return Column(
      children: [
        // شريط البحث والتصنيف
        Container(
          padding: const EdgeInsets.all(12),
          color: const Color(0xFF1E293B),
          child: Column(
            children: [
              TextField(
                onChanged: (val) {
                  _searchQuery = val;
                  _applyFilter();
                },
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'ابحث بالإنجليزية أو العربية...',
                  hintStyle: const TextStyle(
                    color: Colors.white38,
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: Color(0xFFFF9800),
                  ),
                  filled: true,
                  fillColor: Colors.black26,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _categories.entries.map((e) {
                    final isSelected = _selectedCategory == e.key;
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(
                          e.value,
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: isSelected,
                        selectedColor: const Color(0xFFFF9800),
                        backgroundColor: const Color(0xFF0F172A),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.black : Colors.white70,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        onSelected: (sel) {
                          if (sel) {
                            setState(() => _selectedCategory = e.key);
                            _loadTerms();
                          }
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),

        // قائمة المصطلحات
        Expanded(
          child: _filteredTerms.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد مصطلحات مطابقة',
                    style: TextStyle(color: Colors.white54),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _loadTerms(forceRefresh: true),
                  color: const Color(0xFFFF9800),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _filteredTerms.length,
                    itemBuilder: (ctx, i) {
                      final item = _filteredTerms[i];
                      return Card(
                        color: const Color(0xFF1E2230),
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.05),
                          ),
                        ),
                        child: ExpansionTile(
                          iconColor: const Color(0xFFFF9800),
                          collapsedIconColor: Colors.white54,
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFFF9800,
                              ).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  color: Color(0xFFFF9800),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          title: Text(
                            item['english'] ?? '',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          subtitle: Text(
                            item['arabic'] ?? '',
                            style: const TextStyle(
                              color: Color(0xFFFF9800),
                              fontSize: 13,
                            ),
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.volume_up,
                                        size: 16,
                                        color: Colors.blueAccent,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'طريقة النطق: [ ${item['pronunciation'] ?? '-'} ]',
                                        style: const TextStyle(
                                          color: Colors.blueAccent,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    item['example'] ?? '',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  // ==========================================================================
  // النمط 2: البطاقات الذكية بقلب 3D (Flashcards)
  // ==========================================================================
  // استبدل _buildFlashcardsView بهذا الكود:
  Widget _buildFlashcardsView() {
    final listToDisplay = _filteredTerms.isNotEmpty
        ? _filteredTerms
        : _allTerms;
    if (listToDisplay.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد بطاقات متاحة حالياً',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }
    return PageView.builder(
      itemCount: listToDisplay.length,
      itemBuilder: (context, index) {
        return Center(
          child: _FlashcardWidget(
            term: listToDisplay[index],
            index: index,
            total: listToDisplay.length,
          ),
        );
      },
    );
  }

  // استبدل _buildQuizView بهذا الكود:
  Widget _buildQuizView() {
    final listToDisplay = _filteredTerms.isNotEmpty
        ? _filteredTerms
        : _allTerms;
    if (listToDisplay.length < 4) {
      return const Center(
        child: Text(
          'يجب توفر 4 مصطلحات على الأقل للبدء بالتحدي',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }
    return _QuizChallengeWidget(terms: listToDisplay);
  }

  // ==========================================================================
  // النمط 3: تحدي سرعة الاستجابة والاختبار التفاعلي (Speed Quiz)
  // ==========================================================================
  // Widget _buildQuizView() {
  //   if (_allTerms.length < 4) {
  //     return const Center(
  //       child: Text(
  //         'يجب توفر 4 مصطلحات على الأقل للبدء بالتحدي',
  //         style: TextStyle(color: Colors.white54),
  //       ),
  //     );
  //   }
  //   return _QuizChallengeWidget(terms: _allTerms);
  // }
}

// ----------------------------------------------------------------------------
// ودجت البطاقة الذكية التفاعلية القابلة للقلب (Flashcard)
// ----------------------------------------------------------------------------
class _FlashcardWidget extends StatefulWidget {
  final Map<String, dynamic> term;
  final int index;
  final int total;

  const _FlashcardWidget({
    required this.term,
    required this.index,
    required this.total,
  });

  @override
  State<_FlashcardWidget> createState() => _FlashcardWidgetState();
}

class _FlashcardWidgetState extends State<_FlashcardWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  bool _showFront = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _animation = Tween<double>(begin: 0, end: 1).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _flipCard() {
    if (_showFront) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
    setState(() => _showFront = !_showFront);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _flipCard,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          final angle = _animation.value * math.pi;
          final isUnder = (angle > math.pi / 2);

          return Transform(
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(angle),
            alignment: Alignment.center,
            child: Container(
              width: 320,
              height: 420,
              margin: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isUnder
                      ? const [Color(0xFF1565C0), Color(0xFF0D47A1)]
                      : const [Color(0xFF1E293B), Color(0xFF0F172A)],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isUnder ? Colors.blueAccent : const Color(0xFFFF9800),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        (isUnder ? Colors.blueAccent : const Color(0xFFFF9800))
                            .withValues(alpha: 0.2),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: isUnder
                  ? Transform(
                      transform: Matrix4.identity()..rotateY(math.pi),
                      alignment: Alignment.center,
                      child: _buildBack(),
                    )
                  : _buildFront(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFront() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Icon(Icons.touch_app, color: Colors.white30, size: 20),
              Text(
                '${widget.index + 1} / ${widget.total}',
                style: const TextStyle(color: Colors.white38, fontSize: 13),
              ),
            ],
          ),
          const Spacer(),
          const Icon(Icons.psychology, size: 60, color: Color(0xFFFF9800)),
          const SizedBox(height: 20),
          Text(
            widget.term['english'] ?? '',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '[ ${widget.term['pronunciation'] ?? ''} ]',
            style: const TextStyle(color: Colors.white54, fontSize: 14),
          ),
          const Spacer(),
          const Text(
            'اضغط لقلب البطاقة ومعرفة المعنى 🔄',
            style: TextStyle(color: Color(0xFFFF9800), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildBack() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'المعنى والاستخدام التكتيكي',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
          const Spacer(),
          Text(
            widget.term['arabic'] ?? '',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              widget.term['example'] ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          const Spacer(),
          const Text(
            'اضغط للعودة للمصطلح 🔄',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// ودجت اختبار السرعة التفاعلي (Speed Quiz Challenge)
// ----------------------------------------------------------------------------
// ----------------------------------------------------------------------------
// 🚀 المحرك التفاعلي المتقدم: ساحة تحدي السرعة ولوحة الصدارة الحية
// ----------------------------------------------------------------------------
class _QuizChallengeWidget extends StatefulWidget {
  final List<dynamic> terms;
  const _QuizChallengeWidget({required this.terms});

  @override
  State<_QuizChallengeWidget> createState() => _QuizChallengeWidgetState();
}

class _QuizChallengeWidgetState extends State<_QuizChallengeWidget>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  // إعدادات المسابقة (ديناميكية قابلة للتعديل من لوحة المالك)
  int _questionCount = 10;
  int _secondsPerQuestion = 15;
  String _targetCategory = 'all';
  bool _enableCombo = true;

  List<dynamic> _quizTerms = [];
  int _currentIndex = 0;
  int _score = 0;
  int _streak = 0; // سلسلة الإجابات الصحيحة المتتالية
  int _maxStreak = 0;
  int _correctCount = 0;
  int _wrongCount = 0;

  // إدارة الوقت
  Timer? _timer;
  int _remainingSeconds = 15;
  double _totalTimeTaken = 0;
  final List<double> _questionTimes = [];

  // بيانات السؤال اللحظي
  List<String> _options = [];
  String _correctAnswer = '';
  bool _isAnswered = false;
  bool _isSubmitting = false;
  String? _selectedOption;
  final List<Map<String, dynamic>> _wrongTermsDetails = [];

  // حالة العرض: loading, quiz, summary, leaderboard, disabled
  String _viewState = 'loading';
  List<dynamic> _leaderboard = [];

  @override
  void initState() {
    super.initState();
    _loadRemoteConfigAndStart();
  }

  Future<void> _loadRemoteConfigAndStart() async {
    setState(() => _viewState = 'loading');
    final cfg = await _apiService.fetchChallengeConfig();
    if (!mounted) return;

    if (cfg['isEnabled'] == false) {
      setState(() => _viewState = 'disabled');
      return;
    }

    _secondsPerQuestion = cfg['secondsPerQuestion'] ?? 15;
    _questionCount = cfg['questionCount'] ?? 10;
    _targetCategory = cfg['targetCategory'] ?? 'all';
    _enableCombo = cfg['enableCombo'] ?? true;

    // جلب بنك الأسئلة من السيرفر بناءً على تصنيف المالك إجبارياً
    List<dynamic> targetPool = [];
    try {
      if (_targetCategory == 'all') {
        // إذا كان شاملاً وكان المتدرب يقف على الكل نستخدم القائمة، وإلا نطلب الكل من السيرفر
        if (widget.terms.length >= _questionCount) {
          targetPool = widget.terms;
        } else {
          targetPool = await _apiService.fetchTerminology(category: 'all');
        }
      } else {
        // إجبار المتدرب على القسم المحدد من المالك حصراً
        targetPool = await _apiService.fetchTerminology(
          category: _targetCategory,
        );
      }
    } catch (_) {
      targetPool = widget.terms;
    }

    if (!mounted) return;

    if (targetPool.length < 4) {
      // محاولة أخيرة لجلب أي بنك مصطلحات متاح إذا كان القسم فارغاً جداً
      targetPool = widget.terms.isNotEmpty
          ? widget.terms
          : await _apiService.fetchTerminology(category: 'all');
    }

    _startNewSessionWithPool(targetPool);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startNewSession() {
    _loadRemoteConfigAndStart();
  }

  void _startNewSessionWithPool(List<dynamic> pool) {
    _timer?.cancel();

    final available = List<dynamic>.from(pool)..shuffle();
    _quizTerms = available.take(_questionCount).toList();

    _currentIndex = 0;
    _score = 0;
    _streak = 0;
    _maxStreak = 0;
    _correctCount = 0;
    _wrongCount = 0;
    _totalTimeTaken = 0;
    _questionTimes.clear();
    _wrongTermsDetails.clear();
    _viewState = 'quiz';

    _prepareQuestion();
  }

  void _prepareQuestion() {
    if (_currentIndex >= _quizTerms.length) {
      _finishChallenge();
      return;
    }

    final current = _quizTerms[_currentIndex];
    _correctAnswer = current['arabic'] ?? '';

    final others =
        widget.terms
            .where((t) => t['arabic'] != _correctAnswer)
            .map((t) => t['arabic'].toString())
            .toList()
          ..shuffle();

    _options = [_correctAnswer, ...others.take(3)]..shuffle();
    _isAnswered = false;
    _selectedOption = null;
    _remainingSeconds = _secondsPerQuestion;

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          if (_remainingSeconds > 0) {
            _remainingSeconds--;
          } else {
            _handleAnswerTimeout();
          }
        });
      }
    });
  }

  void _handleAnswerTimeout() {
    _timer?.cancel();
    _handleOptionSelect(null, isTimeout: true);
  }

  void _handleOptionSelect(String? option, {bool isTimeout = false}) {
    if (_isAnswered) return;
    _timer?.cancel();

    final timeSpent = (_secondsPerQuestion - _remainingSeconds).toDouble();
    _questionTimes.add(timeSpent);
    _totalTimeTaken += timeSpent;

    final currentTerm = _quizTerms[_currentIndex];
    final bool isCorrect = (option == _correctAnswer);

    setState(() {
      _isAnswered = true;
      _selectedOption = option;

      if (isCorrect) {
        _correctCount++;
        _streak++;
        if (_streak > _maxStreak) _maxStreak = _streak;

        // نقاط الأساس + مكافأة السرعة + مضاعف السلسلة
        final speedBonus = (_remainingSeconds * 10);
        final comboMultiplier = (_enableCombo && _streak >= 3) ? 1.5 : 1.0;
        _score += ((100 + speedBonus) * comboMultiplier).toInt();
      } else {
        _wrongCount++;
        _streak = 0;
        _wrongTermsDetails.add({
          'english': currentTerm['english'] ?? '',
          'correctArabic': _correctAnswer,
          'chosenOption': option ?? 'انتهى الوقت ولم يجب',
          'category': currentTerm['category'] ?? '',
        });
      }
    });

    Future.delayed(const Duration(milliseconds: 1300), () {
      if (mounted) {
        setState(() {
          _currentIndex++;
          _prepareQuestion();
        });
      }
    });
  }

  Future<void> _finishChallenge() async {
    _timer?.cancel();
    setState(() {
      _viewState = 'summary';
      _isSubmitting = true;
    });

    final accuracy = _quizTerms.isNotEmpty
        ? ((_correctCount / _quizTerms.length) * 100).round()
        : 0;
    final avgTime = _questionTimes.isNotEmpty
        ? (_totalTimeTaken / _questionTimes.length)
        : 0.0;

    final user = ApiService.currentUser;
    final challengePayload = {
      'traineeUid':
          user?['uid'] ??
          user?['id'] ??
          'trainee_${DateTime.now().millisecondsSinceEpoch}',
      'traineeName': user?['displayName'] ?? user?['email'] ?? 'متدرب ميداني',
      'division': user?['division'] ?? user?['affiliation'] ?? 'اللواء العام',
      'score': _score,
      'totalQuestions': _quizTerms.length,
      'correctAnswers': _correctCount,
      'wrongAnswers': _wrongCount,
      'accuracy': accuracy,
      'avgTimePerQuestionSeconds': double.parse(avgTime.toStringAsFixed(2)),
      'totalTimeSeconds': double.parse(_totalTimeTaken.toStringAsFixed(2)),
      'wrongTermsDetails': _wrongTermsDetails,
    };

    await _apiService.submitChallengeResult(challengePayload);

    if (mounted) {
      setState(() => _isSubmitting = false);
    }
  }

  Future<void> _loadLeaderboard() async {
    setState(() => _isSubmitting = true);
    final data = await _apiService.fetchChallengeLeaderboard();
    if (mounted) {
      setState(() {
        _leaderboard = data;
        _viewState = 'leaderboard';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isSubmitting) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFFF9800)),
      );
    }
    if (_viewState == 'loading') {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFFF9800)),
      );
    }
    if (_viewState == 'disabled') {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_clock, size: 64, color: Colors.white38),
            const SizedBox(height: 16),
            const Text(
              'التحدي السريع مغلق حالياً',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'تم إيقاف جولات التحدي مؤقتاً من قبل الإدارة',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF9800),
                foregroundColor: Colors.black,
              ),
              onPressed: _loadRemoteConfigAndStart,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }
    if (_viewState == 'leaderboard') {
      return _buildLeaderboardView();
    }
    if (_viewState == 'summary') {
      return _buildSummaryView();
    }
    return _buildQuizArena();
  }

  // ==========================================================================
  // 1. ساحة التحدي والمؤقت التفاعلي
  // ==========================================================================
  Widget _buildQuizArena() {
    if (_quizTerms.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد مصطلحات كافية لبدء التحدي',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    final current = _quizTerms[_currentIndex];

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          // شريط معلومات التقدم
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'السؤال ${_currentIndex + 1} / ${_quizTerms.length}',
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
              Row(
                children: [
                  const Icon(Icons.stars, color: Color(0xFFFF9800), size: 18),
                  const SizedBox(width: 4),
                  Text(
                    '$_score نقطة',
                    style: const TextStyle(
                      color: Color(0xFFFF9800),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),

          // مؤقت الثواني
          LinearProgressIndicator(
            value: _remainingSeconds / _secondsPerQuestion,
            backgroundColor: Colors.white10,
            valueColor: AlwaysStoppedAnimation(
              _remainingSeconds <= 3
                  ? Colors.redAccent
                  : const Color(0xFFFF9800),
            ),
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (_enableCombo && _streak >= 2)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange, width: 0.5),
                  ),
                  child: Text(
                    '🔥 Combo x$_streak (نقاط مضاعفة)',
                    style: const TextStyle(
                      color: Colors.orange,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              else
                const SizedBox(),
              Text(
                '⏱️ $_remainingSeconds ثوانٍ',
                style: TextStyle(
                  color: _remainingSeconds <= 3
                      ? Colors.redAccent
                      : Colors.white60,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const Spacer(),

          // بطاقة السؤال
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFFF9800).withValues(alpha: 0.4),
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF9800).withValues(alpha: 0.1),
                  blurRadius: 15,
                ),
              ],
            ),
            child: Column(
              children: [
                const Text(
                  'المصطلح أو البلاغ التكتيكي:',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Text(
                  current['english'] ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '[ ${current['pronunciation'] ?? ''} ]',
                  style: const TextStyle(
                    color: Color(0xFFFF9800),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),

          // خيارات الإجابة
          ..._options.map((option) {
            Color btnColor = const Color(0xFF1E2230);
            Color borderColor = Colors.white10;

            if (_isAnswered) {
              if (option == _correctAnswer) {
                btnColor = Colors.green.shade800;
                borderColor = Colors.greenAccent;
              } else if (option == _selectedOption) {
                btnColor = Colors.red.shade800;
                borderColor = Colors.redAccent;
              }
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: btnColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: borderColor),
                    ),
                  ),
                  onPressed: () => _handleOptionSelect(option),
                  child: Text(
                    option,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  // ==========================================================================
  // 2. بطاقة ملخص الأداء النهائي للجولة
  // ==========================================================================
  Widget _buildSummaryView() {
    final accuracy = _quizTerms.isNotEmpty
        ? ((_correctCount / _quizTerms.length) * 100).round()
        : 0;
    final avgTime = _questionTimes.isNotEmpty
        ? (_totalTimeTaken / _questionTimes.length).toStringAsFixed(1)
        : '0';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Icon(Icons.military_tech, color: Color(0xFFFF9800), size: 70),
          const SizedBox(height: 10),
          const Text(
            'اكتمل التحدي الميداني!',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$_score نقطة',
            style: const TextStyle(
              color: Color(0xFFFF9800),
              fontSize: 32,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),

          // شبكة الإحصائيات
          Row(
            children: [
              _buildStatTile(
                'الدقة',
                '$accuracy%',
                Colors.greenAccent,
                Icons.check_circle_outline,
              ),
              const SizedBox(width: 10),
              _buildStatTile(
                'متوسط السرعة',
                '$avgTime ث/س',
                Colors.blueAccent,
                Icons.speed,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildStatTile(
                'الإجابات الصحيحة',
                '$_correctCount',
                Colors.tealAccent,
                Icons.done_all,
              ),
              const SizedBox(width: 10),
              _buildStatTile(
                'أعلى سلسلة (Combo)',
                '$_maxStreak',
                Colors.orangeAccent,
                Icons.local_fire_department,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // قائمة الأخطاء للمراجعة
          if (_wrongTermsDetails.isNotEmpty) ...[
            const Align(
              alignment: Alignment.centerRight,
              child: Text(
                '⚠️ بنود تحتاج مراجعة وتثبيت:',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 8),
            ..._wrongTermsDetails.map(
              (w) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.close, color: Colors.redAccent, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w['english'] ?? '',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            'الصحيح: ${w['correctArabic']}',
                            style: const TextStyle(
                              color: Colors.greenAccent,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // أزرار التحكم
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF9800),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.replay),
                  label: const Text(
                    'تحدي جديد',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: _startNewSession,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFFF9800)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.leaderboard, color: Color(0xFFFF9800)),
                  label: const Text('لوحة الصدارة'),
                  onPressed: _loadLeaderboard,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatTile(
    String label,
    String value,
    Color color,
    IconData icon,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1E2230),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // 3. لوحة الصدارة الحية (Live Leaderboard)
  // ==========================================================================
  Widget _buildLeaderboardView() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: const Color(0xFF1E293B),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.emoji_events, color: Color(0xFFFF9800)),
                  SizedBox(width: 8),
                  Text(
                    'لوحة صدارة الأبطال الميدانيين',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white70),
                onPressed: () => setState(() => _viewState = 'summary'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _leaderboard.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد سجلات بعد',
                    style: TextStyle(color: Colors.white54),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _leaderboard.length,
                  itemBuilder: (ctx, i) {
                    final item = _leaderboard[i];
                    final rank = item['rank'] ?? (i + 1);

                    Color rankColor = Colors.white54;
                    if (rank == 1) rankColor = const Color(0xFFFFD700); // ذهبي
                    if (rank == 2) rankColor = const Color(0xFFC0C0C0); // فضي
                    if (rank == 3) {
                      rankColor = const Color(0xFFCD7F32); // برونزي
                    }

                    return Card(
                      color: const Color(0xFF1E2230),
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: (rank <= 3)
                              ? rankColor.withValues(alpha: 0.5)
                              : Colors.transparent,
                        ),
                      ),
                      child: ListTile(
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: rankColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              '#$rank',
                              style: TextStyle(
                                color: rankColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        title: Text(
                          item['traineeName'] ?? 'متدرب',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          '${item['division'] ?? 'اللواء'} • دقة ${item['accuracy']}% • سرعة ${item['avgTimePerQuestionSeconds']}ث',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                        trailing: Text(
                          '${item['score']} نقطة',
                          style: const TextStyle(
                            color: Color(0xFFFF9800),
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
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
}
