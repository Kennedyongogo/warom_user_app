import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/person.dart';
import '../../services/warom_api.dart';
import '../../theme.dart';
import '../../widgets/chatter_square_card.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';
import '../chats/conversation_page.dart';
import '../profile/person_profile_page.dart';
import '../vip/vip_page.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> with TickerProviderStateMixin {
  final _country = TextEditingController();
  final _city = TextEditingController();
  String? _gender;
  bool _isVip = false;
  bool _filtersOpen = false;
  String? _chattingId;
  late Future<List<Person>> _future;
  AnimationController? _aurora;

  @override
  void initState() {
    super.initState();
    _future = WaromApi.instance.discover();
    _loadVip();
    _ensureAurora();
  }

  void _ensureAurora() {
    _aurora ??= AnimationController(vsync: this, duration: const Duration(seconds: 10))
      ..repeat(reverse: true);
  }

  Future<void> _loadVip() async {
    try {
      final me = await WaromApi.instance.vipMe();
      if (!mounted) return;
      setState(() => _isVip = me['is_vip'] == true);
    } catch (_) {}
  }

  @override
  void dispose() {
    _country.dispose();
    _city.dispose();
    _aurora?.dispose();
    _aurora = null;
    super.dispose();
  }

  void _search() {
    final next = WaromApi.instance.discover(
      country: _country.text.trim(),
      city: _city.text.trim(),
      gender: _isVip ? _gender : null,
    );
    setState(() {
      _future = next;
    });
  }

  Future<void> _refresh() async {
    final next = WaromApi.instance.discover(
      country: _country.text.trim(),
      city: _city.text.trim(),
      gender: _isVip ? _gender : null,
    );
    setState(() {
      _future = next;
    });
    await next;
  }

  Future<void> _startChat(Person person) async {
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

  void _openProfile(Person person) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, a, __) => PersonProfilePage(personId: person.id),
        transitionsBuilder: (_, a, __, child) {
          return FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(
                CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
              ),
              child: child,
            ),
          );
        },
      ),
    ).then((_) => _search());
  }

  Future<void> _pickGender() async {
    if (!_isVip) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('VIP filter', style: GoogleFonts.josefinSans(fontWeight: FontWeight.w700)),
          content: Text(
            'Gender filters are a VIP perk. Upgrade to filter Chatters by gender.',
            style: GoogleFonts.josefinSans(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: MtaaniColors.coralDeep),
              child: const Text('Get VIP'),
            ),
          ],
        ),
      );
      if (go == true && mounted) {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const VipPage()));
        await _loadVip();
      }
      return;
    }

    final picked = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: MtaaniColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                title: Text('Gender filter', style: GoogleFonts.josefinSans(fontWeight: FontWeight.w700, fontSize: 18)),
              ),
              for (final opt in [
                (null, 'Any'),
                ('female', 'Women'),
                ('male', 'Men'),
                ('other', 'Other'),
              ])
                ListTile(
                  title: Text(opt.$2, style: GoogleFonts.josefinSans(fontWeight: FontWeight.w600)),
                  trailing: (_gender == opt.$1) || (opt.$1 == null && _gender == null)
                      ? const Icon(Icons.check_rounded, color: MtaaniColors.coralDeep)
                      : null,
                  onTap: () => Navigator.pop(ctx, opt.$1 ?? ''),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _gender = picked.isEmpty ? null : picked);
    _search();
  }

  String get _genderLabel {
    switch (_gender) {
      case 'female':
        return 'Women';
      case 'male':
        return 'Men';
      case 'other':
        return 'Other';
      default:
        return _isVip ? 'Any gender' : 'Gender · VIP';
    }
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
          top: -40,
          right: -30,
          child: IgnorePointer(
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    MtaaniColors.coral.withValues(alpha: 0.18),
                    MtaaniColors.coral.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 80,
          left: -50,
          child: IgnorePointer(
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    MtaaniColors.gold.withValues(alpha: 0.12),
                    MtaaniColors.gold.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 18, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Discover',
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
                            'Chatters near you & beyond',
                            style: GoogleFonts.josefinSans(
                              fontSize: 13,
                              color: MtaaniColors.muted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _FilterToggle(
                      open: _filtersOpen,
                      onTap: () => setState(() => _filtersOpen = !_filtersOpen),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _filtersOpen
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                      child: _FilterPanel(
                        country: _country,
                        city: _city,
                        genderLabel: _genderLabel,
                        isVip: _isVip,
                        onSearch: _search,
                        onGender: _pickGender,
                      ),
                    )
                  : const SizedBox(height: 8),
            ),
            Expanded(
              child: FutureBuilder<List<Person>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const _DiscoverLoading();
                  }
                  if (snap.hasError) {
                    return ErrorBody(error: snap.error!, onRetry: _search);
                  }
                  final people = snap.data ?? const <Person>[];
                  if (people.isEmpty) {
                    return EmptyLike(
                      icon: Icons.explore_outlined,
                      title: 'No chatters here yet',
                      message: 'Try another place, or open filters to widen your search.',
                      actionLabel: 'Refresh',
                      onAction: _search,
                    );
                  }
                  return RefreshIndicator(
                    color: MtaaniColors.coralDeep,
                    backgroundColor: Colors.white,
                    onRefresh: _refresh,
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        childAspectRatio: 1,
                      ),
                      itemCount: people.length,
                      itemBuilder: (context, i) {
                        final person = people[i];
                        return ChatterSquareCard(
                          key: ValueKey(person.id),
                          index: i,
                          person: person,
                          chatting: _chattingId == person.id,
                          onTap: () => _openProfile(person),
                          onChat: () => _startChat(person),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FilterToggle extends StatelessWidget {
  final bool open;
  final VoidCallback onTap;

  const _FilterToggle({required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.8)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                open ? Icons.close_rounded : Icons.tune_rounded,
                size: 18,
                color: MtaaniColors.ink,
              ),
              const SizedBox(width: 6),
              Text(
                open ? 'Close' : 'Filter',
                style: GoogleFonts.josefinSans(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterPanel extends StatelessWidget {
  final TextEditingController country;
  final TextEditingController city;
  final String genderLabel;
  final bool isVip;
  final VoidCallback onSearch;
  final VoidCallback onGender;

  const _FilterPanel({
    required this.country,
    required this.city,
    required this.genderLabel,
    required this.isVip,
    required this.onSearch,
    required this.onGender,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: country,
                      textInputAction: TextInputAction.next,
                      style: GoogleFonts.josefinSans(fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        hintText: 'Country',
                        hintStyle: GoogleFonts.josefinSans(color: MtaaniColors.muted),
                        prefixIcon: const Icon(Icons.public_rounded, size: 20),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.9),
                      ),
                      onSubmitted: (_) => onSearch(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: city,
                      textInputAction: TextInputAction.search,
                      style: GoogleFonts.josefinSans(fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        hintText: 'City',
                        hintStyle: GoogleFonts.josefinSans(color: MtaaniColors.muted),
                        prefixIcon: const Icon(Icons.place_outlined, size: 20),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.9),
                      ),
                      onSubmitted: (_) => onSearch(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Material(
                      color: MtaaniColors.blush.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: onGender,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Icon(
                                isVip ? Icons.filter_alt_rounded : Icons.lock_rounded,
                                size: 18,
                                color: MtaaniColors.coralDeep,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  genderLabel,
                                  style: GoogleFonts.josefinSans(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: onSearch,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(52, 48),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Icon(Icons.search_rounded),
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

class _DiscoverLoading extends StatelessWidget {
  const _DiscoverLoading();

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 1,
      ),
      itemCount: 6,
      itemBuilder: (_, i) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.45, end: 0.85),
        duration: Duration(milliseconds: 700 + i * 80),
        curve: Curves.easeInOut,
        builder: (context, value, _) {
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              color: Color.lerp(MtaaniColors.blush, Colors.white, value),
            ),
          );
        },
        onEnd: () {},
      ),
    );
  }
}


