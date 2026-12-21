import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:kissan_connect/core/constants/app_colors.dart';

// TODO: Update this import to match the exact path of your existing ConversationScreen
// import 'package:kissan_connect/features/chat/screens/conversation_screen.dart';

class ExpertsListScreen extends StatefulWidget {
  const ExpertsListScreen({super.key});

  @override
  State<ExpertsListScreen> createState() => _ExpertsListScreenState();
}

class _ExpertsListScreenState extends State<ExpertsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';
  String? _openingChatForExpertId;

  final List<String> _categories = [
    'All',
    'Crop Diseases',
    'Soil Health',
    'Irrigation',
    'Dairy',
    'Seeds & Fertilizer',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Generates a consistent room ID for any farmer-expert pair
  String _getChatRoomId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return 'expert_${ids[0]}_${ids[1]}';
  }

  Future<void> _openExpertChat({
    required String expertId,
    required String expertName,
    required String expertPhotoUrl,
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to chat with an expert.')),
      );
      return;
    }

    setState(() => _openingChatForExpertId = expertId);

    try {
      final farmerId = currentUser.uid;
      final roomId = _getChatRoomId(farmerId, expertId);
      final roomRef = FirebaseFirestore.instance
          .collection('chat_rooms')
          .doc(roomId);
      final roomDoc = await roomRef.get();

      if (!roomDoc.exists) {
        final farmerDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(farmerId)
            .get();
        final farmerName = farmerDoc.data()?['name'] ?? 'Farmer';

        await roomRef.set({
          'roomId': roomId,
          'type': 'expert_advice', // Separates expert chats from rental chats
          'participants': [farmerId, expertId],
          'farmerId': farmerId,
          'farmerName': farmerName,
          'expertId': expertId,
          'expertName': expertName,
          'expertPhotoUrl': expertPhotoUrl,
          'lastMessage': '',
          'lastMessageTime': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      if (!mounted) return;

      // Navigate to your existing ConversationScreen:
      // Navigator.push(
      //   context,
      //   MaterialPageRoute(
      //     builder: (_) => ConversationScreen(
      //       chatRoomId: roomId,
      //       otherUserId: expertId,
      //       otherUserName: expertName,
      //     ),
      //   ),
      // );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Chat room ready with $expertName ($roomId)'),
          backgroundColor: const Color(0xFF2E7D32),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open chat: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _openingChatForExpertId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(title: const Text('Expert Advice'), elevation: 0),
      body: Column(
        children: [
          // Search Bar & Category Chips
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (val) =>
                      setState(() => _searchQuery = val.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search expert by name or specialization...',
                    prefixIcon: const Icon(
                      Icons.search,
                      color: AppColors.primary,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final category = _categories[index];
                      final isSelected = _selectedCategory == category;
                      return ChoiceChip(
                        label: Text(
                          category,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : Colors.grey.shade800,
                          ),
                        ),
                        selected: isSelected,
                        selectedColor: AppColors.primary,
                        backgroundColor: Colors.grey.shade100,
                        side: BorderSide.none,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = category),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // Live Experts List
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .where('role', isEqualTo: 'expert')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                final docs = snapshot.data?.docs ?? [];

                final filtered = docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final name = (data['name'] ?? '').toString().toLowerCase();
                  final spec = (data['specialization'] ?? '')
                      .toString()
                      .toLowerCase();

                  final matchesCategory =
                      _selectedCategory == 'All' ||
                      spec.contains(_selectedCategory.toLowerCase());
                  final matchesSearch =
                      _searchQuery.isEmpty ||
                      name.contains(_searchQuery) ||
                      spec.contains(_searchQuery);

                  return matchesCategory && matchesSearch;
                }).toList();

                // Show online experts first
                filtered.sort((a, b) {
                  final aOnline =
                      ((a.data() as Map<String, dynamic>)['isOnline'] ?? false)
                          as bool;
                  final bOnline =
                      ((b.data() as Map<String, dynamic>)['isOnline'] ?? false)
                          as bool;
                  if (aOnline == bOnline) return 0;
                  return aOnline ? -1 : 1;
                });

                if (filtered.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.support_agent_rounded,
                            size: 56,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No experts available right now.',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final doc = filtered[index];
                    final data = doc.data() as Map<String, dynamic>;
                    return _ExpertCard(
                      expertId: doc.id,
                      name: data['name'] ?? 'Agricultural Expert',
                      photoUrl: data['photoUrl'] ?? '',
                      specialization:
                          data['specialization'] ?? 'General Farming',
                      experienceYears: (data['experienceYears'] ?? 0) as double,
                      languages: (data['languages'] is List)
                          ? (data['languages'] as List).join(', ')
                          : (data['languages'] ?? 'Hindi, English').toString(),
                      rating: (data['rating'] ?? 4.8).toDouble(),
                      isOnline: (data['isOnline'] ?? false) as bool,
                      isVerified: (data['isVerified'] ?? true) as bool,
                      isOpeningChat: _openingChatForExpertId == doc.id,
                      onChatTap: () => _openExpertChat(
                        expertId: doc.id,
                        expertName: data['name'] ?? 'Agricultural Expert',
                        expertPhotoUrl: data['photoUrl'] ?? '',
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpertCard extends StatelessWidget {
  final String expertId;
  final String name;
  final String photoUrl;
  final String specialization;
  final double experienceYears;
  final String languages;
  final double rating;
  final bool isOnline;
  final bool isVerified;
  final bool isOpeningChat;
  final VoidCallback onChatTap;

  const _ExpertCard({
    required this.expertId,
    required this.name,
    required this.photoUrl,
    required this.specialization,
    required this.experienceYears,
    required this.languages,
    required this.rating,
    required this.isOnline,
    required this.isVerified,
    required this.isOpeningChat,
    required this.onChatTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar with Online Indicator
              Stack(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.primaryLight,
                    backgroundImage: photoUrl.isNotEmpty
                        ? NetworkImage(photoUrl)
                        : null,
                    child: photoUrl.isEmpty
                        ? const Icon(
                            Icons.person,
                            color: AppColors.primary,
                            size: 28,
                          )
                        : null,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: isOnline ? const Color(0xFF2E7D32) : Colors.grey,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),

              // Expert Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified,
                            color: Color(0xFF1976D2),
                            size: 16,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      specialization,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF2E7D32),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: Colors.amber,
                          size: 15,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          rating.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '$experienceYears yrs exp',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Languages: $languages',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isOnline ? '● Online • Free Chat' : '● Currently Offline',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isOnline
                      ? const Color(0xFF2E7D32)
                      : Colors.grey.shade600,
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                ),
                onPressed: isOpeningChat ? null : onChatTap,
                icon: isOpeningChat
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.chat_bubble_outline, size: 16),
                label: const Text(
                  'Chat Now',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
