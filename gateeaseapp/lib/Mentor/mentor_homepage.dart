import 'package:gateeaseapp/Mentor/mentor_management.dart';
import 'dart:async';
import 'package:gateeaseapp/pass_approval.dart';
import 'package:gateeaseapp/private_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gateeaseapp/Mentor/pending_pass.dart';

import 'package:gateeaseapp/Mentor/group_pass.dart';
import 'package:gateeaseapp/Mentor/report.dart';
import 'package:gateeaseapp/login.dart';
import 'package:gateeaseapp/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gateeaseapp/theme/app_theme.dart';
import 'package:gateeaseapp/services/notification_service.dart';
import 'package:gateeaseapp/services/notification_api_service.dart';
import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import 'package:intl/intl.dart';

class MentorHomePage extends StatefulWidget {
  const MentorHomePage({super.key});

  @override
  State<MentorHomePage> createState() => _MentorHomePageState();
}

class _MentorHomePageState extends State<MentorHomePage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  String? expandedStatus;
  List<Map<String, String>> passes = [];
  Map<String, dynamic>? details;
  bool isAnalyticsLoading = true;
  Timer? _approvalTimer;
  StreamSubscription<String>? _deviceTokenSubscription;

  @override
  void initState() {
    super.initState();
    _loadAll().then((_) {
      if (mounted) _initializeNotifications();
    });
  }

  @override
  void dispose() {
    _approvalTimer?.cancel();
    _deviceTokenSubscription?.cancel();
    super.dispose();
  }

  Future<void> _initializeNotifications() async {
    try {
      if (!await NotificationService.enableMentorNotifications() || !mounted) {
        return;
      }
      String? token = await NotificationService.getFCMToken();
      if (token != null && lid != null) {
        String platform = Platform.isAndroid ? 'android' : 'ios';
        bool success = await NotificationApiService.registerDeviceToken(
          loginId: lid!,
          deviceToken: token,
          platform: platform,
        );
        if (success) debugPrint('✅ Push notifications enabled');
      }
      if (!mounted) return;
      _deviceTokenSubscription = NotificationService.listenToTokenRefresh((
        newToken,
      ) async {
        if (mounted && lid != null && usertype == 'mentor') {
          String platform = Platform.isAndroid ? 'android' : 'ios';
          await NotificationApiService.registerDeviceToken(
            loginId: lid!,
            deviceToken: newToken,
            platform: platform,
          );
        }
      });
    } catch (e) {
      debugPrint('❌ Notification error: $e');
    }
  }

  Future<void> _loadAll() async {
    setState(() => isAnalyticsLoading = true);
    await Future.wait([getDetails(), fetchAnalytics()]);
    if (!mounted) return;
    setState(() => isAnalyticsLoading = false);
  }

  Future<void> getDetails() async {
    try {
      if (lid == null) {
        final prefs = await SharedPreferences.getInstance();
        lid = prefs.getInt('lid');
      }
      if (lid == null) return;

      final response = await dio.get('$baseurl/Mentorinfo_api/$lid');
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() {
          if (response.data is List && (response.data as List).isNotEmpty) {
            details = response.data[0];
          } else if (response.data is Map) {
            details = response.data;
          }
        });
      }
    } catch (e) {
      debugPrint('Get Details Error: $e');
      if (mounted) {
        String errorMsg = 'Failed to load mentor profile';
        if (e is DioException) {
          final status = e.response?.statusCode;
          if (status == 403) {
            errorMsg = 'Session expired. Please re-login.';
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  String getStatus(Map<String, dynamic> pass) {
    final securityStatus = (pass['security_status'] ?? '')
        .toString()
        .toLowerCase();
    final mentorStatus = (pass['mentor_status'] ?? '').toString().toLowerCase();

    if (securityStatus == 'scanned') return 'Scanned';
    if (mentorStatus == 'rejected') return 'Rejected';
    if (mentorStatus == 'approved') return 'Approved';
    return 'Pending';
  }

  Future<void> logout(BuildContext context) async {
    await _deviceTokenSubscription?.cancel();
    await logoutSession(deviceToken: await NotificationService.getFCMToken());
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => LoginPage()),
      (route) => false,
    );
  }

  Future<void> fetchAnalytics() async {
    try {
      if (lid == null) {
        final prefs = await SharedPreferences.getInstance();
        lid = prefs.getInt('lid');
      }
      if (lid == null) return;

      final response = await dio.get('$baseurl/MentorPassAnalytics/$lid');
      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = response.data;
        if (data is! List) {
          throw const FormatException(
            'Mentor analytics response is not a list',
          );
        }
        passes = data
            .whereType<Map>()
            .where((pass) => !mentorApprovalExpired(pass))
            .map<Map<String, String>>((rawPass) {
              final pass = Map<String, dynamic>.from(rawPass);
              return {
                'status': getStatus(pass),
                'mentor_status': (pass['mentor_status'] ?? '').toString(),
                'approval_deadline': (pass['approval_deadline'] ?? '')
                    .toString(),
                'security_status': (pass['security_status'] ?? '').toString(),
                'name': (pass['name'] ?? 'Unknown student').toString(),
                'time': (pass['time'] ?? '').toString(),
                'reason': (pass['reason'] ?? '').toString(),
                'created_at': (pass['created_at'] ?? '').toString(),
                'is_group_pass': (pass['is_group_pass'] ?? false).toString(),
              };
            })
            .toList();
        _scheduleApprovalRefresh();
      }
    } catch (e) {
      debugPrint('Analytics Error: $e');
    }
  }

  void _scheduleApprovalRefresh() {
    _approvalTimer?.cancel();
    final delay = nextPassApprovalRefresh(passes);
    if (delay == null) return;
    _approvalTimer = Timer(delay, () async {
      if (!mounted) return;
      setState(() => passes.removeWhere(mentorApprovalExpired));
      _scheduleApprovalRefresh();
      await fetchAnalytics();
      if (mounted) setState(() {});
    });
  }

  List<Map<String, String>> _byStatus(String status) =>
      passes.where((p) => p['status'] == status).toList();

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: AppTheme.background,
        drawer: _buildDrawer(),
        body: SafeArea(
          top: false,
          child: isAnalyticsLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                )
              : RefreshIndicator(
                  color: AppTheme.primary,
                  onRefresh: _loadAll,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(child: _buildHeader()),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 34),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate([
                            _buildPendingRequests(),
                            const SizedBox(height: 22),
                            _sectionHeading(
                              'Mentor tools',
                              'Manage passes, students, and your profile',
                            ),
                            const SizedBox(height: 12),
                            _quickActions(),
                            const SizedBox(height: 25),
                            _sectionHeading(
                              'Pass activity',
                              'A summary of processed requests',
                            ),
                            const SizedBox(height: 11),
                            _analyticsSection(
                              'Approved',
                              AppTheme.success,
                              AppTheme.successLight,
                              Icons.verified_rounded,
                            ),
                            _analyticsSection(
                              'Scanned',
                              AppTheme.accent,
                              AppTheme.accentLight,
                              Icons.qr_code_scanner_rounded,
                            ),
                            _analyticsSection(
                              'Rejected',
                              AppTheme.error,
                              AppTheme.errorLight,
                              Icons.cancel_rounded,
                            ),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  List<Map<String, String>> _latestPendingPasses() {
    final pending = _byStatus('Pending').toList();
    pending.sort((a, b) {
      final dateA = DateTime.tryParse(a['created_at'] ?? '');
      final dateB = DateTime.tryParse(b['created_at'] ?? '');
      if (dateA == null && dateB == null) return 0;
      if (dateA == null) return 1;
      if (dateB == null) return -1;
      return dateB.compareTo(dateA);
    });
    return pending.take(5).toList();
  }

  Widget _quickActions() {
    const tools = [
      (
        label: 'Pending passes',
        icon: Icons.pending_actions_outlined,
        page: PendingPassPage(),
      ),
      (
        label: 'Approved passes',
        icon: Icons.fact_check_outlined,
        page: MentorApprovedPassesPage(),
      ),
      (
        label: 'Group passes',
        icon: Icons.groups_outlined,
        page: GroupPassPage(),
      ),
      (
        label: 'Manage students',
        icon: Icons.people_outline,
        page: ManageMentorStudentsPage(),
      ),
      (
        label: 'Pass reports',
        icon: Icons.assessment_outlined,
        page: ReportPage(),
      ),
      (
        label: 'Edit profile',
        icon: Icons.manage_accounts_outlined,
        page: MentorEditProfilePage(),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final columns = constraints.maxWidth >= 620
            ? 3
            : MediaQuery.textScalerOf(context).scale(14) > 21
            ? 1
            : 2;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final tool in tools)
              SizedBox(
                width: width,
                child: Material(
                  color: AppTheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: AppTheme.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openMentorPage(tool.page),
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryLight,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  tool.icon,
                                  color: AppTheme.primary,
                                  size: 20,
                                ),
                              ),
                              const Icon(
                                Icons.arrow_outward_rounded,
                                size: 17,
                                color: AppTheme.textSecondary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 9),
                          Text(
                            tool.label,
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  String _formatRequestDate(String rawDate) {
    final date = DateTime.tryParse(rawDate);
    return date == null
        ? 'Recently requested'
        : DateFormat.MMMd().format(date.toLocal());
  }

  Widget _buildPendingRequests() {
    final recent = _latestPendingPasses();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _sectionHeading(
                'Latest pending requests',
                '${_byStatus('Pending').length} awaiting review',
              ),
            ),
            TextButton(
              onPressed: () => _openMentorPage(const PendingPassPage()),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.primary,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text(
                'View all',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: AppTheme.border),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primary.withValues(alpha: 0.035),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: recent.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  child: Center(
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: AppTheme.successLight,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: AppTheme.success,
                            size: 25,
                          ),
                        ),
                        const SizedBox(height: 11),
                        const Text(
                          'No pending requests',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'New requests will appear here.',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (int i = 0; i < recent.length; i++) ...[
                      _pendingRequestTile(recent[i]),
                      if (i != recent.length - 1)
                        Divider(
                          height: 1,
                          indent: 66,
                          endIndent: 15,
                          color: AppTheme.border,
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _pendingRequestTile(Map<String, String> pass) {
    final studentName = (pass['name'] ?? 'Unknown student').trim();
    final reason = (pass['reason'] ?? 'No reason provided').trim();
    final isGroup = pass['is_group_pass'] == 'true';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Center(
              child: Text(
                studentName.isEmpty ? '?' : studentName[0].toUpperCase(),
                style: const TextStyle(
                  color: AppTheme.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        studentName.isEmpty ? 'Unknown student' : studentName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (isGroup)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryLight,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Text(
                          'GROUP',
                          style: TextStyle(
                            color: AppTheme.primary,
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  reason.isEmpty ? 'No reason provided' : reason,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 10,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 12,
                      color: AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      pass['time'] ?? '--',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 11),
                    const Icon(
                      Icons.calendar_today_rounded,
                      size: 11,
                      color: AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _formatRequestDate(pass['created_at'] ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.accentLight,
              borderRadius: BorderRadius.circular(7),
            ),
            child: const Text(
              'PENDING',
              style: TextStyle(
                color: AppTheme.accent,
                fontSize: 8,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: AppTheme.headerGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 13, 20, 25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'GATEEASE  /  MENTOR',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.3,
                      ),
                    ),
                  ),
                  Builder(
                    builder: (headerContext) => Material(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(13),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: () => Scaffold.of(headerContext).openDrawer(),
                        child: const SizedBox(
                          width: 43,
                          height: 43,
                          child: Icon(
                            Icons.menu_rounded,
                            color: Colors.white,
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 25),
              const Text(
                'Mentor Dashboard',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.7,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Welcome back, ${details?['name'] ?? 'Mentor'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 19),
              Row(
                children: [
                  _headerMetric(
                    'PENDING',
                    _byStatus('Pending').length.toString(),
                    Icons.hourglass_top_rounded,
                  ),
                  const SizedBox(width: 10),
                  _headerMetric(
                    'APPROVED',
                    _byStatus('Approved').length.toString(),
                    Icons.verified_rounded,
                  ),
                  const SizedBox(width: 10),
                  _headerMetric(
                    'SCANNED',
                    _byStatus('Scanned').length.toString(),
                    Icons.qr_code_scanner_rounded,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerMetric(String label, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.white, size: 15),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.76),
                fontSize: 8,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    final mentorName = details?['name']?.toString() ?? 'Mentor';
    final department = details?['departmentname']?.toString() ?? 'Faculty';
    final image = details?['image'];

    return Drawer(
      width: 300,
      backgroundColor: AppTheme.background,
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
              child: Container(
                padding: const EdgeInsets.all(17),
                decoration: BoxDecoration(
                  gradient: AppTheme.headerGradient,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: 0.20),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.65),
                              width: 1.5,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 27,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.18,
                            ),
                            child: image == null
                                ? const Icon(
                                    Icons.person_rounded,
                                    color: Colors.white70,
                                  )
                                : ClipOval(
                                    child: PrivateImage(
                                      image,
                                      width: 54,
                                      height: 54,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.person_rounded,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'MENTOR',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),
                    Text(
                      mentorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.school_outlined,
                          size: 13,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            department,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.82),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'WORKSPACE',
                style: TextStyle(
                  color: AppTheme.textSecondary.withValues(alpha: 0.85),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            const SizedBox(height: 9),
            _drawerItem(
              icon: Icons.dashboard_rounded,
              title: 'Dashboard',
              selected: true,
              onTap: () => Navigator.pop(context),
            ),

            _drawerItem(
              icon: Icons.pending_actions_rounded,
              title: 'Pending Passes',
              onTap: () => _openMentorPage(const PendingPassPage()),
            ),
            _drawerItem(
              icon: Icons.group_add_rounded,
              title: 'Group Pass',
              onTap: () => _openMentorPage(const GroupPassPage()),
            ),
            _drawerItem(
              icon: Icons.analytics_rounded,
              title: 'Reports',
              onTap: () => _openMentorPage(const ReportPage()),
            ),
            _drawerItem(
              icon: Icons.manage_accounts_outlined,
              title: 'Verify and manage students',
              onTap: () => _openMentorPage(const ManageMentorStudentsPage()),
            ),
            _drawerItem(
              icon: Icons.assignment_turned_in_outlined,
              title: 'Approved passes',
              onTap: () => _openMentorPage(const MentorApprovedPassesPage()),
            ),
            _drawerItem(
              icon: Icons.edit_outlined,
              title: 'Edit profile',
              onTap: () => _openMentorPage(const MentorEditProfilePage()),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: AppTheme.border),
                ),
                child: _drawerItem(
                  icon: Icons.logout_rounded,
                  title: 'Logout',
                  danger: true,
                  onTap: () {
                    Navigator.pop(context);
                    _showLogoutDialog(context);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool selected = false,
    bool danger = false,
  }) {
    final itemColor = danger
        ? AppTheme.error
        : selected
        ? AppTheme.primary
        : AppTheme.textPrimary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: selected ? AppTheme.primaryLight : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(icon, size: 20, color: itemColor),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: itemColor,
                      fontSize: 13,
                      fontWeight: selected || danger
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTheme.primary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openMentorPage(Widget page) async {
    // Close only the drawer. Do not pop the MentorHomePage route.
    _scaffoldKey.currentState?.closeDrawer();

    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) await _loadAll();
  }

  Widget _sectionHeading(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.25,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _analyticsSection(
    String status,
    Color color,
    Color bgColor,
    IconData icon,
  ) {
    final list = _byStatus(status);
    final isExpanded = expandedStatus == status;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () =>
                setState(() => expandedStatus = isExpanded ? null : status),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, color: color, size: 19),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$status Passes',
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${list.length} ${list.length == 1 ? 'record' : 'records'}',
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '${list.length}',
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppTheme.textSecondary,
                    size: 21,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            Divider(height: 1, color: AppTheme.border),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  'No records available',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              )
            else
              ...list.map(
                (pass) => Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: AppTheme.primaryLight,
                        child: Text(
                          (pass['name'] ?? '?').isNotEmpty
                              ? pass['name']![0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: AppTheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pass['name'] ?? 'Unknown',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${pass['reason']} · ${pass['time']}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: AppTheme.surface,
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  color: AppTheme.errorLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.logout_rounded,
                  color: AppTheme.error,
                  size: 28,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Sign out?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'You will need to sign in again to access the mentor portal.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppTheme.border),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => logout(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.error,
                        minimumSize: const Size(0, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Sign out',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
