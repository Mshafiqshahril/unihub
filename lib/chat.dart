import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'colors.dart';
import 'report_dialog.dart';
import 'push_notifications.dart';

// ==================== CHAT LIST PAGE ====================
class ChatListPage extends StatefulWidget {
  const ChatListPage({super.key});

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  bool _isSelectMode = false;
  final Set<String> _selectedChatIds = {};

  void _toggleSelectMode() {
    setState(() {
      _isSelectMode = !_isSelectMode;
      if (!_isSelectMode) _selectedChatIds.clear();
    });
  }

  void _toggleChatSelection(String chatId) {
    setState(() {
      if (_selectedChatIds.contains(chatId)) {
        _selectedChatIds.remove(chatId);
      } else {
        _selectedChatIds.add(chatId);
      }
    });
  }

  void _selectAll(List<String> allChatIds) {
    setState(() {
      if (_selectedChatIds.length == allChatIds.length) {
        _selectedChatIds.clear();
      } else {
        _selectedChatIds.clear();
        _selectedChatIds.addAll(allChatIds);
      }
    });
  }

  Future<void> _deleteSelectedChats() async {
    if (_selectedChatIds.isEmpty) return;

    final count = _selectedChatIds.length;

    final confirmed = await showDialog<bool>(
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
              'Delete Chats',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Delete $count chat${count == 1 ? '' : 's'}?\n\n'
          'This will remove the chat from your list.',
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

    if (confirmed != true) return;

    try {
      for (final chatId in _selectedChatIds) {
        try {
          await FirebaseFirestore.instance
              .collection('chats')
              .doc(chatId)
              .delete();
        } catch (_) {}
      }

      if (!mounted) return;

      setState(() {
        _selectedChatIds.clear();
        _isSelectMode = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count chat${count == 1 ? '' : 's'} deleted',
            style: const TextStyle(fontWeight: FontWeight.w500),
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
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
        leading: _isSelectMode
            ? IconButton(
                icon:
                    const Icon(Icons.close_rounded, color: AppColors.textDark),
                onPressed: _toggleSelectMode,
              )
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded,
                    color: AppColors.textDark),
                onPressed: () => Navigator.pop(context),
              ),
        title: Text(
          _isSelectMode ? '${_selectedChatIds.length} selected' : 'Messages',
          style: const TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          if (!_isSelectMode)
            IconButton(
              icon: const Icon(Icons.edit_outlined,
                  color: AppColors.textDark, size: 22),
              tooltip: 'Select',
              onPressed: _toggleSelectMode,
            ),
          if (_isSelectMode && _selectedChatIds.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded,
                  color: Colors.redAccent, size: 24),
              tooltip: 'Delete',
              onPressed: _deleteSelectedChats,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: user == null
          ? const Center(child: Text('Please login'))
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('chats')
                  .where('participants', arrayContains: user.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }

                if (snapshot.hasError) {
                  return _errorState(snapshot.error.toString());
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return _emptyState();
                }

                final docs = snapshot.data!.docs.toList();
                docs.sort((a, b) {
                  final aData = a.data();
                  final bData = b.data();
                  final aTime =
                      (aData['lastMessageAt'] as Timestamp?)?.toDate() ??
                          DateTime.fromMillisecondsSinceEpoch(0);
                  final bTime =
                      (bData['lastMessageAt'] as Timestamp?)?.toDate() ??
                          DateTime.fromMillisecondsSinceEpoch(0);
                  return bTime.compareTo(aTime);
                });

                final allChatIds = docs.map((d) => d.id).toList();
                final allSelected =
                    _selectedChatIds.length == allChatIds.length &&
                        allChatIds.isNotEmpty;

                return Column(
                  children: [
                    if (_isSelectMode)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        color: AppColors.primary.withValues(alpha: 0.05),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: () => _selectAll(allChatIds),
                              child: Row(
                                children: [
                                  Container(
                                    height: 22,
                                    width: 22,
                                    decoration: BoxDecoration(
                                      color: allSelected
                                          ? AppColors.primary
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: allSelected
                                            ? AppColors.primary
                                            : AppColors.textGrey,
                                        width: 2,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: allSelected
                                        ? const Icon(
                                            Icons.check_rounded,
                                            color: Colors.white,
                                            size: 16,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 10),
                                  const Text(
                                    'Select All',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            if (_selectedChatIds.isNotEmpty)
                              Text(
                                '${_selectedChatIds.length} of ${allChatIds.length}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textGrey,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: ListView.builder(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: docs.length,
                        itemBuilder: (context, i) {
                          final doc = docs[i];
                          final data = doc.data();
                          final isSelected = _selectedChatIds.contains(doc.id);
                          return _chatTile(
                            context,
                            doc.id,
                            data,
                            user.uid,
                            isSelected,
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _chatTile(
    BuildContext context,
    String chatId,
    Map<String, dynamic> data,
    String currentUid,
    bool isSelected,
  ) {
    final participants = List<String>.from(data['participants'] ?? []);
    final otherUid = participants.firstWhere(
      (id) => id != currentUid,
      orElse: () => '',
    );

    final names = Map<String, dynamic>.from(data['participantNames'] ?? {});
    final photos = Map<String, dynamic>.from(data['participantPhotos'] ?? {});
    final fallbackName = names[otherUid]?.toString() ?? '';
    final fallbackPhoto = photos[otherUid]?.toString();
    final lastMessage = data['lastMessage']?.toString() ?? '';
    final lastMessageAt = data['lastMessageAt'] as Timestamp?;
    final unreadCount =
        Map<String, dynamic>.from(data['unreadCount'] ?? {})[currentUid] ?? 0;
    final productId = data['productId']?.toString();

    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future:
          FirebaseFirestore.instance.collection('users').doc(otherUid).get(),
      builder: (context, userSnap) {
        String displayName = fallbackName;
        String? displayPhoto = fallbackPhoto;

        if (userSnap.hasData && userSnap.data!.exists) {
          final uData = userSnap.data!.data() ?? {};
          final freshName = uData['name']?.toString();
          final freshPhoto = uData['photoUrl']?.toString();

          if (freshName != null && freshName.isNotEmpty) {
            displayName = freshName;
          }
          if (freshPhoto != null && freshPhoto.isNotEmpty) {
            displayPhoto = freshPhoto;
          }
        }

        if (displayName.isEmpty || displayName == 'User') {
          final email = userSnap.data?.data()?['email']?.toString();
          if (email != null && email.contains('@')) {
            displayName = email.split('@').first;
          } else {
            displayName = 'User';
          }
        }

        return Material(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.08)
              : Colors.transparent,
          child: InkWell(
            onTap: () {
              if (_isSelectMode) {
                _toggleChatSelection(chatId);
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatRoomPage(
                      chatId: chatId,
                      otherUserId: otherUid,
                      otherUserName: displayName,
                      otherUserPhoto: displayPhoto,
                      productId: productId,
                    ),
                  ),
                );
              }
            },
            onLongPress: () {
              if (!_isSelectMode) {
                setState(() {
                  _isSelectMode = true;
                  _selectedChatIds.add(chatId);
                });
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  if (_isSelectMode)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Container(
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
                                size: 16,
                              )
                            : null,
                      ),
                    ),
                  Stack(
                    children: [
                      Container(
                        height: 52,
                        width: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.primary.withValues(alpha: 0.15),
                        ),
                        child: ClipOval(
                          child: (displayPhoto == null || displayPhoto.isEmpty)
                              ? const Icon(
                                  Icons.person_rounded,
                                  color: AppColors.primaryDark,
                                  size: 30,
                                )
                              : Image.network(
                                  displayPhoto,
                                  fit: BoxFit.cover,
                                  width: 52,
                                  height: 52,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.person_rounded,
                                    color: AppColors.primaryDark,
                                    size: 30,
                                  ),
                                ),
                        ),
                      ),
                      if (unreadCount > 0 && !_isSelectMode)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(
                              minWidth: 18,
                              minHeight: 18,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.redAccent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 2,
                              ),
                            ),
                            child: Text(
                              unreadCount > 9 ? '9+' : '$unreadCount',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: unreadCount > 0
                                ? FontWeight.bold
                                : FontWeight.w600,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lastMessage.isEmpty
                              ? 'Start a conversation'
                              : lastMessage.replaceAll('\n', ' '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: unreadCount > 0
                                ? AppColors.textDark
                                : AppColors.textGrey,
                            fontWeight: unreadCount > 0
                                ? FontWeight.w500
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (lastMessageAt != null)
                        Text(
                          _timeAgo(lastMessageAt.toDate()),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      const SizedBox(height: 6),
                      if (!_isSelectMode)
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textGrey,
                          size: 20,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 90,
              width: 90,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 44,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'No messages yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Start chatting with sellers by tapping "Contact Seller"',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textGrey,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: Colors.redAccent, size: 40),
            const SizedBox(height: 12),
            const Text(
              'Unable to load messages',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textGrey,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== CHAT ROOM PAGE ====================
class ChatRoomPage extends StatefulWidget {
  final String chatId;
  final String otherUserId;
  final String otherUserName;
  final String? otherUserPhoto;
  final String? productId;

  const ChatRoomPage({
    super.key,
    required this.chatId,
    required this.otherUserId,
    required this.otherUserName,
    this.otherUserPhoto,
    this.productId,
  });

  @override
  State<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends State<ChatRoomPage> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  bool _isSending = false;

  String _displayName = '';
  String? _displayPhoto;

  @override
  void initState() {
    super.initState();
    _displayName = widget.otherUserName;
    _displayPhoto = widget.otherUserPhoto;
    // Jangan papar notif untuk chat yang sedang dibuka
    PushNotifications.activeChatId = widget.chatId;
    // Buang notif chat ni dari status bar (& badge icon app)
    PushNotifications.clearNotificationsFor(widget.chatId);
    _markAsRead();
    _loadOtherUser();
    _checkProductSold();
  }

  Future<void> _checkProductSold() async {
    final productId = widget.productId;
    if (productId == null || productId.isEmpty) return;

    try {
      final productDoc = await FirebaseFirestore.instance
          .collection('products')
          .doc(productId)
          .get();

      if (!productDoc.exists) {
        final existingSystemMsg = await FirebaseFirestore.instance
            .collection('chats')
            .doc(widget.chatId)
            .collection('messages')
            .where('type', isEqualTo: 'system')
            .limit(1)
            .get();

        if (existingSystemMsg.docs.isEmpty) {
          await FirebaseFirestore.instance
              .collection('chats')
              .doc(widget.chatId)
              .collection('messages')
              .add({
            'senderId': 'system',
            'senderName': 'System',
            'text': 'This item has been sold! Thank you for your interest.',
            'type': 'system',
            'createdAt': FieldValue.serverTimestamp(),
          });

          await FirebaseFirestore.instance
              .collection('chats')
              .doc(widget.chatId)
              .update({
            'lastMessage': 'This item has been sold!',
            'lastMessageAt': FieldValue.serverTimestamp(),
            'lastSenderId': 'system',
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _loadOtherUser() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.otherUserId)
          .get();
      if (doc.exists) {
        final data = doc.data() ?? {};
        final name = data['name']?.toString();
        final photo = data['photoUrl']?.toString();

        if (mounted) {
          setState(() {
            if (name != null && name.isNotEmpty) _displayName = name;
            if (photo != null && photo.isNotEmpty) _displayPhoto = photo;
          });
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    if (PushNotifications.activeChatId == widget.chatId) {
      PushNotifications.activeChatId = null;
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
          .collection('chats')
          .doc(widget.chatId)
          .update({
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
          .collection('chats')
          .doc(widget.chatId)
          .collection('messages')
          .add({
        'senderId': user.uid,
        'senderName': senderName,
        'text': text,
        'type': 'text',
        'createdAt': FieldValue.serverTimestamp(),
      });

      await FirebaseFirestore.instance
          .collection('chats')
          .doc(widget.chatId)
          .update({
        'lastMessage': text,
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderId': user.uid,
        'unreadCount.${widget.otherUserId}': FieldValue.increment(1),
        'unreadCount.${user.uid}': 0,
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

  void _openUserProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserProfileView(userId: widget.otherUserId),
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
        titleSpacing: 0,
        title: InkWell(
          onTap: _openUserProfile,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                Container(
                  height: 38,
                  width: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary.withValues(alpha: 0.15),
                  ),
                  child: ClipOval(
                    child: (_displayPhoto == null || _displayPhoto!.isEmpty)
                        ? const Icon(
                            Icons.person_rounded,
                            color: AppColors.primaryDark,
                            size: 22,
                          )
                        : Image.network(
                            _displayPhoto!,
                            fit: BoxFit.cover,
                            width: 38,
                            height: 38,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.person_rounded,
                              color: AppColors.primaryDark,
                              size: 22,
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
                        _displayName.isEmpty ? 'User' : _displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textDark,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const Text(
                        'Tap to view profile',
                        style: TextStyle(
                          color: AppColors.textGrey,
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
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
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('chats')
                  .doc(widget.chatId)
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
                    final type = data['type']?.toString() ?? 'text';
                    final isMe = data['senderId'] == user?.uid;

                    if (type == 'system') {
                      return _systemMessage(data);
                    }

                    if (type == 'product_inquiry') {
                      return _productInquiryBubble(data, isMe);
                    }

                    if (type == 'lostfound_inquiry') {
                      return _lostFoundInquiryBubble(data, isMe);
                    }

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
                          : AppColors.primary,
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
    final createdAt = data['createdAt'] as Timestamp?;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isMe ? AppColors.primary : Colors.white,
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
          ),
        ],
      ),
    );
  }

  // ============================================================
  // MARKETPLACE CARD — gambar di atas, nama, penerangan, harga
  // ============================================================
  Widget _productInquiryBubble(Map<String, dynamic> data, bool isMe) {
    final text = data['text']?.toString() ?? '';
    final createdAt = data['createdAt'] as Timestamp?;
    final productImage = data['productImage']?.toString() ?? '';
    final productTitle = data['productTitle']?.toString() ?? '';
    final productPrice = data['productPrice']?.toString() ?? '';
    final productCondition = data['productCondition']?.toString() ?? '';
    final productDescription = data['productDescription']?.toString() ?? '';

    Color chipColor;
    switch (productCondition) {
      case 'Like New':
        chipColor = AppColors.primary;
        break;
      case 'Used':
        chipColor = const Color(0xFFFFA726);
        break;
      case 'New':
        chipColor = const Color(0xFF66BB6A);
        break;
      default:
        chipColor = AppColors.primary;
    }

    final textMain = isMe ? Colors.white : AppColors.textDark;
    final textSub = isMe ? Colors.white.withValues(alpha: 0.85) : AppColors.textGrey;

    Widget imageArea() {
      Widget placeholder() => Container(
            height: 150,
            width: double.infinity,
            color: isMe
                ? Colors.white.withValues(alpha: 0.15)
                : AppColors.primary.withValues(alpha: 0.10),
            alignment: Alignment.center,
            child: Icon(
              Icons.storefront_rounded,
              size: 40,
              color: isMe ? Colors.white : AppColors.primaryDark,
            ),
          );

      return Stack(
        children: [
          productImage.isEmpty
              ? placeholder()
              : Image.network(
                  productImage,
                  height: 150,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => placeholder(),
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      height: 150,
                      color: AppColors.primary.withValues(alpha: 0.10),
                      alignment: Alignment.center,
                      child: const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      ),
                    );
                  },
                ),
          // Label keadaan (New / Like New / Used)
          if (productCondition.isNotEmpty)
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: chipColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  productCondition.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.72,
            ),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: isMe ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isMe ? 18 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 18),
                ),
                border: isMe
                    ? null
                    : Border.all(color: const Color(0xFFEEEEEE), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (productTitle.isNotEmpty) ...[
                    // 1. Gambar produk (atas nama)
                    imageArea(),

                    // 2. Butiran produk
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.15)
                          : AppColors.inputFill,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            productTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: textMain,
                            ),
                          ),
                          if (productDescription.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              productDescription,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: textSub,
                                height: 1.35,
                              ),
                            ),
                          ],
                          if (productPrice.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'RM$productPrice',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: isMe
                                    ? Colors.white
                                    : AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // 3. Ayat mesej
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                            text,
                            style: TextStyle(
                              fontSize: 14,
                              color: textMain,
                              height: 1.4,
                            ),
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
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LOST & FOUND CARD — gambar di atas, nama, penerangan, lokasi
  // ============================================================
  Widget _lostFoundInquiryBubble(Map<String, dynamic> data, bool isMe) {
    final text = data['text']?.toString() ?? '';
    final createdAt = data['createdAt'] as Timestamp?;
    final itemType = (data['itemType'] ?? 'lost').toString().toLowerCase();
    final isLost = itemType == 'lost';
    final itemImage = data['itemImage']?.toString() ?? '';
    final itemTitle = data['itemTitle']?.toString() ?? '';
    final itemDescription = data['itemDescription']?.toString() ?? '';
    final itemLocation = data['itemLocation']?.toString() ?? '';

    final accent = isLost ? const Color(0xFFEF5350) : const Color(0xFF66BB6A);
    final textMain = isMe ? Colors.white : AppColors.textDark;
    final textSub = isMe ? Colors.white.withValues(alpha: 0.85) : AppColors.textGrey;

    Widget imageArea() {
      Widget placeholder() => Container(
            height: 150,
            width: double.infinity,
            color: isMe
                ? Colors.white.withValues(alpha: 0.15)
                : accent.withValues(alpha: 0.10),
            alignment: Alignment.center,
            child: Icon(
              isLost ? Icons.search_rounded : Icons.inventory_2_rounded,
              size: 40,
              color: isMe ? Colors.white : accent,
            ),
          );

      return Stack(
        children: [
          itemImage.isEmpty
              ? placeholder()
              : Image.network(
                  itemImage,
                  height: 150,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => placeholder(),
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      height: 150,
                      color: AppColors.primary.withValues(alpha: 0.10),
                      alignment: Alignment.center,
                      child: const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      ),
                    );
                  },
                ),
          // Label LOST / FOUND
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                isLost ? 'LOST' : 'FOUND',
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.72,
            ),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: isMe ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isMe ? 18 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 18),
                ),
                border: isMe
                    ? null
                    : Border.all(color: const Color(0xFFEEEEEE), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Gambar barang (atas nama)
                  imageArea(),

                  // 2. Butiran barang
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    color: isMe
                        ? Colors.white.withValues(alpha: 0.15)
                        : AppColors.inputFill,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          itemTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: textMain,
                          ),
                        ),
                        if (itemDescription.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            itemDescription,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: textSub,
                              height: 1.35,
                            ),
                          ),
                        ],
                        if (itemLocation.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                size: 14,
                                color: isMe ? Colors.white : accent,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '${isLost ? 'Lost at' : 'Found at'}: '
                                  '$itemLocation',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: textSub,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),

                  // 3. Ayat mesej
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                            text,
                            style: TextStyle(
                              fontSize: 14,
                              color: textMain,
                              height: 1.4,
                            ),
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
          ),
        ],
      ),
    );
  }

  Widget _systemMessage(Map<String, dynamic> data) {
    final text = data['text']?.toString() ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF66BB6A).withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF66BB6A).withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF66BB6A),
                size: 18,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2E7D32),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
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
              child: const Icon(
                Icons.waving_hand_rounded,
                size: 40,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Say hi to ${_displayName.isEmpty ? 'them' : _displayName}!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Start the conversation by typing a message below.',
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
// USER PROFILE VIEW — icon report sahaja + joined date
// ============================================================
class UserProfileView extends StatelessWidget {
  final String userId;

  const UserProfileView({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final isMe = userId == currentUid;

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
          'Profile',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          // REPORT ICON sahaja
          if (!isMe)
            IconButton(
              tooltip: 'Report user',
              icon: const Icon(
                Icons.report_gmailerrorred_rounded,
                color: Colors.redAccent,
                size: 24,
              ),
              onPressed: () => _openReportDialog(context),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future:
            FirebaseFirestore.instance.collection('users').doc(userId).get(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(
              child: Text(
                'User not found',
                style: TextStyle(color: AppColors.textGrey),
              ),
            );
          }

          final data = snapshot.data!.data() ?? {};
          final name = data['name']?.toString() ?? 'User';
          final email = data['email']?.toString() ?? 'No email';
          final photoUrl = data['photoUrl']?.toString();
          final createdAt = data['createdAt'] as Timestamp?;
          final reportCount = (data['reportCount'] ?? 0) as int;

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),

                // ===== AVATAR =====
                Center(
                  child: Container(
                    height: 130,
                    width: 130,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: (photoUrl == null || photoUrl.isEmpty)
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppColors.primary,
                                AppColors.primaryDark,
                              ],
                            )
                          : null,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryDark.withValues(alpha: 0.25),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: (photoUrl == null || photoUrl.isEmpty)
                          ? const Icon(
                              Icons.person_rounded,
                              color: Colors.white,
                              size: 70,
                            )
                          : Image.network(
                              photoUrl,
                              fit: BoxFit.cover,
                              width: 130,
                              height: 130,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.person_rounded,
                                color: Colors.white,
                                size: 70,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // ===== NAME =====
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textDark,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 16),

                // ===== EMAIL =====
                Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.mail_outline_rounded,
                          size: 16,
                          color: AppColors.primaryDark,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            email,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ===== JOINED DATE =====
                if (createdAt != null) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.inputFill,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today_rounded,
                            size: 14,
                            color: AppColors.textGrey,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Joined ${_formatDate(createdAt.toDate())}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // ===== REPORT COUNT (kalau ada) =====
                if (reportCount > 0) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.flag_rounded,
                            size: 14,
                            color: Colors.orange,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$reportCount report${reportCount == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );
  }

  // OPEN REPORT DIALOG
  Future<void> _openReportDialog(BuildContext context) async {
    String sellerName = 'User';
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();
      if (doc.exists && doc.data()?['name'] != null) {
        sellerName = doc.data()!['name'].toString();
      }
    } catch (_) {}

    if (!context.mounted) return;

    await openReportSellerDialog(
      context: context,
      sellerId: userId,
      sellerName: sellerName,
    );
  }

  String _formatDate(DateTime date) {
    final months = [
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
    return '${date.day} ${months[date.month - 1]} ${date.year}';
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

// ==================== OPEN CHAT HELPER ====================
Future<void> openChatWith({
  required BuildContext context,
  required String otherUserId,
  required String otherUserName,
  String? otherUserPhoto,
  String? productId,
  String? productTitle,
  String? productPrice,
  String? productCondition,
  String? productImage,
  String? productDescription,
}) async {
  final currentUser = FirebaseAuth.instance.currentUser;
  if (currentUser == null) return;

  if (currentUser.uid == otherUserId) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Cannot chat with yourself'),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
    return;
  }

  final uids = [currentUser.uid, otherUserId]..sort();
  final chatId = '${uids[0]}_${uids[1]}';

  try {
    String myName = currentUser.email?.split('@').first ?? 'User';
    String? myPhoto = currentUser.photoURL;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();
      if (doc.exists) {
        if (doc.data()?['name'] != null) {
          myName = doc.data()!['name'].toString();
        }
        if (doc.data()?['photoUrl'] != null) {
          myPhoto = doc.data()!['photoUrl'].toString();
        }
      }
    } catch (_) {}

    String otherName = otherUserName;
    String? otherPhoto = otherUserPhoto;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(otherUserId)
          .get();
      if (doc.exists) {
        if (doc.data()?['name'] != null) {
          otherName = doc.data()!['name'].toString();
        }
        if (doc.data()?['photoUrl'] != null) {
          otherPhoto = doc.data()!['photoUrl'].toString();
        }
      }
    } catch (_) {}

    final chatDoc =
        await FirebaseFirestore.instance.collection('chats').doc(chatId).get();

    // Butiran produk (gambar, nama, penerangan, harga, keadaan) dipaparkan
    // sebagai KAD dalam chat — teks cuma ayat mesej sahaja.
    const autoMessage = 'Hi! Is this still available?';

    // Hantar kad bila chat baru, ATAU bila tanya produk lain dengan
    // seller yang sama (tekan berulang untuk produk sama tak spam).
    final hasProduct = productTitle != null && productTitle.isNotEmpty;
    final isNewProduct = hasProduct &&
        chatDoc.exists &&
        (chatDoc.data()?['productId']?.toString() ?? '') != (productId ?? '');

    Future<void> sendProductCard() {
      return FirebaseFirestore.instance
          .collection('chats')
          .doc(chatId)
          .collection('messages')
          .add({
        'senderId': currentUser.uid,
        'senderName': myName,
        'text': autoMessage,
        'type': 'product_inquiry',
        'productId': productId,
        'productTitle': productTitle,
        'productPrice': productPrice,
        'productCondition': productCondition,
        'productImage': productImage,
        'productDescription': productDescription,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    if (!chatDoc.exists) {
      await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
        'chatId': chatId,
        'participants': [currentUser.uid, otherUserId],
        'participantNames': {
          currentUser.uid: myName,
          otherUserId: otherName,
        },
        'participantPhotos': {
          currentUser.uid: myPhoto,
          otherUserId: otherPhoto,
        },
        'productId': productId,
        'lastMessage': autoMessage,
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderId': currentUser.uid,
        'unreadCount': {
          currentUser.uid: 0,
          otherUserId: 1,
        },
        'createdAt': FieldValue.serverTimestamp(),
      });

      await sendProductCard();
    } else {
      final updateData = <String, dynamic>{
        'participantNames.${currentUser.uid}': myName,
        'participantNames.$otherUserId': otherName,
        'participantPhotos.${currentUser.uid}': myPhoto,
        'participantPhotos.$otherUserId': otherPhoto,
      };
      if (productId != null && productId.isNotEmpty) {
        updateData['productId'] = productId;
      }
      if (isNewProduct) {
        updateData['lastMessage'] = autoMessage;
        updateData['lastMessageAt'] = FieldValue.serverTimestamp();
        updateData['lastSenderId'] = currentUser.uid;
        updateData['unreadCount.$otherUserId'] = FieldValue.increment(1);
        updateData['unreadCount.${currentUser.uid}'] = 0;
        await sendProductCard();
      }
      await FirebaseFirestore.instance
          .collection('chats')
          .doc(chatId)
          .update(updateData);
    }

    if (!context.mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatRoomPage(
          chatId: chatId,
          otherUserId: otherUserId,
          otherUserName: otherName,
          otherUserPhoto: otherPhoto,
          productId: productId,
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Failed: $e'),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
  }
}
