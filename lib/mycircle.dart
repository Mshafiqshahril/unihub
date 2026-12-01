import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'colors.dart';
import 'chat.dart';
import 'push_notifications.dart';

// ============================================================
// HELPER — Generate 6-char invite code
// ============================================================
String _generateInviteCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rand = Random.secure();
  return List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
}

// ============================================================
// MY CIRCLE PAGE — 3 TABS (My Rooms / Discover / Chat)
// ============================================================
class MyCirclePage extends StatefulWidget {
  const MyCirclePage({super.key});

  @override
  State<MyCirclePage> createState() => _MyCirclePageState();
}

class _MyCirclePageState extends State<MyCirclePage> {
  int _tab = 0;

  // Badge tab: jumlah mesej belum baca
  //    My Rooms -> group circle, Chat -> chat peribadi
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _roomUnreadSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _chatUnreadSub;
  int _roomUnread = 0;
  int _chatUnread = 0;

  @override
  void initState() {
    super.initState();
    _listenUnread();
  }

  @override
  void dispose() {
    _roomUnreadSub?.cancel();
    _chatUnreadSub?.cancel();
    super.dispose();
  }

  /// Kiraan reset sendiri bila user buka chat/room tu (_markAsRead).
  void _listenUnread() {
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

    _roomUnreadSub = FirebaseFirestore.instance
        .collection('circles')
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .listen(
      (snap) {
        if (mounted) setState(() => _roomUnread = sumUnread(snap));
      },
      onError: (e) => debugPrint('Room unread error: $e'),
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

  void _showJoinByCode() {
    showDialog(
      context: context,
      builder: (ctx) => const _JoinByCodeDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'My Circle',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Join with code',
            icon: const Icon(
              Icons.vpn_key_rounded,
              color: AppColors.primaryDark,
              size: 22,
            ),
            onPressed: _showJoinByCode,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: user == null
            ? const Center(child: Text('Please login'))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.inputFill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          _tabButton('My Rooms', 0, Icons.people_alt_rounded,
                              badgeCount: _roomUnread),
                          _tabButton('Discover', 1, Icons.explore_rounded),
                          _tabButton('Chat', 2, Icons.chat_bubble_rounded,
                              badgeCount: _chatUnread),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _tab,
                      children: [
                        _MyRoomsList(userId: user.uid),
                        _DiscoverRoomsList(userId: user.uid),
                        const ChatListPage(),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      floatingActionButton: _tab == 2
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CreateRoomPage()),
                );
              },
              backgroundColor: AppColors.primaryDark,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Create Room',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
    );
  }

  Widget _tabButton(
    String label,
    int index,
    IconData icon, {
    int badgeCount = 0,
  }) {
    final isSelected = _tab == index;
    final iconWidget = Icon(
      icon,
      size: 15,
      color: isSelected ? AppColors.primaryDark : AppColors.textGrey,
    );
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (badgeCount <= 0)
                iconWidget
              else
                // Badge mesej belum baca, melekat pada icon
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    iconWidget,
                    Positioned(
                      top: -7,
                      right: -9,
                      child: Container(
                        constraints:
                            const BoxConstraints(minWidth: 15, minHeight: 15),
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF5350),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.bold,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              // Ruang lebih bila ada badge supaya tak tindih label
              SizedBox(width: badgeCount > 0 ? 10 : 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color:
                        isSelected ? AppColors.primaryDark : AppColors.textGrey,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// JOIN BY CODE DIALOG — UniHub theme (blue)
// ============================================================
class _JoinByCodeDialog extends StatefulWidget {
  const _JoinByCodeDialog();

  @override
  State<_JoinByCodeDialog> createState() => _JoinByCodeDialogState();
}

class _JoinByCodeDialogState extends State<_JoinByCodeDialog> {
  final _codeController = TextEditingController();
  bool _isJoining = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length != 6) {
      _showSnack('Code must be 6 characters', isError: true);
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isJoining = true);

    try {
      final snap = await FirebaseFirestore.instance
          .collection('circles')
          .where('inviteCode', isEqualTo: code)
          .limit(1)
          .get();

      if (snap.docs.isEmpty) {
        if (!mounted) return;
        _showSnack('Invalid code. No room found.', isError: true);
        setState(() => _isJoining = false);
        return;
      }

      final roomDoc = snap.docs.first;
      final data = roomDoc.data();
      final memberIds = List<String>.from(data['memberIds'] ?? []);
      final maxMembers = (data['maxMembers'] ?? 0) as int;

      if (memberIds.contains(user.uid)) {
        if (!mounted) return;
        _showSnack('You are already a member of this room',
            isError: false, isWarning: true);
        setState(() => _isJoining = false);
        return;
      }

      // Check max limit
      if (maxMembers > 0 && memberIds.length >= maxMembers) {
        if (!mounted) return;
        _showSnack('Room is full ($maxMembers/$maxMembers)', isError: true);
        setState(() => _isJoining = false);
        return;
      }

      await roomDoc.reference.update({
        'memberIds': FieldValue.arrayUnion([user.uid]),
        'memberCount': FieldValue.increment(1),
      });

      if (!mounted) return;
      Navigator.pop(context);
      _showSnack('Joined "${data['name']}"!', isError: false);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed: $e', isError: true);
      setState(() => _isJoining = false);
    }
  }

  void _showSnack(String msg, {required bool isError, bool isWarning = false}) {
    Color bg;
    if (isError) {
      bg = Colors.redAccent;
    } else if (isWarning) {
      bg = Colors.orange;
    } else {
      bg = AppColors.primaryDark;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w500)),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.vpn_key_rounded,
              color: AppColors.primaryDark,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Join with Code',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Enter the 6-character code shared by the room admin.',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textGrey,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _codeController,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            maxLength: 6,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
            ],
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: 8,
              color: AppColors.primaryDark,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: '------',
              hintStyle: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 8,
                color: AppColors.primary.withValues(alpha: 0.3),
              ),
              filled: true,
              fillColor: AppColors.primary.withValues(alpha: 0.08),
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  width: 1.5,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: AppColors.primary,
                  width: 2,
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child:
              const Text('Cancel', style: TextStyle(color: AppColors.textGrey)),
        ),
        ElevatedButton(
          onPressed: _isJoining ? null : _join,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryDark,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          ),
          child: _isJoining
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Text(
                  'Join',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
        ),
      ],
    );
  }
}

