import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'colors.dart';

// ============================================================
// ADMIN ANALYTICS TAB — Live Data
// ============================================================
class AdminAnalyticsTab extends StatefulWidget {
  const AdminAnalyticsTab({super.key});

  @override
  State<AdminAnalyticsTab> createState() => _AdminAnalyticsTabState();
}

class _AdminAnalyticsTabState extends State<AdminAnalyticsTab> {
  String _range = '7d'; // '24h' | '7d' | '30d' | 'all'

  DateTime get _rangeStart {
    final now = DateTime.now();
    switch (_range) {
      case '24h':
        return now.subtract(const Duration(hours: 24));
      case '7d':
        return now.subtract(const Duration(days: 7));
      case '30d':
        return now.subtract(const Duration(days: 30));
      default:
        return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              _rangeChip('24H', '24h'),
              const SizedBox(width: 8),
              _rangeChip('7D', '7d'),
              const SizedBox(width: 8),
              _rangeChip('30D', '30d'),
              const SizedBox(width: 8),
              _rangeChip('All', 'all'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (context, userSnap) {
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('products')
                    .snapshots(),
                builder: (context, productSnap) {
                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: FirebaseFirestore.instance
                        .collection('lost_items')
                        .snapshots(),
                    builder: (context, lostSnap) {
                      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: FirebaseFirestore.instance
                            .collection('reports')
                            .snapshots(),
                        builder: (context, reportSnap) {
                          return StreamBuilder<
                              QuerySnapshot<Map<String, dynamic>>>(
                            stream: FirebaseFirestore.instance
                                .collection('announcements')
                                .snapshots(),
                            builder: (context, annSnap) {
                              if (userSnap.connectionState ==
                                      ConnectionState.waiting ||
                                  productSnap.connectionState ==
                                      ConnectionState.waiting) {
                                return const Center(
                                  child: CircularProgressIndicator(
                                      color: AppColors.primary),
                                );
                              }

                              final users = userSnap.data?.docs ?? [];
                              final products = productSnap.data?.docs ?? [];
                              final lostItems = lostSnap.data?.docs ?? [];
                              final reports = reportSnap.data?.docs ?? [];
                              final announcements = annSnap.data?.docs ?? [];

                              final rangeStart = _rangeStart;

                              List<QueryDocumentSnapshot<Map<String, dynamic>>>
                                  filterByRange(
                                List<
                                        QueryDocumentSnapshot<
                                            Map<String, dynamic>>>
                                    docs,
                                String field,
                              ) {
                                return docs.where((d) {
                                  final ts = d.data()[field] as Timestamp?;
                                  if (ts == null) return false;
                                  return ts.toDate().isAfter(rangeStart);
                                }).toList();
                              }

                              final newUsers =
                                  filterByRange(users, 'createdAt');
                              final newProducts =
                                  filterByRange(products, 'createdAt');
                              final newLostItems =
                                  filterByRange(lostItems, 'createdAt');
                              final newReports =
                                  filterByRange(reports, 'createdAt');
                              final newAnnouncements =
                                  filterByRange(announcements, 'createdAt');

                              final lockedUsers = users.where((d) {
                                final status = (d.data()['status'] ?? 'active')
                                    .toString()
                                    .toLowerCase();
                                return status == 'locked';
                              }).length;

                              final pendingReports = reports.where((d) {
                                final status = (d.data()['status'] ?? 'pending')
                                    .toString()
                                    .toLowerCase();
                                return status == 'pending';
                              }).length;

                              final dailyCounts = _buildDailyCounts(
                                rangeStart: rangeStart,
                                users: newUsers,
                                products: newProducts,
                                lostItems: newLostItems,
                                reports: newReports,
                              );

                              final maxDaily = dailyCounts
                                  .map((e) => e['total'] as int)
                                  .fold<int>(0, (a, b) => a > b ? a : b);

                              return SingleChildScrollView(
                                physics: const BouncingScrollPhysics(),
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF66BB6A)
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                height: 8,
                                                width: 8,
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
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF66BB6A),
                                                  letterSpacing: 1,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Updated in real-time',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.textGrey
                                                .withValues(alpha: 0.8),
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 18),
                                    const Text(
                                      'Activity Summary',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _rangeLabel(),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textGrey,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    _activityRow(
                                      icon: Icons.person_add_alt_1_rounded,
                                      label: 'New Users',
                                      value: newUsers.length,
                                      total: users.length,
                                      color: AppColors.primary,
                                    ),
                                    _activityRow(
                                      icon: Icons.storefront_rounded,
                                      label: 'New Listings',
                                      value: newProducts.length,
                                      total: products.length,
                                      color: const Color(0xFF26A69A),
                                    ),
                                    _activityRow(
                                      icon: Icons.search_rounded,
                                      label: 'Lost & Found',
                                      value: newLostItems.length,
                                      total: lostItems.length,
                                      color: const Color(0xFFEF5350),
                                    ),
                                    _activityRow(
                                      icon: Icons.report_gmailerrorred_rounded,
                                      label: 'New Reports',
                                      value: newReports.length,
                                      total: reports.length,
                                      color: Colors.orange,
                                    ),
                                    _activityRow(
                                      icon: Icons.campaign_rounded,
                                      label: 'Announcements',
                                      value: newAnnouncements.length,
                                      total: announcements.length,
                                      color: const Color(0xFFFF7043),
                                    ),
                                    const SizedBox(height: 28),
                                    const Text(
                                      'Status Health',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _healthCard(
                                            label: 'Active Users',
                                            value: (users.length - lockedUsers)
                                                .toString(),
                                            icon: Icons.check_circle_rounded,
                                            color: const Color(0xFF66BB6A),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: _healthCard(
                                            label: 'Locked Users',
                                            value: lockedUsers.toString(),
                                            icon: Icons.lock_rounded,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _healthCard(
                                            label: 'Pending Reports',
                                            value: pendingReports.toString(),
                                            icon: Icons.pending_actions_rounded,
                                            color: Colors.orange,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: _healthCard(
                                            label: 'Resolved Reports',
                                            value: (reports.length -
                                                    pendingReports)
                                                .toString(),
                                            icon: Icons.verified_rounded,
                                            color: const Color(0xFF66BB6A),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 28),
                                    const Text(
                                      'Daily Activity',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Total posts per day',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textGrey,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    if (dailyCounts.isEmpty || maxDaily == 0)
                                      _emptyChart()
                                    else
                                      _barChart(dailyCounts, maxDaily),
                                    const SizedBox(height: 28),
                                    const Text(
                                      'Users by University',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    _universityBreakdown(users),
                                    const SizedBox(height: 40),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _rangeChip(String label, String value) {
    final isSelected = _range == value;
    return GestureDetector(
      onTap: () => setState(() => _range = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.inputFill,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFE0E0E0),
            width: 1.2,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isSelected ? Colors.white : AppColors.textGrey,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ),
    );
  }

  String _rangeLabel() {
    switch (_range) {
      case '24h':
        return 'Last 24 hours';
      case '7d':
        return 'Last 7 days';
      case '30d':
        return 'Last 30 days';
      default:
        return 'All time';
    }
  }

  Widget _activityRow({
    required IconData icon,
    required String label,
    required int value,
    required int total,
    required Color color,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Row(
        children: [
          Container(
            height: 40,
            width: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Total: $total',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textGrey,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '+$value',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _healthCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 36,
            width: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppColors.textDark,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textGrey,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyChart() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Column(
        children: [
          Container(
            height: 60,
            width: 60,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bar_chart_rounded,
              size: 30,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'No activity in this range',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textGrey,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _barChart(List<Map<String, dynamic>> dailyCounts, int maxDaily) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 160,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: dailyCounts.map((d) {
                final total = d['total'] as int;
                final ratio = maxDaily == 0 ? 0.0 : total / maxDaily;
                final label = d['label'] as String;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (total > 0)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '$total',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                          ),
                        Container(
                          height: (120 * ratio).clamp(4.0, 120.0),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [
                                AppColors.primary,
                                AppColors.primary.withValues(alpha: 0.5),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 9,
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _universityBreakdown(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> users) {
    if (users.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
        ),
        child: const Center(
          child: Text(
            'No users yet',
            style: TextStyle(fontSize: 12.5, color: AppColors.textGrey),
          ),
        ),
      );
    }

    final Map<String, int> counts = {
      'UKM': 0,
      'UPM': 0,
      'UM': 0,
      'UiTM': 0,
      'Other': 0,
    };

    for (final d in users) {
      final email = (d.data()['email'] ?? '').toString().toLowerCase();
      final uni = _detectUniversity(email);
      counts[uni] = (counts[uni] ?? 0) + 1;
    }

    final total = users.length;
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Column(
        children: sorted.map((e) {
          final ratio = total == 0 ? 0.0 : e.value / total;
          final color = _uniColor(e.key);
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        e.key,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: color,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${e.value}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '(${(ratio * 100).toStringAsFixed(0)}%)',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textGrey,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 8,
                    backgroundColor: const Color(0xFFF0F0F0),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  String _detectUniversity(String email) {
    final lower = email.toLowerCase();
    if (lower.contains('.ukm.edu.my')) return 'UKM';
    if (lower.contains('.upm.edu.my')) return 'UPM';
    if (lower.contains('.um.edu.my')) return 'UM';
    if (lower.contains('.uitm.edu.my')) return 'UiTM';
    return 'Other';
  }

  Color _uniColor(String uni) {
    switch (uni) {
      case 'UKM':
        return const Color(0xFF1B5E20);
      case 'UPM':
        return const Color(0xFFB71C1C);
      case 'UM':
        return const Color(0xFF0D47A1);
      case 'UiTM':
        return const Color(0xFF6A1B9A);
      default:
        return AppColors.textGrey;
    }
  }

  List<Map<String, dynamic>> _buildDailyCounts({
    required DateTime rangeStart,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> users,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> products,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> lostItems,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> reports,
  }) {
    final now = DateTime.now();

    int days;
    if (_range == '24h') {
      days = 1;
    } else if (_range == '7d') {
      days = 7;
    } else if (_range == '30d') {
      days = 14;
    } else {
      days = 14;
    }

    final List<Map<String, dynamic>> result = [];

    for (int i = days - 1; i >= 0; i--) {
      final dayStart =
          DateTime(now.year, now.month, now.day).subtract(Duration(days: i));
      final dayEnd = dayStart.add(const Duration(days: 1));

      int count = 0;

      void addDocs(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
        for (final d in docs) {
          final ts = d.data()['createdAt'] as Timestamp?;
          if (ts == null) continue;
          final dt = ts.toDate();
          if (dt.isAfter(dayStart) && dt.isBefore(dayEnd)) {
            count++;
          }
        }
      }

      addDocs(users);
      addDocs(products);
      addDocs(lostItems);
      addDocs(reports);

      String label;
      if (_range == '24h') {
        label = 'Now';
      } else {
        label = '${dayStart.day}/${dayStart.month}';
      }

      result.add({
        'label': label,
        'total': count,
        'date': dayStart,
      });
    }

    return result;
  }
}
