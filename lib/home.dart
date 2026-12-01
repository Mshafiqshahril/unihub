import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'colors.dart';
import 'market.dart';
import 'lostnfound.dart';
import 'mycircle.dart';
import 'profile.dart';
import 'push_notifications.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _userName = '';
  String _universityName = 'UniHub';
  String _backgroundImage = 'assets/images/background.jpg';
  String? _photoUrl;
  bool _isLoadingUser = true;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _posterSub;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _posters = [];
  bool _posterLoading = true;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _annSub;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _announcements = [];

  // Badge My Circle: jumlah mesej belum baca (circle + chat peribadi)
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _circleUnreadSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _chatUnreadSub;
  int _circleUnread = 0;
  int _chatUnread = 0;
  int get _myCircleUnread => _circleUnread + _chatUnread;

  // Kotak scroll untuk update modul dalam Recent Feed
  final ScrollController _activityScrollController = ScrollController();
  static const double _activityBoxMaxHeight = 360;

  @override
  void initState() {
    super.initState();
    _loadUser();
    _listenPosters();
    _listenAnnouncements();
    _listenMyCircleUnread();
  }

  /// Dengar unreadCount saya dalam semua circle & chat peribadi.
  /// Kiraan ni reset sendiri bila user buka chat tu (_markAsRead).
  void _listenMyCircleUnread() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    int sumUnread(QuerySnapshot<Map<String, dynamic>> snap) {
      var total = 0;
      for (final doc in snap.docs) {
        final map = doc.data()['unreadCount'];
        if (map is Map) {
          final n = map[uid];
          if (n is num && n > 0) total += n.toInt();
        }
      }
      return total;
    }

    _circleUnreadSub = FirebaseFirestore.instance
        .collection('circles')
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .listen(
          (snap) {
            if (mounted) setState(() => _circleUnread = sumUnread(snap));
          },
          onError: (e) => debugPrint('Circle unread error: $e'),
        );

    _chatUnreadSub = FirebaseFirestore.instance
        .collection('chats')
        .where('participants', arrayContains: uid)
        .snapshots()
        .listen(
          (snap) {
            if (mounted) setState(() => _chatUnread = sumUnread(snap));
          },
          onError: (e) => debugPrint('Chat unread error: $e'),
        );
  }

  @override
  void dispose() {
    _posterSub?.cancel();
    _annSub?.cancel();
    _circleUnreadSub?.cancel();
    _chatUnreadSub?.cancel();
    _activityScrollController.dispose();
    super.dispose();
  }

  void _listenPosters() {
    _posterSub?.cancel();
    _posterSub = FirebaseFirestore.instance
        .collection('announcements')
        .where('active', isEqualTo: true)
        .where('target', isEqualTo: 'poster')
        .where('validUntil', isGreaterThan: Timestamp.now())
        .orderBy('validUntil', descending: false)
        .limit(10)
        .snapshots()
        .listen(
      (snap) {
        if (!mounted) return;
        final now = DateTime.now();
        final validDocs = snap.docs.where((doc) {
          final data = doc.data();
          final validUntil = data['validUntil'] as Timestamp?;
          if (validUntil == null) return false;
          return validUntil.toDate().isAfter(now);
        }).toList();
        setState(() {
          _posters = validDocs;
          _posterLoading = false;
        });
      },
      onError: (e) {
        debugPrint('Poster error: $e');
        if (!mounted) return;
        setState(() => _posterLoading = false);
      },
    );
  }

  void _listenAnnouncements() {
    _annSub?.cancel();
    _annSub = FirebaseFirestore.instance
        .collection('announcements')
        .where('active', isEqualTo: true)
        .where('target', isEqualTo: 'recent_feed')
        .orderBy('createdAt', descending: true)
        .limit(10)
        .snapshots()
        .listen(
      (snap) {
        if (!mounted) return;
        // Sembunyi announcement yang dah tamat (sementara tunggu
        // Cloud Function padam). Tiada validUntil = tak tamat.
        final now = DateTime.now();
        setState(() {
          _announcements = snap.docs.where((doc) {
            final validUntil = doc.data()['validUntil'];
            if (validUntil is! Timestamp) return true;
            return validUntil.toDate().isAfter(now);
          }).toList();
        });
      },
      onError: (e) {
        debugPrint('Announcement error: $e');
      },
    );
  }

  Future<void> _loadUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final uniName = _detectUniversity(user.email ?? '');
    final uniBg = _detectBackground(user.email ?? '');
    String name = user.displayName ?? '';
    String? photoUrl = user.photoURL;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        if (data['name'] != null) name = data['name'];
        if (data['photoUrl'] != null) photoUrl = data['photoUrl'];
      }
    } catch (_) {}

    if (name.isEmpty) {
      name = user.email?.split('@').first ?? 'User';
    }

    if (mounted) {
      setState(() {
        _userName = name;
        _universityName = uniName;
        _backgroundImage = uniBg;
        _photoUrl = photoUrl;
        _isLoadingUser = false;
      });
    }
  }

  String _detectUniversity(String email) {
    final lower = email.toLowerCase();
    if (lower.contains('.ukm.edu.my')) return 'Universiti Kebangsaan Malaysia';
    if (lower.contains('.upm.edu.my')) return 'Universiti Putra Malaysia';
    if (lower.contains('.um.edu.my')) return 'Universiti Malaya';
    if (lower.contains('.uitm.edu.my')) return 'Universiti Teknologi MARA';
    return 'UniHub';
  }

  String _detectBackground(String email) {
    final lower = email.toLowerCase();
    if (lower.contains('.ukm.edu.my')) {
      return 'assets/images/background_ukm.jpg';
    }
    if (lower.contains('.upm.edu.my')) {
      return 'assets/images/background_upm.jpg';
    }
    if (lower.contains('.um.edu.my')) return 'assets/images/background_um.jpg';
    if (lower.contains('.uitm.edu.my')) {
      return 'assets/images/background_uitm.jpg';
    }
    return 'assets/images/background.jpg';
  }

  void _navigateTo(Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    ).then((_) => _loadUser());
  }

  void _goToProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfilePage()),
    ).then((_) => _loadUser());
  }

  void _openPoster(Map<String, dynamic> data) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Poster',
      barrierColor: Colors.black.withValues(alpha: 0.85),
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (context, animation, secondaryAnimation) {
        return _PosterPopupModal(data: data);
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.85, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 190,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Opacity(
                  opacity: 0.75,
                  child: Image.asset(
                    _backgroundImage,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppColors.primaryDark,
                              AppColors.primary,
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [
                        Colors.black.withValues(alpha: 0.25),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.transparent,
                        AppColors.background.withValues(alpha: 0.2),
                        AppColors.background.withValues(alpha: 0.6),
                        AppColors.background.withValues(alpha: 0.9),
                        AppColors.background,
                      ],
                      stops: const [0.0, 0.5, 0.68, 0.82, 0.93, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _loadUser,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopBar(),
                    const SizedBox(height: 20),
                    _buildWelcomeCard(),
                    const SizedBox(height: 24),
                    _buildSectionTitle('Quick Actions'),
                    const SizedBox(height: 12),
                    _buildQuickActions(),
                    const SizedBox(height: 24),
                    _buildForYouSection(),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildSectionTitle('Recent Feed'),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF66BB6A).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                height: 6,
                                width: 6,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF66BB6A),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'LIVE',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF66BB6A),
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildRecentFeed(),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const SizedBox(width: 40),
        const Text(
          'UniHub',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            letterSpacing: -0.3,
            shadows: [
              Shadow(
                color: Colors.black54,
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(
            Icons.logout_rounded,
            color: Colors.white,
            size: 24,
            shadows: [
              Shadow(
                color: Colors.black54,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          tooltip: 'Logout',
          onPressed: () => _confirmLogout(context),
        ),
      ],
    );
  }

  // ===== WELCOME CARD — DESIGN ASAL =====
  Widget _buildWelcomeCard() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _goToProfile,
        borderRadius: BorderRadius.circular(24),
        splashColor: Colors.white.withValues(alpha: 0.6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.primaryDark.withValues(alpha: 0.6),
                    AppColors.primary.withValues(alpha: 0.6),
                  ],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isLoadingUser ? '...' : _universityName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            height: 1.3,
                            letterSpacing: -0.3,
                            shadows: [
                              Shadow(
                                color: Colors.black26,
                                blurRadius: 6,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isLoadingUser ? '' : _userName,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withValues(alpha: 0.95),
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tap to view profile',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: _goToProfile,
                    child: Stack(
                      children: [
                        Container(
                          height: 64,
                          width: 64,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.25),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.7),
                              width: 2,
                            ),
                          ),
                          child: ClipOval(
                            child: _photoUrl == null
                                ? const Icon(
                                    Icons.person_rounded,
                                    color: Colors.white,
                                    size: 36,
                                  )
                                : Image.network(
                                    _photoUrl!,
                                    fit: BoxFit.cover,
                                    width: 64,
                                    height: 64,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.person_rounded,
                                      color: Colors.white,
                                      size: 36,
                                    ),
                                  ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: _goToProfile,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.edit_rounded,
                                size: 12,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.bold,
        color: AppColors.textDark,
        letterSpacing: -0.2,
      ),
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: _quickActionCard(
            icon: Icons.storefront_rounded,
            label: 'Market',
            onTap: () => _navigateTo(const MarketPage()),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _quickActionCard(
            icon: Icons.search_rounded,
            label: 'Lost & Found',
            onTap: () => _navigateTo(const LostNFoundPage()),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _quickActionCard(
            icon: Icons.people_alt_rounded,
            label: 'My Circle',
            badgeCount: _myCircleUnread,
            onTap: () => _navigateTo(const MyCirclePage()),
          ),
        ),
      ],
    );
  }

  Widget _quickActionCard({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    int badgeCount = 0,
  }) {
    final iconBox = Container(
      height: 44,
      width: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: AppColors.primaryDark, size: 24),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        splashColor: AppColors.primary.withValues(alpha: 0.12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              if (badgeCount <= 0)
                iconBox
              else
                // Badge mesej belum baca, melekat pada icon
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    iconBox,
                    Positioned(
                      top: -7,
                      right: -9,
                      child: _unreadBadge(badgeCount),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textDark,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );

  }

  Widget _unreadBadge(int count) {
    return IgnorePointer(
      child: Container(
        constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFEF5350),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFEF5350).withValues(alpha: 0.35),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            height: 1.1,
          ),
        ),
      ),
    );
  }

  Widget _buildForYouSection() {
    if (_posterLoading) {
      return const SizedBox(
        height: 180,
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_posters.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('For You'),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 11,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${_posters.length}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDark,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _AnnouncementCarousel(
          key: const ValueKey('for_you_carousel'),
          docs: _posters,
          onTap: _openPoster,
        ),
      ],
    );
  }

  Widget _buildRecentFeed() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('activities')
          .orderBy('createdAt', descending: true)
          .limit(20)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            _announcements.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        // Update dari modul sahaja (bukan announcement / poster)
        final List<Map<String, dynamic>> activities = [];
        if (snapshot.hasData) {
          for (final doc in snapshot.data!.docs) {
            final data = doc.data();
            final type = (data['type'] ?? '').toString().toLowerCase();
            if (type == 'announcement' || type == 'poster') continue;
            activities.add(data);
          }
        }

        if (_announcements.isEmpty && activities.isEmpty) {
          return _emptyFeed(
            icon: Icons.inbox_outlined,
            message: 'No activity yet.\nPost your first item!',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Announcement kekal di atas, tak masuk kotak scroll
            for (final doc in _announcements)
              _AnnouncementFeedCard(data: doc.data()),
            if (activities.isEmpty)
              _emptyFeed(
                icon: Icons.inbox_outlined,
                message: 'No activity yet.\nPost your first item!',
              )
            else
              _buildActivityScrollBox(activities),
          ],
        );
      },
    );
  }

  /// Kotak dengan scrollbar sendiri: user scroll update modul di sini
  /// tanpa perlu scroll seluruh homepage sampai bawah.
  Widget _buildActivityScrollBox(List<Map<String, dynamic>> activities) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: _activityBoxMaxHeight),
      child: Scrollbar(
        controller: _activityScrollController,
        thumbVisibility: true,
        thickness: 4,
        radius: const Radius.circular(8),
        child: ListView.builder(
          controller: _activityScrollController,
          shrinkWrap: true,
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.only(right: 10),
          itemCount: activities.length,
          itemBuilder: (context, i) => _feedItem(activities[i]),
        ),
      ),
    );
  }

  Widget _feedItem(Map<String, dynamic> data) {
    final type = (data['type'] ?? 'general').toString().toLowerCase();
    final userName = data['userName'] ?? 'Someone';
    final title = data['title'] ?? '';
    final price = data['price'];
    final location = data['location'] ?? '';
    final description = data['description'] ?? '';
    final createdAt = data['createdAt'] as Timestamp?;

    IconData icon;
    Color iconColor;
    Color bgColor;

    switch (type) {
      case 'market':
        icon = Icons.storefront_rounded;
        iconColor = AppColors.primaryDark;
        bgColor = AppColors.primary.withValues(alpha: 0.12);
        break;
      case 'market_sold':
        icon = Icons.check_circle_rounded;
        iconColor = const Color(0xFF66BB6A);
        bgColor = const Color(0xFF66BB6A).withValues(alpha: 0.12);
        break;
      case 'market_removed':
        icon = Icons.remove_circle_outline_rounded;
        iconColor = const Color(0xFFEF5350);
        bgColor = const Color(0xFFEF5350).withValues(alpha: 0.10);
        break;
      case 'lost':
        icon = Icons.search_rounded;
        iconColor = const Color(0xFFEF5350);
        bgColor = const Color(0xFFEF5350).withValues(alpha: 0.10);
        break;
      case 'found':
        icon = Icons.check_circle_outline_rounded;
        iconColor = const Color(0xFF66BB6A);
        bgColor = const Color(0xFF66BB6A).withValues(alpha: 0.10);
        break;
      default:
        icon = Icons.notifications_none_rounded;
        iconColor = AppColors.textGrey;
        bgColor = AppColors.inputFill;
    }

    String descriptionText;
    switch (type) {
      case 'market':
        descriptionText = '$userName just listed "$title"';
        break;
      case 'market_sold':
        descriptionText = '$userName just sold "$title"';
        break;
      case 'market_removed':
        descriptionText = '$userName removed "$title"';
        break;
      case 'lost':
        descriptionText = '$userName just reported a lost item "$title"';
        break;
      case 'found':
        descriptionText = '$userName just found "$title"';
        break;
      default:
        descriptionText = '$userName posted "$title"';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 42,
            width: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  descriptionText,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textDark,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if ((type == 'lost' || type == 'found') &&
                    location.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 12,
                        color: AppColors.textGrey,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if ((type == 'lost' || type == 'found') &&
                    description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textGrey,
                      height: 1.4,
                    ),
                  ),
                ],
                if (price != null && price.toString().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'RM $price',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (createdAt != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                _timeAgo(createdAt.toDate()),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textGrey,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _emptyFeed({required IconData icon, required String message}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.inputFill,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: AppColors.textGrey),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textGrey,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  String _timeAgo(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
    if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo ago';
    return '${(diff.inDays / 365).floor()}y ago';
  }

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text(
          'Logout',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textGrey)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await PushNotifications.unregisterToken();
              await FirebaseAuth.instance.signOut();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ANNOUNCEMENT FEED CARD
// ============================================================
class _AnnouncementFeedCard extends StatefulWidget {
  final Map<String, dynamic> data;

  const _AnnouncementFeedCard({required this.data});

  @override
  State<_AnnouncementFeedCard> createState() => _AnnouncementFeedCardState();
}

class _AnnouncementFeedCardState extends State<_AnnouncementFeedCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final title = data['title']?.toString() ?? '';
    final message = data['message']?.toString() ?? '';
    final imageUrl = data['imageUrl']?.toString();
    final createdAt = data['createdAt'] as Timestamp?;
    final adminName = data['adminName']?.toString() ?? 'Admin';

    final bool isLong = message.length > 120;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFFF7043).withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF7043),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.campaign_rounded,
                      size: 10,
                      color: Colors.white,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'ANNOUNCEMENT',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (createdAt != null)
                Text(
                  _timeAgo(createdAt.toDate()),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textGrey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 42,
                width: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF7043).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.campaign_rounded,
                  color: Color(0xFFFF7043),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title.isNotEmpty)
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                          height: 1.3,
                        ),
                      ),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeInOut,
                        alignment: Alignment.topCenter,
                        child: Text(
                          message,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF5D4037),
                            height: 1.5,
                          ),
                          maxLines: _expanded ? null : 4,
                          overflow: _expanded
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (imageUrl != null && imageUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                imageUrl,
                width: double.infinity,
                height: 140,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ],
          if (isLong) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF7043).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _expanded ? 'Show less' : 'Read more',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFF7043),
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: const Color(0xFFFF7043),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.verified_rounded,
                size: 12,
                color: Color(0xFFFF7043),
              ),
              const SizedBox(width: 4),
              Text(
                'From $adminName',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF5D4037),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _timeAgo(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
    if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo ago';
    return '${(diff.inDays / 365).floor()}y ago';
  }
}

