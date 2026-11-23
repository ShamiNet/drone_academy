import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../widgets/copyable_email.dart';
import '../widgets/safe_image_avatar.dart';
import 'package:animate_do/animate_do.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drone_academy/screens/profile_screen.dart';
import 'package:drone_academy/screens/trainee_profile_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/organization_mapping.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class UserDetailsScreen extends StatelessWidget {
  final Map<String, dynamic> userData;
  // متغير جديد للتحكم في عرض المعلومات الشخصية إجبارياً
  final bool forceInfoView;

  const UserDetailsScreen({
    super.key,
    required this.userData,
    this.forceInfoView = false, // القيمة الافتراضية
  });

  String _unitTypeLabel(dynamic unitType) {
    if (unitType == 'liwa') return 'ألوية';
    if (unitType == 'markazia') return 'مركزية';
    return 'غير محدد';
  }

  String _divisionLabel(Map<String, dynamic> user) {
    final division = normalizeOrganizationValue(user['division']);
    if (division.isNotEmpty) {
      return division;
    }
    return divisionFromAffiliation(user['affiliation']);
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ApiService.currentUser;
    final String myRole = (currentUser?['role'] ?? 'trainee')
        .toString()
        .toLowerCase();
    final bool amIAdmin = myRole == 'owner' || myRole == 'admin';

    final isMe =
        (currentUser?['uid'] == userData['uid']) ||
        (currentUser?['id'] == userData['id']);
    final bool canViewFullDetails = amIAdmin || isMe;

    final String name = userData['displayName'] ?? 'Unknown';
    final String email = userData['email'] ?? 'No Email';
    final String role = userData['role'] ?? 'trainee';
    final String? photoUrl = userData['photoUrl'];
    final String bio = userData['bio'] ?? 'لا توجد نبذة.';

    const bgColor = Color(0xFF111318);
    const cardColor = Color(0xFF1E2230);
    const primaryColor = Color(0xFFFF9800);
    const accentColor = Color(0xFF3F51B5);

    // [تعديل] الشرط هنا: نذهب لصفحة التدريب فقط إذا كان متدرباً ولم نطلب عرض المعلومات إجبارياً
    if (role == 'trainee' && !forceInfoView) {
      return TraineeProfileScreen(traineeData: userData);
    }

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgColor,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: forceInfoView
              ? const Text(
                  "الملف الشخصي",
                  style: TextStyle(color: Colors.white),
                )
              : null,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            if (amIAdmin || isMe)
              FadeInRight(
                child: Container(
                  margin: const EdgeInsets.only(right: 16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.edit, color: Colors.white),
                    tooltip: 'تعديل',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ProfileScreen(
                          setLocale: (l) {},
                          userData: userData,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              // 1. الهيدر والصورة
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 240,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [accentColor, bgColor],
                      ),
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(40),
                        bottomRight: Radius.circular(40),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -60,
                    child: FadeInDown(
                      duration: const Duration(milliseconds: 800),
                      child: GestureDetector(
                        onTap: (photoUrl != null && photoUrl.isNotEmpty)
                            ? () => _showFullscreenImage(context, photoUrl)
                            : null,
                        child: Hero(
                          tag:
                              'user_avatar_${userData['uid'] ?? userData['id']}', // Hero Animation
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: bgColor,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  blurRadius: 20,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: SafeImageAvatar(
                              radius: 70,
                              backgroundColor: cardColor,
                              image: (photoUrl != null && photoUrl.isNotEmpty)
                                  ? CachedNetworkImageProvider(photoUrl)
                                  : null,
                              placeholder: const Icon(
                                Icons.person,
                                size: 70,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 70),

              // 2. الاسم والرتبة
              FadeInUp(
                delay: const Duration(milliseconds: 200),
                child: Column(
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _getRoleColor(role).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _getRoleColor(role),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        role.toUpperCase(),
                        style: TextStyle(
                          color: _getRoleColor(role),
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    CopyableEmail(
                      email,
                      style: TextStyle(
                        color: Colors.grey.shade400,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),

              // 3. النبذة
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: FadeInUp(
                  delay: const Duration(milliseconds: 300),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.format_quote, color: Colors.grey),
                        const SizedBox(height: 8),
                        Text(
                          bio,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 30),

              // 4. التفاصيل الكاملة
              if (canViewFullDetails)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSectionTitle(
                        "المعلومات المهنية",
                        Icons.work,
                        primaryColor,
                      ),
                      _buildInfoCard([
                        _InfoItem(
                          "الرقم العسكري",
                          userData['militaryNumber']?.toString(),
                          Icons.badge,
                        ),
                        _InfoItem(
                          "اللقب",
                          userData['nickname']?.toString(),
                          Icons.star,
                        ),
                        _InfoItem(
                          "الاختصاص",
                          userData['specialization']?.toString(),
                          Icons.engineering,
                        ),
                        _InfoItem(
                          "الصفة",
                          userData['attribute']?.toString(),
                          Icons.label,
                        ),
                        _InfoItem(
                          "العمل",
                          userData['job']?.toString(),
                          Icons.business,
                        ),
                        _InfoItem(
                          "المجموعة",
                          userData['groupName']?.toString(),
                          Icons.group,
                        ),
                        // عرض الوحدة
                        _InfoItem(
                          "نوع الوحدة",
                          _unitTypeLabel(userData['unitType']),
                          Icons.flag,
                          onTap:
                              _unitTypeLabel(userData['unitType']) != 'غير محدد'
                              ? () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => _FilteredUsersScreen(
                                        title:
                                            'المستخدمون ضمن ${_unitTypeLabel(userData['unitType'])}',
                                        filterType: _UserFilterType.unitType,
                                        filterValue: userData['unitType']
                                            .toString(),
                                        filterLabel: _unitTypeLabel(
                                          userData['unitType'],
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              : null,
                        ),
                        _InfoItem(
                          "التبعية",
                          _divisionLabel(userData),
                          Icons.account_tree,
                          onTap: _divisionLabel(userData).isNotEmpty
                              ? () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => _FilteredUsersScreen(
                                        title:
                                            'المستخدمون ضمن ${_divisionLabel(userData)}',
                                        filterType: _UserFilterType.affiliation,
                                        filterValue: affiliationFromDivision(
                                          _divisionLabel(userData),
                                        ),
                                        filterLabel: _divisionLabel(userData),
                                      ),
                                    ),
                                  );
                                }
                              : null,
                        ),
                      ]),

                      const SizedBox(height: 24),
                      _buildSectionTitle(
                        "معلومات شخصية",
                        Icons.person,
                        Colors.greenAccent,
                      ),
                      _buildInfoCard([
                        _InfoItem(
                          "العمر",
                          userData['age']?.toString(),
                          Icons.cake,
                        ),
                        _InfoItem(
                          "البلد",
                          userData['country']?.toString(),
                          Icons.public,
                        ),
                        // عرض الحالة الاجتماعية
                        _InfoItem(
                          "الحالة الاجتماعية",
                          userData['maritalStatus'] == 'married'
                              ? 'متزوج'
                              : (userData['maritalStatus'] == 'single'
                                    ? 'أعزب'
                                    : 'غير محدد'),
                          Icons.family_restroom,
                        ),
                        _InfoItem(
                          "تاريخ الانضمام",
                          _formatDate(userData['createdAt']),
                          Icons.calendar_month,
                        ),
                      ]),

                      const SizedBox(height: 24),
                      _buildSectionTitle(
                        "التواصل",
                        Icons.contact_phone,
                        Colors.blueAccent,
                      ),
                      _buildInfoCard([
                        _InfoItem(
                          "الرقم السوري",
                          userData['phoneSyria']?.toString(),
                          Icons.phone,
                        ),
                        _InfoItem(
                          "واتس اب",
                          userData['whatsapp']?.toString(),
                          Icons.chat,
                        ),
                        _InfoItem(
                          "تلغرام",
                          userData['telegram']?.toString(),
                          Icons.send,
                        ),
                      ]),

                      const SizedBox(height: 24),
                      _buildSectionTitle(
                        "إضافي",
                        Icons.folder_special,
                        Colors.purpleAccent,
                      ),
                      _buildInfoCard([
                        _InfoItem(
                          "التزكية",
                          userData['recommendation']?.toString(),
                          Icons.thumb_up,
                        ),
                      ]),
                    ],
                  ),
                )
              else
                FadeInUp(
                  delay: const Duration(milliseconds: 400),
                  child: Container(
                    margin: const EdgeInsets.all(20),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Colors.grey.withValues(alpha: 0.3),
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_outline, color: Colors.grey),
                        SizedBox(width: 10),
                        Text(
                          "باقي المعلومات خاصة",
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  // ... (بقية الدوال: _getRoleColor, _buildSectionTitle, _buildInfoCard, _formatDate, _InfoItem كما هي في الكود السابق)
  Color _getRoleColor(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
        return const Color(0xFFFFD700);
      case 'admin':
        return const Color(0xFFFF5252);
      case 'trainer':
        return const Color(0xFF448AFF);
      default:
        return Colors.greenAccent;
    }
  }

  Widget _buildSectionTitle(String title, IconData icon, Color color) {
    return FadeInLeft(
      delay: const Duration(milliseconds: 400),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(List<_InfoItem> items) {
    return FadeInUp(
      delay: const Duration(milliseconds: 500),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1E2230),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: items.asMap().entries.map((entry) {
            final item = entry.value;
            if (item.value == null || item.value!.isEmpty) {
              return const SizedBox.shrink();
            }

            return Column(
              children: [
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(item.icon, color: Colors.white70, size: 20),
                  ),
                  title: Text(
                    item.label,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  subtitle: Text(
                    item.value!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  trailing: item.onTap != null
                      ? const Icon(
                          Icons.chevron_right,
                          color: Colors.white54,
                          size: 18,
                        )
                      : null,
                  onTap: item.onTap,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                ),
                if (entry.key != items.length - 1)
                  Divider(
                    color: Colors.white.withValues(alpha: 0.05),
                    height: 1,
                    indent: 60,
                    endIndent: 16,
                  ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  String _formatDate(Object? value) {
    final date = switch (value) {
      Timestamp timestamp => timestamp.toDate().toUtc(),
      DateTime date => date,
      String text => DateTime.tryParse(text.trim()),
      _ => null,
    };
    return date == null ? '' : DateFormat('yyyy/MM/dd').format(date);
  }

  static void _showFullscreenImage(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(8),
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Stack(
            children: [
              Container(
                color: Colors.black.withValues(alpha: 0.9),
                child: Center(
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    placeholder: (context, url) =>
                        const Center(child: CircularProgressIndicator()),
                    errorWidget: (context, url, error) => const Center(
                      child: Icon(Icons.error, color: Colors.white, size: 50),
                    ),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoItem {
  final String label;
  final String? value;
  final IconData icon;
  final VoidCallback? onTap;
  _InfoItem(this.label, this.value, this.icon, {this.onTap});
}

enum _UserFilterType { unitType, affiliation }

class _FilteredUsersScreen extends StatefulWidget {
  final String title;
  final _UserFilterType filterType;
  final String filterValue;
  final String filterLabel;

  const _FilteredUsersScreen({
    required this.title,
    required this.filterType,
    required this.filterValue,
    required this.filterLabel,
  });

  @override
  State<_FilteredUsersScreen> createState() => _FilteredUsersScreenState();
}

class _FilteredUsersScreenState extends State<_FilteredUsersScreen> {
  final ApiService _apiService = ApiService();
  late Future<List<dynamic>> _usersFuture;

  @override
  void initState() {
    super.initState();
    _usersFuture = _loadUsers();
  }

  Future<List<dynamic>> _loadUsers({bool forceRefresh = false}) async {
    final users = await _apiService.getUsers(forceRefresh: forceRefresh);
    final filtered = users.where((user) {
      if (widget.filterType == _UserFilterType.unitType) {
        return (user['unitType'] ?? '').toString() == widget.filterValue;
      }

      final affiliation = (user['affiliation'] ?? '').toString().isNotEmpty
          ? (user['affiliation'] ?? '').toString()
          : affiliationFromDivision(user['division']);
      return affiliation == widget.filterValue;
    }).toList();

    filtered.sort((a, b) {
      final aName = (a['displayName'] ?? '').toString().toLowerCase();
      final bName = (b['displayName'] ?? '').toString().toLowerCase();
      return aName.compareTo(bName);
    });
    return filtered;
  }

  Future<void> _onRefresh() async {
    setState(() {
      _usersFuture = _loadUsers(forceRefresh: true);
    });
    await _usersFuture;
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF111318),
        appBar: AppBar(
          backgroundColor: const Color(0xFF111318),
          title: Text(widget.title),
        ),
        body: FutureBuilder<List<dynamic>>(
          future: _usersFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final users = snapshot.data ?? [];
            if (users.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'لا يوجد مستخدمون ضمن ${widget.filterLabel}',
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: _onRefresh,
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: users.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final user = users[index] as Map<String, dynamic>;
                  final name = (user['displayName'] ?? 'Unknown').toString();
                  final email = (user['email'] ?? '').toString();

                  return Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E2230),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.grey.shade800,
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      title: Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: CopyableEmail(
                        email,
                        style: const TextStyle(color: Colors.white60),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
