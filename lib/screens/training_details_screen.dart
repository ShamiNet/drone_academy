import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';
import 'package:drone_academy/widgets/preflight_checklist_dialog.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class TrainingDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> training;
  final String imageUrl;

  const TrainingDetailsScreen({
    super.key,
    required this.training,
    required this.imageUrl,
  });

  @override
  State<TrainingDetailsScreen> createState() => _TrainingDetailsScreenState();
}

class _TrainingDetailsScreenState extends State<TrainingDetailsScreen> {
  final ApiService _apiService = ApiService();
  int _progressVersion = 0;

  String? get _viewerId {
    return ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'];
  }

  Future<void> _launchURL(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not launch $url')));
      }
    }
  }

  Future<void> _onStepCompleted(bool isCompleted, String stepId) async {
    final userId = _viewerId;
    if (userId == null) return;

    final success = await _apiService.setStepProgress(
      userId,
      widget.training['id'],
      stepId,
      isCompleted,
    );

    if (!mounted) return;

    if (success) {
      setState(() {
        _progressVersion++;
      });
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تعذر تحديث حالة الخطوة، حاول مرة أخرى')),
    );
  }

  void _handleChecklistAction(BuildContext context, String trainingTitle) {
    PreflightChecklistDialog.show(
      context,
      trainingTitle: trainingTitle,
      onCompleted: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '✅ تم استيفاء قائمة الفحص المسبق بنجاح وتأكيد الجاهزية.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      },
    );
  }

  void _openLessonSpeedQuiz(BuildContext context) {
    if (!AppPermissions.has(AppPermissions.viewTerminology)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ليس لديك صلاحية دخول قاموس المصطلحات وتحدي السرعة'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    Navigator.pushNamed(context, '/terminology');
  }

  Widget _buildTacticalActions(BuildContext context, String trainingTitle) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFFF9800).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.shield_outlined, color: Color(0xFFFF9800), size: 18),
              SizedBox(width: 8),
              Text(
                'إجراءات الجاهزية والتقييم السريع',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF9800),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const Text(
                    'فحص ما قبل الطيران',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  onPressed: () =>
                      _handleChecklistAction(context, trainingTitle),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF9800),
                  side: const BorderSide(color: Color(0xFFFF9800)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.flash_on_rounded, size: 18),
                label: const Text(
                  'تحدي السرعة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                onPressed: () => _openLessonSpeedQuiz(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final String title = widget.training['title'] ?? 'No Title';
    final String description =
        widget.training['description'] ?? 'No Description';
    final userId = _viewerId;

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          title: Text(title, style: const TextStyle(color: Colors.white)),
          backgroundColor: const Color(0xFF1E2230),
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: ListView(
          children: [
            Hero(
              tag: 'training_image_${widget.training['id']}',
              child: (widget.imageUrl.isNotEmpty)
                  ? CachedNetworkImage(
                      imageUrl: widget.imageUrl,
                      height: 230,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => const SizedBox(
                        height: 230,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: Color(0xFFFF9800),
                          ),
                        ),
                      ),
                      errorWidget: (context, url, error) =>
                          Image.asset('assets/images/drone_training_1.jpg'),
                    )
                  : Image.asset(
                      'assets/images/drone_training_1.jpg',
                      height: 230,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                description,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 15,
                  height: 1.6,
                ),
              ),
            ),
            _buildTacticalActions(context, title),
            const Divider(height: 28, color: Colors.white12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Text(
                l10n.trainingSteps,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 8),
            FutureBuilder<List<dynamic>>(
              future: _apiService.getTrainingSteps(widget.training['id']),
              builder: (context, stepsSnapshot) {
                if (stepsSnapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: CircularProgressIndicator(
                        color: Color(0xFFFF9800),
                      ),
                    ),
                  );
                }
                final steps = stepsSnapshot.data ?? [];
                if (steps.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      l10n.noStepsAdded,
                      style: const TextStyle(color: Colors.white54),
                    ),
                  );
                }

                return StreamBuilder<List<dynamic>>(
                  key: ValueKey(
                    '${widget.training['id']}_$userId$_progressVersion',
                  ),
                  stream: (userId != null)
                      ? _apiService.streamStepProgress(
                          userId,
                          widget.training['id'],
                        )
                      : const Stream.empty(),
                  builder: (context, progressSnapshot) {
                    final completedStepIds = <String>{};
                    if (progressSnapshot.hasData) {
                      for (var doc in progressSnapshot.data!) {
                        completedStepIds.add(doc['stepId']);
                      }
                    }

                    return ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      itemCount: steps.length,
                      itemBuilder: (context, index) {
                        final step = steps[index];
                        final stepType = step['type'];
                        final stepTitle = step['title'];
                        final stepId = step['id'];

                        if (stepType == 'video') {
                          return Card(
                            color: const Color(0xFF1E2230),
                            margin: const EdgeInsets.only(bottom: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: ListTile(
                              leading: const Icon(
                                Icons.play_circle_fill_rounded,
                                color: Colors.redAccent,
                                size: 28,
                              ),
                              title: Text(
                                stepTitle,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing: const Icon(
                                Icons.open_in_new_rounded,
                                color: Colors.white38,
                                size: 18,
                              ),
                              onTap: () => _launchURL(step['videoUrl']),
                            ),
                          );
                        }

                        final isCompleted = completedStepIds.contains(stepId);
                        return Card(
                          color: const Color(0xFF1E2230),
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: isCompleted
                                  ? Colors.green.withValues(alpha: 0.4)
                                  : Colors.transparent,
                            ),
                          ),
                          child: CheckboxListTile(
                            activeColor: const Color(0xFFFF9800),
                            checkColor: Colors.black,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              stepTitle,
                              style: TextStyle(
                                color: isCompleted
                                    ? Colors.white60
                                    : Colors.white,
                                decoration: isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                                decorationColor: const Color(0xFFFF9800),
                              ),
                            ),
                            value: isCompleted,
                            onChanged: (bool? value) {
                              if (value != null) {
                                _onStepCompleted(value, stepId);
                              }
                            },
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
