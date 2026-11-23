import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:drone_academy/screens/quizzes/add_quiz_screen.dart';
import 'package:drone_academy/screens/quizzes/quiz_leaderboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';

// ✅ إعداد Cloudinary بالتفاصيل الخاصة بك

class AdminQuizzesScreen extends StatefulWidget {
  const AdminQuizzesScreen({super.key, this.apiService});
  final ApiService? apiService;
  @override
  State<AdminQuizzesScreen> createState() => _AdminQuizzesScreenState();
}

class _AdminQuizzesScreenState extends State<AdminQuizzesScreen> {
  ApiService get _apiService => widget.apiService ?? ApiService();
  bool _isLoading = true;
  List<dynamic> _quizzes = [];

  // ألوان الهوية التكتيكية الموحدة
  final Color bgDark = const Color(0xFF0F172A);
  final Color cardDark = const Color(0xFF1E293B);
  final Color accentColor = const Color(0xFF38BDF8);

  @override
  void initState() {
    super.initState();
    _loadQuizzes();
  }

  Future<void> _loadQuizzes() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final quizzes = await _apiService.fetchQuizzes();
      if (!mounted) return;
      setState(() {
        _quizzes = quizzes;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  void _confirmDelete(String id) {
    showDialog(
      context: context,
      builder: (context) => Theme(
        data: ThemeData.dark(),
        child: AlertDialog(
          backgroundColor: cardDark,
          title: const Text('تأكيد الحذف التكتيكي'),
          content: const Text(
            'سيتم تدمير بيانات المهمة نهائياً من السجلات. هل أنت متأكد؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              onPressed: () async {
                await _apiService.deleteQuiz(id);
                if (context.mounted) Navigator.pop(context);
                if (!mounted) return;
                _loadQuizzes();
              },
              child: const Text('تأكيد الحذف'),
            ),
          ],
        ),
      ),
    );
  }

  void _showPreview(Map<String, dynamic> q) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              q['title'] ?? 'معاينة الإحداثيات',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Divider(color: Colors.white10, height: 30),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                itemCount: (q['questions'] as List).length,
                itemBuilder: (context, index) {
                  final question = q['questions'][index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 15),
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: cardDark,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'سؤال ${index + 1}: ${question['questionText']}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        if (question['imageUrl'] != null &&
                            question['imageUrl'].isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                question['imageUrl'],
                                height: 120,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Center(
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgDark,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: bgDark,
          title: const Text(
            'منظومة الاختبارات',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: Icon(Icons.leaderboard_outlined, color: accentColor),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const QuizLeaderboardScreen(),
                ),
              ),
            ),
          ],
        ),
        body: _isLoading
            ? Center(child: CircularProgressIndicator(color: accentColor))
            : _quizzes.isEmpty
            ? const Center(
                child: Text(
                  'لا توجد مهمات نشطة حالياً',
                  style: TextStyle(color: Colors.white24),
                ),
              )
            : RefreshIndicator(
                onRefresh: _loadQuizzes,
                color: accentColor,
                child: ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: _quizzes.length,
                  itemBuilder: (context, index) =>
                      _buildQuizTile(_quizzes[index]),
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final result = await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddQuizScreen()),
            );
            if (result == true) _loadQuizzes();
          },
          backgroundColor: accentColor,
          icon: const Icon(Icons.add_task, color: Color(0xFF0F172A)),
          label: const Text(
            'إنشاء مهمة جديدة',
            style: TextStyle(
              color: Color(0xFF0F172A),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuizTile(Map<String, dynamic> q) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.assignment_outlined, color: accentColor),
        ),
        title: Text(
          q['title'] ?? '',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: Row(
            children: [
              _buildBadge('Lvl ${q['level']}', Colors.amber),
              const SizedBox(width: 8),
              _buildBadge(
                '${q['questions']?.length ?? 0} سؤال',
                Colors.blueGrey,
              ),
            ],
          ),
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, color: Colors.white38),
          color: cardDark,
          onSelected: (value) {
            if (value == 'edit') {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AddQuizScreen(quizToEdit: q)),
              ).then((_) => _loadQuizzes());
            } else if (value == 'delete') {
              _confirmDelete(q['id']);
            } else if (value == 'preview') {
              _showPreview(q);
            }
          },
          itemBuilder: (context) => [
            _buildPopupItem(
              'preview',
              Icons.visibility_outlined,
              'معاينة الخطوط',
            ),
            _buildPopupItem('edit', Icons.edit_outlined, 'تعديل المهمة'),
            const PopupMenuDivider(height: 1),
            _buildPopupItem(
              'delete',
              Icons.delete_outline,
              'إلغاء المهمة',
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildPopupItem(
    String value,
    IconData icon,
    String text, {
    bool isDestructive = false,
  }) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: isDestructive ? Colors.redAccent : Colors.white70,
          ),
          const SizedBox(width: 12),
          Text(
            text,
            style: TextStyle(
              color: isDestructive ? Colors.redAccent : Colors.white70,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
