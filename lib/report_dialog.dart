import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'colors.dart';

// Reason options
const List<String> reportReasons = [
  'Fake or scam listing',
  'Offensive or inappropriate content',
  'Spam or misleading',
  'Wrong category',
  'Suspicious behavior',
  'Other',
];

Future<void> openReportSellerDialog({
  required BuildContext context,
  required String sellerId,
  required String sellerName,
  String? productId,
}) async {
  String? selectedReason;
  final otherController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  bool isSubmitting = false;

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        Future<void> submit() async {
          if (selectedReason == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Please select a reason'),
                backgroundColor: Colors.redAccent,
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }

          if (selectedReason == 'Other' &&
              otherController.text.trim().isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Please describe the reason'),
                backgroundColor: Colors.redAccent,
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }

          setModalState(() => isSubmitting = true);

          try {
            final currentUser = FirebaseAuth.instance.currentUser;
            if (currentUser == null) return;

            // Reporter name
            String reporterName = currentUser.email?.split('@').first ?? 'User';
            try {
              final doc = await FirebaseFirestore.instance
                  .collection('users')
                  .doc(currentUser.uid)
                  .get();
              if (doc.exists && doc.data()?['name'] != null) {
                reporterName = doc.data()!['name'].toString();
              }
            } catch (_) {}

            final reasonText = selectedReason == 'Other'
                ? 'Other: ${otherController.text.trim()}'
                : selectedReason!;

            // 1. Save report
            await FirebaseFirestore.instance.collection('reports').add({
              'sellerId': sellerId,
              'sellerName': sellerName,
              'productId': productId,
              'reporterId': currentUser.uid,
              'reporterName': reporterName,
              'reason': reasonText,
              'createdAt': FieldValue.serverTimestamp(),
              'status': 'pending',
            });

            // 2. Increment report count on seller
            final sellerRef =
                FirebaseFirestore.instance.collection('users').doc(sellerId);

            await sellerRef.set({
              'reportCount': FieldValue.increment(1),
            }, SetOptions(merge: true));

            // 3. Check if >= 3 reports → auto lock
            final sellerDoc = await sellerRef.get();
            final reportCount = (sellerDoc.data()?['reportCount'] ?? 0) as int;

            if (reportCount >= 3) {
              await sellerRef.update({
                'status': 'locked',
                'lockedAt': FieldValue.serverTimestamp(),
                'lockedReason': 'Auto-locked: 3+ reports received',
              });
            }

            if (!context.mounted) return;
            Navigator.pop(context);

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  reportCount >= 3
                      ? 'Report submitted. Seller account auto-locked.'
                      : 'Report submitted. Thank you.',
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
            setModalState(() => isSubmitting = false);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Failed: $e'),
                backgroundColor: Colors.redAccent,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        }

        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Handle bar
                    Center(
                      child: Container(
                        height: 4,
                        width: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0E0E0),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Icon
                    Center(
                      child: Container(
                        height: 64,
                        width: 64,
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.10),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.report_gmailerrorred_rounded,
                          color: Colors.redAccent,
                          size: 32,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    const Text(
                      'Report Seller',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Report "$sellerName" for violating guidelines.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textGrey,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Reason list
                    const Text(
                      'Select reason',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 10),

                    ...reportReasons.map((reason) {
                      final isSelected = selectedReason == reason;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () {
                            setModalState(() => selectedReason = reason);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 14),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.primary.withValues(alpha: 0.1)
                                  : AppColors.inputFill,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  height: 20,
                                  width: 20,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected
                                          ? AppColors.primary
                                          : AppColors.textGrey,
                                      width: 2,
                                    ),
                                    color: isSelected
                                        ? AppColors.primary
                                        : Colors.transparent,
                                  ),
                                  child: isSelected
                                      ? const Icon(
                                          Icons.check_rounded,
                                          color: Colors.white,
                                          size: 14,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    reason,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),

                    // Other reason input
                    if (selectedReason == 'Other') ...[
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: otherController,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          hintText: 'Describe the issue...',
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 18, vertical: 16),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // Submit
                    SizedBox(
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: isSubmitting ? null : submit,
                        icon: isSubmitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 20),
                        label: Text(
                          isSubmitting ? 'Submitting...' : 'Submit Report',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