// ============================================================
// POSTER CAROUSEL
// BOTTOM FADE — 1/4 dari bawah smooth to top
// Time ago at BOTTOM RIGHT corner
// ============================================================
class _AnnouncementCarousel extends StatefulWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  final Function(Map<String, dynamic>) onTap;

  const _AnnouncementCarousel({
    required this.docs,
    required this.onTap,
    super.key,
  });

  @override
  State<_AnnouncementCarousel> createState() => _AnnouncementCarouselState();
}

class _AnnouncementCarouselState extends State<_AnnouncementCarousel>
    with AutomaticKeepAliveClientMixin {
  late PageController _pageController;
  int _currentPage = 0;
  bool _isAnimating = false;
  bool _disposed = false;

  static const int _initialPage = 10000;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      viewportFraction: 0.92,
      initialPage: _initialPage,
    );
    _currentPage = _initialPage;
    _scheduleNext();
  }

  void _scheduleNext() {
    Future.delayed(const Duration(seconds: 5), () {
      if (_disposed || !mounted) return;

      if (widget.docs.length > 1 &&
          _pageController.hasClients &&
          !_isAnimating) {
        _isAnimating = true;
        final next = _currentPage + 1;
        _pageController
            .animateToPage(
          next,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOut,
        )
            .then((_) {
          _isAnimating = false;
        }).catchError((_) {
          _isAnimating = false;
        });
      }
      _scheduleNext();
    });
  }

  @override
  void didUpdateWidget(covariant _AnnouncementCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.docs.length != widget.docs.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_pageController.hasClients) {}
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (widget.docs.isEmpty) return const SizedBox.shrink();

    final dotsCount = widget.docs.length;
    final activeDot = _currentPage % dotsCount;

    return Column(
      children: [
        SizedBox(
          height: 180,
          child: PageView.builder(
            controller: _pageController,
            onPageChanged: (i) {
              if (mounted) setState(() => _currentPage = i);
            },
            itemBuilder: (context, i) {
              final dataIndex = i % widget.docs.length;
              final data = widget.docs[dataIndex].data();
              return _posterCard(data);
            },
          ),
        ),
        const SizedBox(height: 10),
        if (dotsCount > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(dotsCount, (i) {
              final isActive = i == activeDot;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                height: 6,
                width: isActive ? 20 : 6,
                decoration: BoxDecoration(
                  color: isActive ? AppColors.primary : const Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
      ],
    );
  }

  Widget _posterCard(Map<String, dynamic> data) {
    final title = data['title']?.toString() ?? '';
    final imageUrl = data['imageUrl']?.toString();
    final createdAt = data['createdAt'] as Timestamp?;
    final source = data['source']?.toString() ?? '';
    final validUntil = data['validUntil'] as Timestamp?;

    const accentColor = AppColors.primary;
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;

    return GestureDetector(
      onTap: () => widget.onTap(data),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accentColor.withValues(alpha: 0.95),
              accentColor.withValues(alpha: 0.75),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Image full
              if (hasImage)
                Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),

              // BOTTOM FADE — 1/4 dari bawah (45px dari 180)
              // Gradient smooth dari transparan (atas) ke pekat (bawah)
              if (hasImage)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: 90, // 1/2 dari 180 (lebih kurang 1/4 visual card)
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          accentColor
                              .withValues(alpha: 0.0), // atas — fully transparent
                          accentColor.withValues(alpha: 0.35), // 40%
                          accentColor.withValues(alpha: 0.75), // 75%
                          accentColor.withValues(alpha: 0.95), // bottom — solid
                        ],
                        stops: const [0.0, 0.4, 0.75, 1.0],
                      ),
                    ),
                  ),
                ),

              // TOP OVERLAY — ringan sahaja untuk POSTER badge
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.3),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.image_rounded,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'POSTER',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // BOTTOM CONTENT — title, message, source, time (bottom right)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Title
                      if (title.isNotEmpty)
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            height: 1.2,
                            letterSpacing: -0.2,
                            shadows: [
                              Shadow(
                                color: Colors.black54,
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                        ),

                      // Row: source (kiri) + time ago (kanan bawah)
                      if (source.isNotEmpty || createdAt != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // Source
                            if (source.isNotEmpty)
                              Expanded(
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.place_rounded,
                                      size: 10,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: Text(
                                        source,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white.withValues(alpha: 0.95),
                                          shadows: const [
                                            Shadow(
                                              color: Colors.black45,
                                              blurRadius: 4,
                                              offset: Offset(0, 1),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              const Spacer(),

                            // Time ago at BOTTOM RIGHT corner
                            if (createdAt != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _timeAgo(createdAt.toDate()),
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],

                      // Valid until
                      if (validUntil != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 10,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'Ends ${_shortDate(validUntil.toDate())}',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.85),
                                shadows: const [
                                  Shadow(
                                    color: Colors.black38,
                                    blurRadius: 3,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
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

  String _shortDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  String _timeAgo(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
    if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo ago';
    return '${(diff.inDays / 365).floor()}y ago';
  }
}

// ============================================================
// POSTER POPUP MODAL
// ============================================================
class _PosterPopupModal extends StatefulWidget {
  final Map<String, dynamic> data;

  const _PosterPopupModal({required this.data});

  @override
  State<_PosterPopupModal> createState() => _PosterPopupModalState();
}

class _PosterPopupModalState extends State<_PosterPopupModal>
    with SingleTickerProviderStateMixin {
  final _transformController = TransformationController();
  late AnimationController _animController;
  Animation<Matrix4>? _zoomAnimation;

  TapDownDetails? _doubleTapDetails;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..addListener(() {
        if (_zoomAnimation != null) {
          _transformController.value = _zoomAnimation!.value;
        }
      });
  }

  @override
  void dispose() {
    _transformController.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    final position = _doubleTapDetails!.localPosition;

    if (currentScale > 1.2) {
      _zoomAnimation = Matrix4Tween(
        begin: _transformController.value,
        end: Matrix4.identity(),
      ).animate(CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOut,
      ));
    } else {
      const scale = 2.5;
      final x = -position.dx * (scale - 1);
      final y = -position.dy * (scale - 1);
      final zoomed = Matrix4.identity()
        ..translateByDouble(x, y, 0, 1)
        ..scaleByDouble(scale, scale, scale, 1);

      _zoomAnimation = Matrix4Tween(
        begin: _transformController.value,
        end: zoomed,
      ).animate(CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOut,
      ));
    }
    _animController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.data['title']?.toString() ?? '';
    final message = widget.data['message']?.toString() ?? '';
    final imageUrl = widget.data['imageUrl']?.toString();
    final source = widget.data['source']?.toString() ?? '';
    final adminName = widget.data['adminName']?.toString() ?? 'Admin';
    final createdAt = widget.data['createdAt'] as Timestamp?;
    final validUntil = widget.data['validUntil'] as Timestamp?;

    final hasImage = imageUrl != null && imageUrl.isNotEmpty;

    final size = MediaQuery.of(context).size;
    final popupWidth = size.width * 0.92;
    final popupMaxHeight = size.height * 0.85;

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Center(
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            behavior: HitTestBehavior.opaque,
            child: GestureDetector(
              onTap: () {},
              child: Container(
                width: popupWidth,
                constraints: BoxConstraints(maxHeight: popupMaxHeight),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 40,
                      offset: const Offset(0, 20),
                    ),
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 60,
                      spreadRadius: -10,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        children: [
                          Container(
                            constraints: BoxConstraints(
                              maxHeight: popupMaxHeight * 0.65,
                            ),
                            color: Colors.black,
                            child: GestureDetector(
                              onDoubleTapDown: (d) => _doubleTapDetails = d,
                              onDoubleTap: _handleDoubleTap,
                              child: InteractiveViewer(
                                transformationController: _transformController,
                                minScale: 1.0,
                                maxScale: 5.0,
                                panEnabled: true,
                                scaleEnabled: true,
                                child: hasImage
                                    ? Image.network(
                                        imageUrl,
                                        fit: BoxFit.contain,
                                        width: double.infinity,
                                        loadingBuilder:
                                            (context, child, progress) {
                                          if (progress == null) return child;
                                          return const AspectRatio(
                                            aspectRatio: 3 / 4,
                                            child: Center(
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                              ),
                                            ),
                                          );
                                        },
                                        errorBuilder: (_, __, ___) =>
                                            const AspectRatio(
                                          aspectRatio: 3 / 4,
                                          child: Center(
                                            child: Icon(
                                              Icons.broken_image_outlined,
                                              color: Colors.white54,
                                              size: 64,
                                            ),
                                          ),
                                        ),
                                      )
                                    : const AspectRatio(
                                        aspectRatio: 3 / 4,
                                        child: Center(
                                          child: Icon(
                                            Icons.image_not_supported_outlined,
                                            color: Colors.white54,
                                            size: 64,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 12,
                            right: 12,
                            child: GestureDetector(
                              onTap: () => Navigator.of(context).pop(),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.3),
                                    width: 1,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                          if (source.isNotEmpty)
                            Positioned(
                              top: 12,
                              left: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    width: 1,
                                  ),
                                ),
                                constraints: BoxConstraints(
                                  maxWidth: popupWidth - 100,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.place_rounded,
                                      color: Colors.white,
                                      size: 12,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        source,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          Positioned(
                            bottom: 12,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.image_rounded,
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'POSTER',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: const BoxDecoration(
                          color: Color(0xFF1A1A1A),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (title.isNotEmpty)
                                  Expanded(
                                    child: Text(
                                      title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        height: 1.25,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                  )
                                else
                                  const Spacer(),
                                if (createdAt != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    _timeAgo(createdAt.toDate()),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.white.withValues(alpha: 0.6),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (message.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                message,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white.withValues(alpha: 0.75),
                                  height: 1.5,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.verified_rounded,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'From $adminName',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                                ),
                                const Spacer(),
                                if (validUntil != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.schedule_rounded,
                                          size: 10,
                                          color: Colors.white.withValues(alpha: 0.8),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Ends ${_shortDate(validUntil.toDate())}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color:
                                                Colors.white.withValues(alpha: 0.8),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.pinch_rounded,
                                  size: 11,
                                  color: Colors.white.withValues(alpha: 0.4),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Pinch to zoom · Double tap · Tap outside to close',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.white.withValues(alpha: 0.4),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _shortDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  String _timeAgo(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
    if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo ago';
    return '${(diff.inDays / 365).floor()}y ago';
  }
}
