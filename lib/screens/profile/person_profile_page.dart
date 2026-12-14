import 'package:flutter/material.dart';

import '../../models/person.dart';
import '../../models/profile.dart';
import '../../services/call_launcher.dart';
import '../../services/warom_api.dart';
import '../../services/warom_auth.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';
import '../chats/conversation_page.dart';
import '../gifts/gifts_page.dart';
import 'unlock_photos_sheet.dart';

class PersonProfilePage extends StatefulWidget {
  final String personId;

  const PersonProfilePage({super.key, required this.personId});

  @override
  State<PersonProfilePage> createState() => _PersonProfilePageState();
}

class _PersonProfilePageState extends State<PersonProfilePage> {
  late Future<Person> _future;
  bool _following = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = WaromApi.instance.getProfile(widget.personId);
    _loadFollowState();
  }

  void _reload() => setState(() => _future = WaromApi.instance.getProfile(widget.personId));

  Future<void> _loadFollowState() async {
    try {
      final list = await WaromApi.instance.following();
      if (!mounted) return;
      setState(() => _following = list.any((p) => p.id == widget.personId));
    } catch (_) {}
  }

  bool get _isSelf {
    final myId = WaromAuth.instance.user?['id']?.toString();
    return myId != null && myId == widget.personId;
  }

  Future<void> _message(Person person) async {
    try {
      final chat = await WaromApi.instance.openChat(person.id);
      final id = '${chat['id'] ?? chat['conversation_id']}';
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ConversationPage(
            conversationId: id,
            title: person.displayName,
            other: person,
          ),
        ),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _like(Person person) async {
    if (_busy || _isSelf) return;
    setState(() => _busy = true);
    try {
      final result = await WaromApi.instance.swipe(person.id, 'like');
      if (!mounted) return;
      if (result['match'] != null) {
        showSuccessSnack(context, "It's a match with ${person.displayName}!");
      } else {
        showSuccessSnack(context, 'Liked ${person.displayName}');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pass(Person person) async {
    if (_busy || _isSelf) return;
    setState(() => _busy = true);
    try {
      await WaromApi.instance.swipe(person.id, 'pass');
      if (!mounted) return;
      showInfoSnack(context, 'Passed on ${person.displayName}');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleFollow(Person person) async {
    if (_busy || _isSelf) return;
    setState(() => _busy = true);
    try {
      if (_following) {
        await WaromApi.instance.unfollow(person.id);
        if (!mounted) return;
        setState(() => _following = false);
        showInfoSnack(context, 'Unfollowed ${person.displayName}');
      } else {
        await WaromApi.instance.follow(person.id);
        if (!mounted) return;
        setState(() => _following = true);
        showSuccessSnack(context, 'Following ${person.displayName}');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> _resolvedPhotos(Person person) {
    final raw = <String>[
      if (person.avatarUrl != null && person.avatarUrl!.trim().isNotEmpty) person.avatarUrl!,
      ...person.photos.map((e) => '$e').where((e) => e.trim().isNotEmpty),
    ];
    final seen = <String>{};
    final out = <String>[];
    for (final path in raw) {
      final resolved = resolveMediaUrl(path);
      if (resolved.isEmpty || seen.contains(resolved)) continue;
      if (!resolved.startsWith('http')) continue;
      seen.add(resolved);
      out.add(resolved);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Person>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: LoadingBody());
        }
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(),
            body: ErrorBody(error: snap.error!, onRetry: _reload),
          );
        }
        final person = snap.data!;
        final photos = _resolvedPhotos(person);
        final hobbies = person.hobbies.map((e) => '$e').where((e) => e.isNotEmpty).toList();

        return Scaffold(
          backgroundColor: Colors.white,
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: MediaQuery.sizeOf(context).height * 0.48,
                pinned: true,
                backgroundColor: Colors.white,
                foregroundColor: MtaaniColors.ink,
                flexibleSpace: FlexibleSpaceBar(
                  background: photos.isEmpty
                      ? Container(
                          color: MtaaniColors.blush,
                          alignment: Alignment.center,
                          child: PersonAvatar(person: person, size: 120),
                        )
                      : PageView(
                          children: [
                            for (final url in photos)
                              Image.network(
                                url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Container(color: MtaaniColors.blush),
                              ),
                          ],
                        ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(22, 20, 22, _isSelf ? 40 : 160),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              person.displayName,
                              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (person.isVerified)
                            const Icon(Icons.verified_rounded, color: MtaaniColors.coralDeep),
                          if (person.isVip) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.workspace_premium_rounded, color: MtaaniColors.gold),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(person.locationLabel, style: const TextStyle(color: MtaaniColors.muted)),
                      if (person.isOnline) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'Online now',
                          style: TextStyle(color: MtaaniColors.like, fontWeight: FontWeight.w700),
                        ),
                      ],
                      const SizedBox(height: 20),
                      const Text('About', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 8),
                      Text(
                        (person.bio == null || person.bio!.trim().isEmpty) ? 'No bio yet.' : person.bio!,
                        style: const TextStyle(fontSize: 15.5, height: 1.45),
                      ),
                      if (hobbies.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        const Text(
                          'Interests',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [for (final h in hobbies) InterestChip(label: h)],
                        ),
                      ],
                      if (!_isSelf &&
                          WaromAuth.instance.user?['account_type'] == 'user' &&
                          person.accountType == 'chatter') ...[
                        const SizedBox(height: 22),
                        SoftCard(
                          onTap: () => showUnlockPhotosSheet(
                            context,
                            ownerId: person.id,
                            ownerName: person.displayName,
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.lock_rounded, color: MtaaniColors.coralDeep),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Private photos',
                                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Spend coins to unlock exclusive pics',
                                      style: TextStyle(color: MtaaniColors.muted, fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded, color: MtaaniColors.muted),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: _isSelf
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : () => _pass(person),
                                icon: const Icon(Icons.close_rounded, size: 18),
                                label: const Text('Pass'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _busy ? null : () => _like(person),
                                style: FilledButton.styleFrom(
                                  backgroundColor: MtaaniColors.coralDeep,
                                ),
                                icon: const Icon(Icons.favorite_rounded, size: 18),
                                label: const Text('Like'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : () => _toggleFollow(person),
                                icon: Icon(
                                  _following
                                      ? Icons.person_remove_alt_1_rounded
                                      : Icons.person_add_alt_1_rounded,
                                  size: 18,
                                ),
                                label: Text(_following ? 'Following' : 'Follow'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => CallLauncher.instance.startOutgoingToPerson(
                                  context,
                                  person,
                                  video: false,
                                ),
                                icon: const Icon(Icons.call_rounded, size: 18),
                                label: const Text('Call'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => CallLauncher.instance.startOutgoingToPerson(
                                  context,
                                  person,
                                  video: true,
                                ),
                                icon: const Icon(Icons.videocam_rounded, size: 18),
                                label: const Text('Video'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            // Gifts are User → Chatter only (docs monetization model).
                            if (WaromAuth.instance.user?['account_type'] == 'user' &&
                                person.accountType == 'chatter') ...[
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => GiftsPage(
                                        receiverId: person.id,
                                        receiverName: person.displayName,
                                      ),
                                    ),
                                  ),
                                  icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                                  label: const Text('Gift'),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => _message(person),
                                icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                                label: const Text('Message'),
                              ),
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
}
