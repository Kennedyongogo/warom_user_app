import 'package:flutter/material.dart';

import '../../models/person.dart';
import '../../services/call_launcher.dart';
import '../../services/warom_api.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';
import '../chats/conversation_page.dart';
import '../gifts/gifts_page.dart';
import '../live/live_page.dart';
import '../profile/person_profile_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<Map<String, List<Person>>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = WaromApi.instance.homeFeed();
  }

  void _reload() => setState(() => _future = WaromApi.instance.homeFeed());

  void _openProfile(Person person) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PersonProfilePage(personId: person.id)),
    ).then((_) => _reload());
  }

  void _showActions(Person person) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: MtaaniColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  PersonAvatar(person: person, size: 48, ring: person.isVip || person.isOnline),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          person.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                        ),
                        Text(person.locationLabel, style: const TextStyle(color: MtaaniColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ActionChip(
                    icon: Icons.favorite_rounded,
                    label: 'Like',
                    color: MtaaniColors.coralDeep,
                    onTap: () {
                      Navigator.pop(ctx);
                      _like(person);
                    },
                  ),
                  _ActionChip(
                    icon: Icons.close_rounded,
                    label: 'Pass',
                    onTap: () {
                      Navigator.pop(ctx);
                      _pass(person);
                    },
                  ),
                  _ActionChip(
                    icon: Icons.person_add_alt_1_rounded,
                    label: 'Follow',
                    onTap: () {
                      Navigator.pop(ctx);
                      _follow(person);
                    },
                  ),
                  _ActionChip(
                    icon: Icons.card_giftcard_rounded,
                    label: 'Gift',
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => GiftsPage(
                            receiverId: person.id,
                            receiverName: person.displayName,
                          ),
                        ),
                      );
                    },
                  ),
                  _ActionChip(
                    icon: Icons.chat_bubble_rounded,
                    label: 'Chat',
                    onTap: () {
                      Navigator.pop(ctx);
                      _message(person);
                    },
                  ),
                  _ActionChip(
                    icon: Icons.call_rounded,
                    label: 'Call',
                    onTap: () {
                      Navigator.pop(ctx);
                      CallLauncher.instance.startOutgoingToPerson(context, person, video: false);
                    },
                  ),
                  _ActionChip(
                    icon: Icons.videocam_rounded,
                    label: 'Video',
                    onTap: () {
                      Navigator.pop(ctx);
                      CallLauncher.instance.startOutgoingToPerson(context, person, video: true);
                    },
                  ),
                  _ActionChip(
                    icon: Icons.person_rounded,
                    label: 'Profile',
                    onTap: () {
                      Navigator.pop(ctx);
                      _openProfile(person);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _like(Person person) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await WaromApi.instance.swipe(person.id, 'like');
      if (!mounted) return;
      if (result['match'] != null) {
        showSuccessSnack(context, "It's a match with ${person.displayName}!");
      } else {
        showSuccessSnack(context, 'Liked ${person.displayName}');
      }
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pass(Person person) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await WaromApi.instance.swipe(person.id, 'pass');
      if (!mounted) return;
      showInfoSnack(context, 'Passed on ${person.displayName}');
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _follow(Person person) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await WaromApi.instance.follow(person.id);
      if (!mounted) return;
      showSuccessSnack(context, 'Following ${person.displayName}');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, List<Person>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Column(
            children: [
              ScreenHeader(title: 'Home', subtitle: 'Chatters online, offline, and trending'),
              Expanded(child: LoadingBody()),
            ],
          );
        }
        if (snap.hasError) {
          return Column(
            children: [
              const ScreenHeader(title: 'Home'),
              Expanded(child: ErrorBody(error: snap.error!, onRetry: _reload)),
            ],
          );
        }

        final online = snap.data?['online'] ?? const <Person>[];
        final offline = snap.data?['offline'] ?? const <Person>[];
        final trending = snap.data?['trending'] ?? const <Person>[];
        final empty = online.isEmpty && offline.isEmpty && trending.isEmpty;

        return RefreshIndicator(
          color: MtaaniColors.coralDeep,
          onRefresh: () async => _reload(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: ScreenHeader(
                  title: 'Home',
                  subtitle: 'Tap a chatter for Like, Pass, Gift, Chat, Call…',
                  actions: [
                    IconButton(
                      tooltip: 'Live',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LivePage()),
                      ),
                      icon: const Icon(Icons.podcasts_rounded, color: MtaaniColors.ink),
                    ),
                  ],
                ),
              ),
              if (empty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyLike(
                    icon: Icons.home_rounded,
                    title: 'No chatters here yet',
                    message: 'When Chatters join WAROM, they will show up here for you to discover.',
                  ),
                )
              else ...[
                if (online.isNotEmpty) ...[
                  const SliverToBoxAdapter(child: SectionLabel('Online now')),
                  SliverToBoxAdapter(
                    child: _HorizontalPeople(
                      people: online,
                      onTap: _showActions,
                      onOpenProfile: _openProfile,
                    ),
                  ),
                ],
                if (trending.isNotEmpty) ...[
                  const SliverToBoxAdapter(child: SectionLabel('Trending')),
                  SliverToBoxAdapter(
                    child: _HorizontalPeople(
                      people: trending,
                      onTap: _showActions,
                      onOpenProfile: _openProfile,
                      tall: true,
                    ),
                  ),
                ],
                if (offline.isNotEmpty) ...[
                  const SliverToBoxAdapter(child: SectionLabel('Recently offline')),
                  SliverList.builder(
                    itemCount: offline.length,
                    itemBuilder: (context, i) {
                      final p = offline[i];
                      return PersonTile(
                        person: p,
                        onTap: () => _showActions(p),
                        trailing: IconButton(
                          tooltip: 'Like',
                          onPressed: () => _like(p),
                          icon: const Icon(Icons.favorite_rounded, color: MtaaniColors.coralDeep),
                        ),
                      );
                    },
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? MtaaniColors.ink;
    return ActionChip(
      avatar: Icon(icon, size: 18, color: c),
      label: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: c)),
      onPressed: onTap,
      backgroundColor: MtaaniColors.blush,
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    );
  }
}

class _HorizontalPeople extends StatelessWidget {
  final List<Person> people;
  final void Function(Person) onTap;
  final void Function(Person) onOpenProfile;
  final bool tall;

  const _HorizontalPeople({
    required this.people,
    required this.onTap,
    required this.onOpenProfile,
    this.tall = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: tall ? 196 : 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: people.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, i) {
          final p = people[i];
          return SizedBox(
            width: tall ? 118 : 86,
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => onTap(p),
                  onLongPress: () => onOpenProfile(p),
                  child: PersonAvatar(person: p, size: tall ? 96 : 70, ring: p.isVip || p.isOnline),
                ),
                const SizedBox(height: 8),
                Text(
                  p.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                if (tall)
                  Text(
                    p.locationLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: MtaaniColors.muted, fontSize: 11),
                  ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _MiniIcon(
                      icon: Icons.favorite_rounded,
                      color: MtaaniColors.coralDeep,
                      onTap: () => onTap(p),
                    ),
                    _MiniIcon(
                      icon: Icons.chat_bubble_rounded,
                      color: MtaaniColors.ink,
                      onTap: () => onTap(p),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MiniIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _MiniIcon({required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}
