import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/person.dart';
import '../../services/call_launcher.dart';
import '../../services/warom_api.dart';
import '../../theme.dart';
import '../../widgets/chatter_square_card.dart';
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

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  late Future<Map<String, List<Person>>> _future;
  bool _busy = false;
  String? _chattingId;
  AnimationController? _aurora;

  @override
  void initState() {
    super.initState();
    _future = WaromApi.instance.homeFeed();
    _ensureAurora();
  }

  void _ensureAurora() {
    _aurora ??= AnimationController(vsync: this, duration: const Duration(seconds: 10))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _aurora?.dispose();
    _aurora = null;
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = WaromApi.instance.homeFeed();
    });
  }

  Future<void> _refresh() async {
    final next = WaromApi.instance.homeFeed();
    setState(() => _future = next);
    await next;
  }

  void _openProfile(Person person) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PersonProfilePage(personId: person.id)),
    ).then((_) => _reload());
  }

  Future<void> _message(Person person) async {
    if (_chattingId != null) return;
    HapticFeedback.lightImpact();
    setState(() => _chattingId = person.id);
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
    } finally {
      if (mounted) setState(() => _chattingId = null);
    }
  }

  void _showActions(Person person) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            color: Colors.white.withValues(alpha: 0.94),
            child: SafeArea(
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
                        PersonAvatar(
                          person: person,
                          size: 52,
                          ring: person.isVip || person.isOnline,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                person.displayName,
                                style: GoogleFonts.josefinSans(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                              Text(
                                person.locationLabel,
                                style: GoogleFonts.josefinSans(color: MtaaniColors.muted),
                              ),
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
                            CallLauncher.instance.startOutgoingToPerson(
                              context,
                              person,
                              video: false,
                            );
                          },
                        ),
                        _ActionChip(
                          icon: Icons.videocam_rounded,
                          label: 'Video',
                          onTap: () {
                            Navigator.pop(ctx);
                            CallLauncher.instance.startOutgoingToPerson(
                              context,
                              person,
                              video: true,
                            );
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

  List<Widget> _sectionGrid({
    required String title,
    required List<Person> people,
    required int indexOffset,
  }) {
    if (people.isEmpty) return const [];
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Row(
            children: [
              Text(
                title,
                style: GoogleFonts.josefinSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                  color: MtaaniColors.ink,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: MtaaniColors.blush.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${people.length}',
                  style: GoogleFonts.josefinSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: MtaaniColors.coralDeep,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 1,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              final person = people[i];
              return ChatterSquareCard(
                key: ValueKey('${title}_${person.id}'),
                index: indexOffset + i,
                person: person,
                chatting: _chattingId == person.id,
                onTap: () => _showActions(person),
                onChat: () => _message(person),
              );
            },
            childCount: people.length,
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    _ensureAurora();
    final aurora = _aurora!;

    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: aurora,
            builder: (context, _) {
              final t = aurora.value;
              return DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(-0.8 + t * 0.4, -1),
                    end: Alignment(0.9 - t * 0.3, 1.1),
                    colors: [
                      const Color(0xFFFFF6F2),
                      Color.lerp(const Color(0xFFFFE4DC), const Color(0xFFFFF0EA), t)!,
                      const Color(0xFFFFF9F6),
                      Color.lerp(const Color(0xFFFFD8CF), const Color(0xFFFFEDE8), 1 - t)!,
                    ],
                    stops: const [0, 0.35, 0.7, 1],
                  ),
                ),
              );
            },
          ),
        ),
        Positioned(
          top: -50,
          left: -40,
          child: IgnorePointer(
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    MtaaniColors.coral.withValues(alpha: 0.16),
                    MtaaniColors.coral.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        FutureBuilder<Map<String, List<Person>>>(
          future: _future,
          builder: (context, snap) {
            final online = snap.data?['online'] ?? const <Person>[];
            final offline = snap.data?['offline'] ?? const <Person>[];
            final trending = snap.data?['trending'] ?? const <Person>[];
            final empty = snap.hasData && online.isEmpty && offline.isEmpty && trending.isEmpty;

            return RefreshIndicator(
              color: MtaaniColors.coralDeep,
              backgroundColor: Colors.white,
              onRefresh: _refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 10, 14, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Home',
                                    style: GoogleFonts.josefinSans(
                                      fontSize: 22,
                                      height: 1.1,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                      color: MtaaniColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Tap a card for actions · chat orb to message',
                                    style: GoogleFonts.josefinSans(
                                      fontSize: 13,
                                      color: MtaaniColors.muted,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Material(
                              color: Colors.white.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const LivePage()),
                                ),
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.podcasts_rounded, size: 18, color: MtaaniColors.ink),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Live',
                                        style: GoogleFonts.josefinSans(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (snap.connectionState != ConnectionState.done)
                    const SliverFillRemaining(child: LoadingBody())
                  else if (snap.hasError)
                    SliverFillRemaining(
                      child: ErrorBody(error: snap.error!, onRetry: _reload),
                    )
                  else if (empty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyLike(
                        icon: Icons.home_rounded,
                        title: 'No chatters here yet',
                        message: 'When Chatters join, they will show up here for you.',
                      ),
                    )
                  else ...[
                    ..._sectionGrid(title: 'Online now', people: online, indexOffset: 0),
                    ..._sectionGrid(
                      title: 'Trending',
                      people: trending,
                      indexOffset: online.length,
                    ),
                    ..._sectionGrid(
                      title: 'Recently offline',
                      people: offline,
                      indexOffset: online.length + trending.length,
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 28)),
                  ],
                ],
              ),
            );
          },
        ),
      ],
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
      label: Text(label, style: GoogleFonts.josefinSans(fontWeight: FontWeight.w700, color: c)),
      onPressed: onTap,
      backgroundColor: MtaaniColors.blush,
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    );
  }
}