// ============================================================
// MY ROOMS
// ============================================================
class _MyRoomsList extends StatelessWidget {
  final String userId;

  const _MyRoomsList({required this.userId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('circles')
          .where('memberIds', arrayContains: userId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        if (snapshot.hasError) {
          return _emptyState(
            icon: Icons.error_outline_rounded,
            message: 'Unable to load rooms',
            color: Colors.redAccent,
          );
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return _emptyState(
            icon: Icons.people_outline_rounded,
            message:
                'You haven\'t joined any room yet.\nDiscover rooms or create your own!',
            color: AppColors.primaryDark,
          );
        }

        final docs = snapshot.data!.docs.toList();
        docs.sort((a, b) {
          final aT = (a.data()['lastMessageAt'] as Timestamp?)?.toDate() ??
              (a.data()['createdAt'] as Timestamp?)?.toDate() ??
              DateTime.fromMillisecondsSinceEpoch(0);
          final bT = (b.data()['lastMessageAt'] as Timestamp?)?.toDate() ??
              (b.data()['createdAt'] as Timestamp?)?.toDate() ??
              DateTime.fromMillisecondsSinceEpoch(0);
          return bT.compareTo(aT);
        });

        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 80),
          itemCount: docs.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${docs.length} room${docs.length == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textGrey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            }

            final doc = docs[i - 1];
            final data = doc.data();
            return _roomCard(context, doc.id, data, userId);
          },
        );
      },
    );
  }

  Widget _roomCard(
    BuildContext context,
    String roomId,
    Map<String, dynamic> data,
    String currentUserId,
  ) {
    final name = data['name']?.toString() ?? 'Untitled Room';
    final description = data['description']?.toString() ?? '';
    final lastMessage = data['lastMessage']?.toString() ?? '';
    final lastMessageAt = data['lastMessageAt'] as Timestamp?;
    final lastSenderId = data['lastSenderId']?.toString();
    final memberIds = List<String>.from(data['memberIds'] ?? []);
    final memberCount = memberIds.length;
    final maxMembers = (data['maxMembers'] ?? 0) as int;
    final coverUrl = data['coverUrl']?.toString();
    final creatorId = data['creatorId']?.toString();
    final adminIds = List<String>.from(data['adminIds'] ?? [creatorId]);
    final isAdmin = adminIds.contains(currentUserId);

    final unreadCountMap = Map<String, dynamic>.from(data['unreadCount'] ?? {});
    final myUnread = (unreadCountMap[currentUserId] ?? 0) as int;

    final lastReadMap =
        Map<String, dynamic>.from(data['lastReadTimestamp'] ?? {});
    final myLastRead = lastReadMap[currentUserId] as Timestamp?;

    bool showBadge = myUnread > 0;
    if (!showBadge) {
      if (myLastRead == null && lastMessageAt != null) {
        showBadge = lastSenderId != currentUserId && lastMessage.isNotEmpty;
      } else if (myLastRead != null && lastMessageAt != null) {
        showBadge = lastMessageAt.toDate().isAfter(myLastRead.toDate()) &&
            lastSenderId != currentUserId;
      }
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CircleRoomChatPage(
                roomId: roomId,
                roomName: name,
              ),
            ),
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isAdmin
                  ? AppColors.primary.withValues(alpha: 0.4)
                  : const Color(0xFFEEEEEE),
              width: isAdmin ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    height: 56,
                    width: 56,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: (coverUrl == null || coverUrl.isEmpty)
                          ? Icon(
                              Icons.people_alt_rounded,
                              color: AppColors.primaryDark,
                              size: 28,
                            )
                          : Image.network(
                              coverUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.people_alt_rounded,
                                color: AppColors.primaryDark,
                                size: 28,
                              ),
                            ),
                    ),
                  ),
                  if (showBadge)
                    Positioned(
                      top: -4,
                      right: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 3),
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.redAccent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.redAccent.withValues(alpha: 0.4),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          myUnread > 9
                              ? '9+'
                              : myUnread > 0
                                  ? '$myUnread'
                                  : '1',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (lastMessage.isNotEmpty)
                      Text(
                        lastMessage.replaceAll('\n', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: showBadge
                              ? AppColors.textDark
                              : AppColors.textGrey,
                          fontWeight:
                              showBadge ? FontWeight.w600 : FontWeight.w400,
                          height: 1.4,
                        ),
                      )
                    else if (description.isNotEmpty)
                      Text(
                        description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textGrey,
                          height: 1.4,
                        ),
                      ),
                    const SizedBox(height: 5),
                    if (lastMessageAt != null)
                      Text(
                        _timeAgo(lastMessageAt.toDate()),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: showBadge
                              ? AppColors.primaryDark
                              : AppColors.textGrey,
                          fontWeight:
                              showBadge ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: (maxMembers > 0 && memberCount >= maxMembers)
                        ? Colors.orange.withValues(alpha: 0.15)
                        : AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.people_alt_outlined,
                        size: 11,
                        color: (maxMembers > 0 && memberCount >= maxMembers)
                            ? Colors.orange
                            : AppColors.primaryDark,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        maxMembers > 0
                            ? '$memberCount/$maxMembers'
                            : '$memberCount',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: (maxMembers > 0 && memberCount >= maxMembers)
                              ? Colors.orange
                              : AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// DISCOVER
// ============================================================
class _DiscoverRoomsList extends StatelessWidget {
  final String userId;

  const _DiscoverRoomsList({required this.userId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('circles')
          .where('isPublic', isEqualTo: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        if (snapshot.hasError) {
          return _emptyState(
            icon: Icons.error_outline_rounded,
            message: 'Unable to load rooms',
            color: Colors.redAccent,
          );
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return _emptyState(
            icon: Icons.explore_outlined,
            message: 'No public room available.\nCreate one!',
            color: AppColors.primaryDark,
          );
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data();
          final members = List<String>.from(data['memberIds'] ?? []);
          return !members.contains(userId);
        }).toList();

        if (docs.isEmpty) {
          return _emptyState(
            icon: Icons.check_circle_outline_rounded,
            message: 'You joined all available rooms!',
            color: AppColors.primaryDark,
          );
        }

        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 80),
          itemCount: docs.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${docs.length} public room${docs.length == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textGrey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            }

            final doc = docs[i - 1];
            final data = doc.data();
            return _discoverRoomCard(context, doc.id, data, userId);
          },
        );
      },
    );
  }

  Widget _discoverRoomCard(
    BuildContext context,
    String roomId,
    Map<String, dynamic> data,
    String currentUserId,
  ) {
    final name = data['name']?.toString() ?? 'Untitled Room';
    final description = data['description']?.toString() ?? '';
    final memberIds = List<String>.from(data['memberIds'] ?? []);
    final memberCount = memberIds.length;
    final maxMembers = (data['maxMembers'] ?? 0) as int;
    final coverUrl = data['coverUrl']?.toString();

    final isFull = maxMembers > 0 && memberCount >= maxMembers;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color:
              isFull ? Colors.orange.withValues(alpha: 0.4) : const Color(0xFFEEEEEE),
          width: isFull ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            height: 56,
            width: 56,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: (coverUrl == null || coverUrl.isEmpty)
                  ? Icon(
                      Icons.people_alt_rounded,
                      color: AppColors.primaryDark,
                      size: 28,
                    )
                  : Image.network(
                      coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.people_alt_rounded,
                        color: AppColors.primaryDark,
                        size: 28,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textGrey,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      isFull
                          ? Icons.people_alt_rounded
                          : Icons.people_alt_outlined,
                      size: 11,
                      color: isFull ? Colors.orange : AppColors.textGrey,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      maxMembers > 0
                          ? '$memberCount / $maxMembers member${maxMembers == 1 ? '' : 's'}'
                          : '$memberCount member${memberCount == 1 ? '' : 's'}',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isFull ? Colors.orange : AppColors.textGrey,
                        fontWeight: isFull ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (isFull) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'FULL',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.orange,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 34,
            child: ElevatedButton(
              onPressed: isFull
                  ? null
                  : () => _joinRoom(context, roomId, currentUserId, name),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    isFull ? Colors.grey.shade300 : AppColors.primaryDark,
                foregroundColor: isFull ? Colors.grey.shade600 : Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                isFull ? 'Full' : 'Join',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _joinRoom(
    BuildContext context,
    String roomId,
    String currentUserId,
    String roomName,
  ) async {
    try {
      final roomDoc = await FirebaseFirestore.instance
          .collection('circles')
          .doc(roomId)
          .get();

      if (!roomDoc.exists) return;

      final data = roomDoc.data() ?? {};
      final memberIds = List<String>.from(data['memberIds'] ?? []);
      final maxMembers = (data['maxMembers'] ?? 0) as int;

      if (memberIds.contains(currentUserId)) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You are already a member'),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      if (maxMembers > 0 && memberIds.length >= maxMembers) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Room is full ($maxMembers/$maxMembers)'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      await FirebaseFirestore.instance
          .collection('circles')
          .doc(roomId)
          .update({
        'memberIds': FieldValue.arrayUnion([currentUserId]),
        'memberCount': FieldValue.increment(1),
      });

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Joined "$roomName"!',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppColors.primaryDark,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to join: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

// ============================================================
// CREATE ROOM PAGE — UniHub theme (blue)
// ============================================================
class CreateRoomPage extends StatefulWidget {
  const CreateRoomPage({super.key});

  @override
  State<CreateRoomPage> createState() => _CreateRoomPageState();
}

class _CreateRoomPageState extends State<CreateRoomPage> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _maxMembersController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final _searchController = TextEditingController();

  File? _coverFile;
  final ImagePicker _picker = ImagePicker();

  bool _isPublic = true;
  bool _isCreating = false;
  final List<String> _selectedMemberIds = [];
  String _searchQuery = '';

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _maxMembersController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 75,
        maxWidth: 1080,
      );
      if (picked != null) {
        setState(() => _coverFile = File(picked.path));
      }
    } catch (e) {
      _showSnack('Failed to pick image: $e', isError: true);
    }
  }

  Future<String?> _uploadCover(String uid) async {
    if (_coverFile == null) return null;
    try {
      final ref = FirebaseStorage.instance
          .ref()
          .child('circles')
          .child(uid)
          .child('${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putFile(_coverFile!);
      return await ref.getDownloadURL();
    } catch (e) {
      return null;
    }
  }

  Future<String> _generateUniqueCode() async {
    for (int i = 0; i < 10; i++) {
      final code = _generateInviteCode();
      final check = await FirebaseFirestore.instance
          .collection('circles')
          .where('inviteCode', isEqualTo: code)
          .limit(1)
          .get();
      if (check.docs.isEmpty) return code;
    }
    return _generateInviteCode();
  }

  Future<void> _createRoom() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() => _isCreating = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _showSnack('Please login', isError: true);
        return;
      }

      final maxMembers = int.tryParse(_maxMembersController.text.trim()) ?? 0;

      if (maxMembers > 0 && _selectedMemberIds.length + 1 > maxMembers) {
        _showSnack(
          'Selected members (${_selectedMemberIds.length + 1}) exceed limit ($maxMembers)',
          isError: true,
        );
        setState(() => _isCreating = false);
        return;
      }

      String myName = user.displayName ?? '';
      String? myPhoto = user.photoURL;
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (userDoc.exists) {
          myName = userDoc.data()?['name'] ?? myName;
          myPhoto = userDoc.data()?['photoUrl'] ?? myPhoto;
        }
      } catch (_) {}
      if (myName.isEmpty) {
        myName = user.email?.split('@').first ?? 'User';
      }

      String? coverUrl;
      if (_coverFile != null) {
        coverUrl = await _uploadCover(user.uid);
        if (coverUrl == null && mounted) {
          _showSnack('Failed to upload cover', isError: true);
          setState(() => _isCreating = false);
          return;
        }
      }

      final allMembers = {user.uid, ..._selectedMemberIds}.toList();
      final inviteCode = await _generateUniqueCode();

      await FirebaseFirestore.instance.collection('circles').add({
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'coverUrl': coverUrl,
        'creatorId': user.uid,
        'creatorName': myName,
        'creatorPhotoUrl': myPhoto,
        'adminIds': [user.uid],
        'memberIds': allMembers,
        'memberCount': allMembers.length,
        'maxMembers': maxMembers,
        'isPublic': _isPublic,
        'inviteCode': inviteCode,
        'lastMessage': '',
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderId': '',
        'unreadCount': {},
        'lastReadTimestamp': {},
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      _showSnack('Room created! Code: $inviteCode', isError: false);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  void _showSnack(String msg, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w500)),
        backgroundColor: isError ? Colors.redAccent : AppColors.primaryDark,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: AppColors.textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Create Room',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Room Cover (optional)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _isCreating ? null : _pickCover,
                  child: Container(
                    width: double.infinity,
                    height: _coverFile == null ? 140 : 200,
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFE0E0E0),
                        width: 1.5,
                      ),
                    ),
                    child: _coverFile == null
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.add_photo_alternate_rounded,
                                  color: AppColors.primaryDark,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Tap to add room cover',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textGrey,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          )
                        : Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(13),
                                child: Image.file(
                                  _coverFile!,
                                  width: double.infinity,
                                  height: 200,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: GestureDetector(
                                  onTap: () =>
                                      setState(() => _coverFile = null),
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Room Name',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nameController,
                  maxLength: 60,
                  textInputAction: TextInputAction.next,
                  decoration: _inputDecoration(
                    hint: 'e.g. UKM Study Group, Coding Club...',
                    showCounter: false,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Please enter room name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                const Text(
                  'Room Description',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 3,
                  maxLength: 300,
                  decoration: _inputDecoration(
                    hint: 'Describe what this room is about...',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Please enter description';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                const Text(
                  'Maximum Members',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Limit how many people can join. Leave empty for unlimited.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textGrey,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _maxMembersController,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: InputDecoration(
                    hintText: 'e.g. 10 (unlimited if empty)',
                    hintStyle: const TextStyle(
                      color: AppColors.textGrey,
                      fontSize: 13.5,
                    ),
                    filled: true,
                    fillColor: AppColors.inputFill,
                    counterText: '',
                    prefixIcon: const Icon(
                      Icons.groups_rounded,
                      color: AppColors.textGrey,
                      size: 20,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: AppColors.primary, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Privacy',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _privacyCard(
                        value: true,
                        label: 'Public',
                        subtitle: 'Anyone can join',
                        icon: Icons.public_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _privacyCard(
                        value: false,
                        label: 'Private',
                        subtitle: 'Only invited members',
                        icon: Icons.lock_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Text(
                      'Add Participants',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (_selectedMemberIds.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${_selectedMemberIds.length}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Search user by name or email',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textGrey,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchController,
                  onChanged: (v) =>
                      setState(() => _searchQuery = v.toLowerCase().trim()),
                  decoration: InputDecoration(
                    hintText: 'Search user...',
                    hintStyle: const TextStyle(
                      color: AppColors.textGrey,
                      fontSize: 13.5,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.textGrey,
                      size: 20,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded,
                                color: AppColors.textGrey, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: AppColors.inputFill,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: AppColors.primary, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (_selectedMemberIds.isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _selectedMemberIds
                        .map((uid) => _selectedChip(uid))
                        .toList(),
                  ),
                  const SizedBox(height: 10),
                ],
                Container(
                  constraints: const BoxConstraints(maxHeight: 260),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border:
                        Border.all(color: const Color(0xFFEEEEEE), width: 1),
                  ),
                  child: _userList(),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  height: 54,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isCreating ? null : _createRoom,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isCreating
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.group_add_rounded, size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Create Room',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _privacyCard({
    required bool value,
    required String label,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _isPublic == value;
    return GestureDetector(
      onTap: () => setState(() => _isPublic = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color:
              isSelected ? AppColors.primary.withValues(alpha: 0.10) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFE0E0E0),
            width: isSelected ? 2 : 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    color: isSelected ? Colors.white : AppColors.primaryDark,
                    size: 18,
                  ),
                ),
                const Spacer(),
                if (isSelected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: isSelected ? AppColors.primaryDark : AppColors.textDark,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textGrey,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _selectedChip(String uid) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (context, snapshot) {
        String name = 'User';
        if (snapshot.hasData && snapshot.data!.exists) {
          name = snapshot.data!.data()?['name']?.toString() ?? 'User';
        }
        return Container(
          padding: const EdgeInsets.only(left: 8, right: 4, top: 4, bottom: 4),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () {
                  setState(() => _selectedMemberIds.remove(uid));
                },
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _userList() {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return const SizedBox.shrink();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream:
          FirebaseFirestore.instance.collection('users').limit(50).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: CircularProgressIndicator(
                  color: AppColors.primary, strokeWidth: 2),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: Text(
                'No users found',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textGrey,
                ),
              ),
            ),
          );
        }

        final users = snapshot.data!.docs.where((doc) {
          if (doc.id == currentUser.uid) return false;
          if (_searchQuery.isEmpty) return true;
          final data = doc.data();
          final name = (data['name'] ?? '').toString().toLowerCase();
          final email = (data['email'] ?? '').toString().toLowerCase();
          return name.contains(_searchQuery) || email.contains(_searchQuery);
        }).toList();

        if (users.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: Text(
                'No user matches your search',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textGrey,
                ),
              ),
            ),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 6),
          itemCount: users.length,
          itemBuilder: (context, i) {
            final doc = users[i];
            final data = doc.data();
            final name = data['name']?.toString() ?? 'User';
            final email = data['email']?.toString() ?? '';
            final photoUrl = data['photoUrl']?.toString();
            final isSelected = _selectedMemberIds.contains(doc.id);

            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  setState(() {
                    if (isSelected) {
                      _selectedMemberIds.remove(doc.id);
                    } else {
                      _selectedMemberIds.add(doc.id);
                    }
                  });
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        height: 36,
                        width: 36,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: ClipOval(
                          child: (photoUrl == null || photoUrl.isEmpty)
                              ? Icon(
                                  Icons.person_rounded,
                                  color: AppColors.primaryDark,
                                  size: 20,
                                )
                              : Image.network(
                                  photoUrl,
                                  fit: BoxFit.cover,
                                  width: 36,
                                  height: 36,
                                  errorBuilder: (_, __, ___) => Icon(
                                    Icons.person_rounded,
                                    color: AppColors.primaryDark,
                                    size: 20,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textDark,
                              ),
                            ),
                            if (email.isNotEmpty)
                              Text(
                                email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textGrey,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        height: 22,
                        width: 22,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary
                              : Colors.transparent,
                          border: Border.all(
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.textGrey,
                            width: 2,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: isSelected
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 14,
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    bool showCounter = true,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: AppColors.textGrey,
        fontSize: 13.5,
      ),
      filled: true,
      fillColor: AppColors.inputFill,
      counterText: showCounter ? null : '',
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }
}

// ============================================================
// CIRCLE ROOM CHAT PAGE — UniHub theme (blue)
// ============================================================
class CircleRoomChatPage extends StatefulWidget {
  final String roomId;
  final String roomName;

  const CircleRoomChatPage({
    super.key,
    required this.roomId,
    required this.roomName,
  });

  @override
  State<CircleRoomChatPage> createState() => _CircleRoomChatPageState();
}

class _CircleRoomChatPageState extends State<CircleRoomChatPage> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    // Jangan papar notif untuk circle yang sedang dibuka
    PushNotifications.activeCircleId = widget.roomId;
    // Buang notif circle ni dari status bar (& badge icon app)
    PushNotifications.clearNotificationsFor(widget.roomId);
    _markAsRead();
  }

  @override
  void dispose() {
    if (PushNotifications.activeCircleId == widget.roomId) {
      PushNotifications.activeCircleId = null;
    }
    _messageController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _markAsRead() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .update({
        'lastReadTimestamp.${user.uid}': FieldValue.serverTimestamp(),
        'unreadCount.${user.uid}': 0,
      });
    } catch (_) {}
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isSending = true);

    try {
      String senderName = user.email?.split('@').first ?? 'User';
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists && doc.data()?['name'] != null) {
          senderName = doc.data()!['name'].toString();
        }
      } catch (_) {}

      await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .collection('messages')
          .add({
        'senderId': user.uid,
        'senderName': senderName,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });

      final roomDoc = await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .get();

      final memberIds = List<String>.from(roomDoc.data()?['memberIds'] ?? []);

      final Map<String, dynamic> unreadUpdate = {};
      for (final uid in memberIds) {
        if (uid != user.uid) {
          unreadUpdate['unreadCount.$uid'] = FieldValue.increment(1);
        }
      }

      await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .update({
        'lastMessage': '$senderName: $text',
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderId': user.uid,
        'lastReadTimestamp.${user.uid}': FieldValue.serverTimestamp(),
        'unreadCount.${user.uid}': 0,
        ...unreadUpdate,
      });

      _messageController.clear();
      _focusNode.requestFocus();

      Future.delayed(const Duration(milliseconds: 100), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _showGroupInfo() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _GroupInfoSheet(
        roomId: widget.roomId,
        roomName: widget.roomName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('circles')
              .doc(widget.roomId)
              .snapshots(),
          builder: (context, snapshot) {
            final data = snapshot.data?.data() ?? {};
            final memberCount = (data['memberCount'] ?? 0) as int;
            final maxMembers = (data['maxMembers'] ?? 0) as int;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.roomName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text(
                  maxMembers > 0
                      ? '$memberCount / $maxMembers members'
                      : '$memberCount member${memberCount == 1 ? '' : 's'}',
                  style: const TextStyle(
                    color: AppColors.textGrey,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          IconButton(
            tooltip: 'Group info',
            icon: const Icon(
              Icons.info_outline_rounded,
              color: AppColors.textDark,
              size: 24,
            ),
            onPressed: _showGroupInfo,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('circles')
                  .doc(widget.roomId)
                  .collection('messages')
                  .orderBy('createdAt', descending: false)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return _emptyChat();
                }

                final messages = snapshot.data!.docs;

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (_scrollController.hasClients) {
                    _scrollController.jumpTo(
                      _scrollController.position.maxScrollExtent,
                    );
                  }
                });

                return ListView.builder(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final data = messages[i].data();
                    final isMe = data['senderId'] == user?.uid;
                    return _messageBubble(data, isMe);
                  },
                );
              },
            ),
          ),
          Container(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 10,
              bottom: MediaQuery.of(context).viewInsets.bottom + 10,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: TextField(
                      controller: _messageController,
                      focusNode: _focusNode,
                      maxLines: 4,
                      minLines: 1,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      style: const TextStyle(
                        fontSize: 14.5,
                        color: AppColors.textDark,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Type a message...',
                        hintStyle: TextStyle(
                          color: AppColors.textGrey,
                          fontSize: 14,
                        ),
                        border: InputBorder.none,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        filled: false,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _isSending ? null : _sendMessage,
                  child: Container(
                    height: 46,
                    width: 46,
                    decoration: BoxDecoration(
                      color: _isSending
                          ? AppColors.primary.withValues(alpha: 0.5)
                          : AppColors.primaryDark,
                      shape: BoxShape.circle,
                    ),
                    child: _isSending
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _messageBubble(Map<String, dynamic> data, bool isMe) {
    final text = data['text']?.toString() ?? '';
    final senderName = data['senderName']?.toString() ?? '';
    final senderId = data['senderId']?.toString() ?? '';
    final createdAt = data['createdAt'] as Timestamp?;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe && senderId.isNotEmpty) ...[
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => UserProfileView(userId: senderId),
                  ),
                );
              },
              child: Container(
                height: 32,
                width: 32,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: ClipOval(
                  child: _UserAvatar(userId: senderId, size: 32),
                ),
              ),
            ),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isMe && senderName.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 3),
                    child: Text(
                      senderName,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textGrey,
                      ),
                    ),
                  ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isMe ? AppColors.primaryDark : Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isMe ? 18 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 18),
                    ),
                    border: isMe
                        ? null
                        : Border.all(
                            color: const Color(0xFFEEEEEE),
                            width: 1,
                          ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        text,
                        style: TextStyle(
                          fontSize: 14,
                          color: isMe ? Colors.white : AppColors.textDark,
                          height: 1.4,
                        ),
                      ),
                      if (createdAt != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          _timeShort(createdAt.toDate()),
                          style: TextStyle(
                            fontSize: 10,
                            color: isMe
                                ? Colors.white.withValues(alpha: 0.75)
                                : AppColors.textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyChat() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 80,
              width: 80,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.forum_rounded,
                size: 40,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Start the conversation!',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Say hi to everyone in this room.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textGrey,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// GROUP INFO SHEET — UniHub theme (blue)
// ============================================================
class _GroupInfoSheet extends StatefulWidget {
  final String roomId;
  final String roomName;

  const _GroupInfoSheet({
    required this.roomId,
    required this.roomName,
  });

  @override
  State<_GroupInfoSheet> createState() => _GroupInfoSheetState();
}

class _GroupInfoSheetState extends State<_GroupInfoSheet> {
  bool _isUpdating = false;

  void _editGroup(Map<String, dynamic> data) {
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditRoomPage(
          roomId: widget.roomId,
          initialName: data['name']?.toString() ?? '',
          initialDescription: data['description']?.toString() ?? '',
          initialCoverUrl: data['coverUrl']?.toString(),
          initialIsPublic: (data['isPublic'] ?? true) == true,
          initialMaxMembers: (data['maxMembers'] ?? 0) as int,
        ),
      ),
    );
  }

  Future<void> _deleteGroup() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: Colors.redAccent, size: 24),
            SizedBox(width: 8),
            Text(
              'Delete Room',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Delete "${widget.roomName}"?\n\nAll messages and members will be removed. This action cannot be undone.',
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textGrey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final roomName = widget.roomName;

    setState(() => _isUpdating = true);

    try {
      await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .delete();

      if (!mounted) return;
      navigator.pop();

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '"$roomName" deleted',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppColors.primaryDark,
          behavior: SnackBarBehavior.floating,
        ),
      );

      Future.delayed(const Duration(milliseconds: 150), () {
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MyCirclePage()),
          (route) => route.isFirst,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUpdating = false);

      messenger.showSnackBar(
        SnackBar(
          content: Text('Failed: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _leaveRoom(String currentUserId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: Colors.orange, size: 24),
            SizedBox(width: 8),
            Text(
              'Leave Room',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Leave "${widget.roomName}"?\n\nYou can rejoin later if room is not full.',
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textGrey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Leave'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final roomName = widget.roomName;

    setState(() => _isUpdating = true);

    try {
      await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .update({
        'memberIds': FieldValue.arrayRemove([currentUserId]),
        'memberCount': FieldValue.increment(-1),
        'unreadCount.$currentUserId': FieldValue.delete(),
        'lastReadTimestamp.$currentUserId': FieldValue.delete(),
      });

      if (!mounted) return;
      navigator.pop();

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Left "$roomName"',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );

      Future.delayed(const Duration(milliseconds: 150), () {
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MyCirclePage()),
          (route) => route.isFirst,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUpdating = false);

      messenger.showSnackBar(
        SnackBar(
          content: Text('Failed to leave: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Code "$code" copied'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _promoteToAdmin(String uid, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            Icon(Icons.admin_panel_settings_rounded,
                color: AppColors.primaryDark, size: 24),
            const SizedBox(width: 8),
            const Text(
              'Make Admin',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Make $name an admin of this room?\n\nAdmins can edit room, delete room and manage members.',
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textGrey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Make Admin'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .update({
        'adminIds': FieldValue.arrayUnion([uid]),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$name is now an admin'),
          backgroundColor: AppColors.primaryDark,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _demoteAdmin(String uid, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(Icons.remove_moderator_rounded,
                color: Colors.orange, size: 24),
            SizedBox(width: 8),
            Text(
              'Remove Admin',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Remove admin privileges from $name?',
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textGrey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .update({
        'adminIds': FieldValue.arrayRemove([uid]),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$name is no longer admin'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('circles')
            .doc(widget.roomId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }

          final data = snapshot.data!.data() ?? {};
          final name = data['name']?.toString() ?? widget.roomName;
          final description = data['description']?.toString() ?? '';
          final coverUrl = data['coverUrl']?.toString();
          final memberIds = List<String>.from(data['memberIds'] ?? []);
          final memberCount = memberIds.length;
          final maxMembers = (data['maxMembers'] ?? 0) as int;
          final creatorId = data['creatorId']?.toString();
          final adminIds = List<String>.from(data['adminIds'] ?? [creatorId]);
          final inviteCode = data['inviteCode']?.toString() ?? '------';
          final isPublic = (data['isPublic'] ?? true) == true;
          final isAdmin =
              currentUser != null && adminIds.contains(currentUser.uid);
          final isOwner = currentUser != null && currentUser.uid == creatorId;

          return Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                height: 4,
                width: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        child: Row(
                          children: [
                            Container(
                              height: 64,
                              width: 64,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: (coverUrl == null || coverUrl.isEmpty)
                                    ? Icon(
                                        Icons.people_alt_rounded,
                                        color: AppColors.primaryDark,
                                        size: 32,
                                      )
                                    : Image.network(
                                        coverUrl,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Icon(
                                          Icons.people_alt_rounded,
                                          color: AppColors.primaryDark,
                                          size: 32,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.textDark,
                                          ),
                                        ),
                                      ),
                                      if (isAdmin) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary
                                                .withValues(alpha: 0.15),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            'ADMIN',
                                            style: TextStyle(
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primaryDark,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(
                                        isPublic
                                            ? Icons.public_rounded
                                            : Icons.lock_rounded,
                                        size: 12,
                                        color: AppColors.textGrey,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        isPublic ? 'Public' : 'Private',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textGrey,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      const Icon(
                                        Icons.people_alt_outlined,
                                        size: 12,
                                        color: AppColors.textGrey,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        maxMembers > 0
                                            ? '$memberCount / $maxMembers'
                                            : '$memberCount member${memberCount == 1 ? '' : 's'}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textGrey,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (description.isNotEmpty) ...[
                                    const SizedBox(height: 6),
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
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isAdmin) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Invite Code',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textDark,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Share this code so others can join',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textGrey,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.primary.withValues(alpha: 0.3),
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        inviteCode,
                                        style: TextStyle(
                                          fontSize: 26,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 8,
                                          color: AppColors.primaryDark,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Copy code',
                                      icon: Icon(
                                        Icons.copy_rounded,
                                        color: AppColors.primaryDark,
                                        size: 22,
                                      ),
                                      onPressed: () => _copyCode(inviteCode),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (isAdmin) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Admin Actions',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textDark,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _adminActionButton(
                                      icon: Icons.edit_rounded,
                                      label: 'Edit Room',
                                      color: AppColors.primaryDark,
                                      onTap: () => _editGroup(data),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _adminActionButton(
                                      icon: Icons.delete_outline_rounded,
                                      label: 'Delete',
                                      color: Colors.redAccent,
                                      onTap: _isUpdating ? null : _deleteGroup,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (!isOwner && currentUser != null) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _isUpdating
                                  ? null
                                  : () => _leaveRoom(currentUser.uid),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 14, horizontal: 16),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.orange.withValues(alpha: 0.3),
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.logout_rounded,
                                      color: Colors.orange,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Leave Room',
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.orange,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          const Text(
                                            'You will be removed from this room',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: AppColors.textGrey,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_isUpdating)
                                      const SizedBox(
                                        height: 16,
                                        width: 16,
                                        child: CircularProgressIndicator(
                                          color: Colors.orange,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    else
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: Colors.orange.withValues(alpha: 0.7),
                                        size: 20,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                        child: Row(
                          children: [
                            const Text(
                              'Members',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textDark,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              maxMembers > 0
                                  ? '$memberCount / $maxMembers'
                                  : '$memberCount',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textGrey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ...memberIds.map((uid) {
                        final isThisUserOwner = uid == creatorId;
                        final isThisUserAdmin = adminIds.contains(uid);
                        return _memberTile(
                          uid: uid,
                          isOwner: isThisUserOwner,
                          isThisUserAdmin: isThisUserAdmin,
                          isCurrentUserAdmin: isAdmin,
                          currentUserId: currentUser?.uid,
                        );
                      }),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _adminActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: color.withValues(alpha: 0.3),
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _memberTile({
    required String uid,
    required bool isOwner,
    required bool isThisUserAdmin,
    required bool isCurrentUserAdmin,
    required String? currentUserId,
  }) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream:
          FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};
        final name = data['name']?.toString() ?? 'User';
        final email = data['email']?.toString() ?? '';
        final photo = data['photoUrl']?.toString();
        final isMe = uid == currentUserId;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => UserProfileView(userId: uid),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      height: 44,
                      width: 44,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: ClipOval(
                        child: (photo == null || photo.isEmpty)
                            ? Icon(
                                Icons.person_rounded,
                                color: AppColors.primaryDark,
                                size: 24,
                              )
                            : Image.network(
                                photo,
                                fit: BoxFit.cover,
                                width: 44,
                                height: 44,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.person_rounded,
                                  color: AppColors.primaryDark,
                                  size: 24,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ),
                              if (isMe) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color:
                                        AppColors.primaryDark.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'YOU',
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryDark,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                              if (isThisUserAdmin) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    isOwner ? 'OWNER' : 'ADMIN',
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryDark,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textGrey,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (isCurrentUserAdmin && !isMe && !isOwner)
                      PopupMenuButton<String>(
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          color: AppColors.textGrey,
                          size: 20,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (value) {
                          if (value == 'promote') {
                            _promoteToAdmin(uid, name);
                          } else if (value == 'demote') {
                            _demoteAdmin(uid, name);
                          }
                        },
                        itemBuilder: (context) => [
                          if (!isThisUserAdmin)
                            PopupMenuItem(
                              value: 'promote',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.admin_panel_settings_rounded,
                                    color: AppColors.primaryDark,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  const Text('Make Admin'),
                                ],
                              ),
                            ),
                          if (isThisUserAdmin)
                            const PopupMenuItem(
                              value: 'demote',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.remove_moderator_rounded,
                                    color: Colors.orange,
                                    size: 18,
                                  ),
                                  SizedBox(width: 10),
                                  Text('Remove Admin'),
                                ],
                              ),
                            ),
                        ],
                      )
                    else
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textGrey,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================
// EDIT ROOM PAGE — UniHub theme (blue)
// ============================================================
class EditRoomPage extends StatefulWidget {
  final String roomId;
  final String initialName;
  final String initialDescription;
  final String? initialCoverUrl;
  final bool initialIsPublic;
  final int initialMaxMembers;

  const EditRoomPage({
    super.key,
    required this.roomId,
    required this.initialName,
    required this.initialDescription,
    this.initialCoverUrl,
    required this.initialIsPublic,
    required this.initialMaxMembers,
  });

  @override
  State<EditRoomPage> createState() => _EditRoomPageState();
}

class _EditRoomPageState extends State<EditRoomPage> {
  late TextEditingController _nameController;
  late TextEditingController _descriptionController;
  late TextEditingController _maxMembersController;
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  File? _newCoverFile;
  String? _existingCoverUrl;
  bool _isPublic = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _descriptionController =
        TextEditingController(text: widget.initialDescription);
    _maxMembersController = TextEditingController(
      text: widget.initialMaxMembers > 0
          ? widget.initialMaxMembers.toString()
          : '',
    );
    _existingCoverUrl = widget.initialCoverUrl;
    _isPublic = widget.initialIsPublic;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _maxMembersController.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 75,
        maxWidth: 1080,
      );
      if (picked != null) {
        setState(() => _newCoverFile = File(picked.path));
      }
    } catch (e) {
      _showSnack('Failed to pick image: $e', isError: true);
    }
  }

  Future<String?> _uploadCover() async {
    if (_newCoverFile == null) return _existingCoverUrl;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return _existingCoverUrl;

      final ref = FirebaseStorage.instance
          .ref()
          .child('circles')
          .child(user.uid)
          .child('${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putFile(_newCoverFile!);
      return await ref.getDownloadURL();
    } catch (e) {
      return _existingCoverUrl;
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() => _isSaving = true);

    try {
      String? coverUrl = _existingCoverUrl;
      if (_newCoverFile != null) {
        coverUrl = await _uploadCover();
      }

      final maxMembers = int.tryParse(_maxMembersController.text.trim()) ?? 0;

      final roomDoc = await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .get();

      final currentMembers =
          List<String>.from(roomDoc.data()?['memberIds'] ?? []);

      if (maxMembers > 0 && currentMembers.length > maxMembers) {
        if (!mounted) return;
        _showSnack(
          'Cannot set limit below current members (${currentMembers.length})',
          isError: true,
        );
        setState(() => _isSaving = false);
        return;
      }

      await FirebaseFirestore.instance
          .collection('circles')
          .doc(widget.roomId)
          .update({
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'coverUrl': coverUrl,
        'isPublic': _isPublic,
        'maxMembers': maxMembers,
      });

      if (!mounted) return;
      _showSnack('Room updated!', isError: false);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w500)),
        backgroundColor: isError ? Colors.redAccent : AppColors.primaryDark,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasCover = _newCoverFile != null ||
        (_existingCoverUrl != null && _existingCoverUrl!.isNotEmpty);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: AppColors.textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit Room',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Room Cover',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _isSaving ? null : _pickCover,
                  child: Container(
                    width: double.infinity,
                    height: hasCover ? 200 : 140,
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFE0E0E0),
                        width: 1.5,
                      ),
                    ),
                    child: !hasCover
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.add_photo_alternate_rounded,
                                  color: AppColors.primaryDark,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Tap to add room cover',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textGrey,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          )
                        : Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(13),
                                child: _newCoverFile != null
                                    ? Image.file(
                                        _newCoverFile!,
                                        width: double.infinity,
                                        height: 200,
                                        fit: BoxFit.cover,
                                      )
                                    : Image.network(
                                        _existingCoverUrl!,
                                        width: double.infinity,
                                        height: 200,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          color: AppColors.inputFill,
                                          child: const Icon(
                                            Icons.broken_image_outlined,
                                            color: AppColors.textGrey,
                                            size: 48,
                                          ),
                                        ),
                                      ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _newCoverFile = null;
                                    _existingCoverUrl = null;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Room Name',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nameController,
                  maxLength: 60,
                  decoration: _inputDecoration(
                    hint: 'Room name',
                    showCounter: false,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Please enter room name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                const Text(
                  'Description',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 3,
                  maxLength: 300,
                  decoration: _inputDecoration(
                    hint: 'Room description',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Please enter description';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                const Text(
                  'Maximum Members',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Limit how many people can join. Leave empty for unlimited.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textGrey,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _maxMembersController,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: InputDecoration(
                    hintText: 'e.g. 10 (unlimited if empty)',
                    hintStyle: const TextStyle(
                      color: AppColors.textGrey,
                      fontSize: 13.5,
                    ),
                    filled: true,
                    fillColor: AppColors.inputFill,
                    counterText: '',
                    prefixIcon: const Icon(
                      Icons.groups_rounded,
                      color: AppColors.textGrey,
                      size: 20,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: AppColors.primary, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Privacy',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _privacyCard(
                        value: true,
                        label: 'Public',
                        subtitle: 'Anyone can join',
                        icon: Icons.public_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _privacyCard(
                        value: false,
                        label: 'Private',
                        subtitle: 'Only invited members',
                        icon: Icons.lock_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                SizedBox(
                  height: 54,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.save_rounded, size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Save Changes',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _privacyCard({
    required bool value,
    required String label,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _isPublic == value;
    return GestureDetector(
      onTap: () => setState(() => _isPublic = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color:
              isSelected ? AppColors.primary.withValues(alpha: 0.10) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFE0E0E0),
            width: isSelected ? 2 : 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    color: isSelected ? Colors.white : AppColors.primaryDark,
                    size: 18,
                  ),
                ),
                const Spacer(),
                if (isSelected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: isSelected ? AppColors.primaryDark : AppColors.textDark,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textGrey,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    bool showCounter = true,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: AppColors.textGrey,
        fontSize: 13.5,
      ),
      filled: true,
      fillColor: AppColors.inputFill,
      counterText: showCounter ? null : '',
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }
}

// ============================================================
// USER AVATAR HELPER
// ============================================================
class _UserAvatar extends StatelessWidget {
  final String userId;
  final double size;

  const _UserAvatar({
    required this.userId,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(userId).get(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};
        final photo = data['photoUrl']?.toString();

        if (photo == null || photo.isEmpty) {
          return Container(
            color: AppColors.primary.withValues(alpha: 0.15),
            alignment: Alignment.center,
            child: Icon(
              Icons.person_rounded,
              color: AppColors.primaryDark,
              size: size * 0.55,
            ),
          );
        }

        return Image.network(
          photo,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: AppColors.primary.withValues(alpha: 0.15),
            alignment: Alignment.center,
            child: Icon(
              Icons.person_rounded,
              color: AppColors.primaryDark,
              size: size * 0.55,
            ),
          ),
        );
      },
    );
  }
}

// ==================== HELPERS ====================
String _timeAgo(DateTime date) {
  final now = DateTime.now();
  final diff = now.difference(date);

  if (diff.inSeconds < 60) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w';
  if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo';
  return '${(diff.inDays / 365).floor()}y';
}

String _timeShort(DateTime date) {
  final h = date.hour.toString().padLeft(2, '0');
  final m = date.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

Widget _emptyState({
  required IconData icon,
  required String message,
  required Color color,
}) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            height: 80,
            width: 80,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 40, color: color),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textGrey,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    ),
  );
}
