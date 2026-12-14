import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/person.dart';
import '../theme.dart';

/// Square photo card used on Home and Discover.
/// Tap body → [onTap]; chat orb → [onChat].
class ChatterSquareCard extends StatefulWidget {
  final Person person;
  final int index;
  final bool chatting;
  final VoidCallback onTap;
  final VoidCallback onChat;

  const ChatterSquareCard({
    super.key,
    required this.person,
    required this.onTap,
    required this.onChat,
    this.index = 0,
    this.chatting = false,
  });

  @override
  State<ChatterSquareCard> createState() => _ChatterSquareCardState();
}

class _ChatterSquareCardState extends State<ChatterSquareCard> with SingleTickerProviderStateMixin {
  AnimationController? _in;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ensureIn();
  }

  void _ensureIn() {
    _in ??= AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 420 + (widget.index % 6) * 50),
    );
    if (_in!.status == AnimationStatus.dismissed) {
      Future.delayed(Duration(milliseconds: 36 * widget.index), () {
        if (mounted) _in?.forward();
      });
    }
  }

  @override
  void dispose() {
    _in?.dispose();
    _in = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _ensureIn();
    final person = widget.person;
    final url = person.avatarUrl;
    final online = person.isOnline;
    final anim = _in!;

    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(anim.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 16),
            child: Transform.scale(scale: 0.96 + (t * 0.04), child: child),
          ),
        );
      },
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: Material(
          color: Colors.transparent,
          child: Listener(
            onPointerDown: (_) => setState(() => _pressed = true),
            onPointerUp: (_) => setState(() => _pressed = false),
            onPointerCancel: (_) => setState(() => _pressed = false),
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(24),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (url != null && url.isNotEmpty)
                        Image.network(
                          url,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _FallbackPortrait(name: person.displayName),
                        )
                      else
                        _FallbackPortrait(name: person.displayName),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x3D0E0A0C),
                              Color(0x00000000),
                              Color(0x14000000),
                              Color(0xCC140E12),
                            ],
                            stops: [0, 0.28, 0.55, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 11,
                        left: 11,
                        child: PresenceBadge(online: online),
                      ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: ChatOrb(
                          busy: widget.chatting,
                          onTap: widget.chatting ? null : widget.onChat,
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              person.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.josefinSans(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16.5,
                                height: 1.1,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              person.locationLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.josefinSans(
                                color: Colors.white.withValues(alpha: 0.82),
                                fontWeight: FontWeight.w500,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (person.isVip)
                        Positioned(
                          bottom: 12,
                          right: 12,
                          child: Icon(
                            Icons.workspace_premium_rounded,
                            size: 16,
                            color: MtaaniColors.gold.withValues(alpha: 0.95),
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
}

class PresenceBadge extends StatefulWidget {
  final bool online;

  const PresenceBadge({super.key, required this.online});

  @override
  State<PresenceBadge> createState() => _PresenceBadgeState();
}

class _PresenceBadgeState extends State<PresenceBadge> with SingleTickerProviderStateMixin {
  AnimationController? _pulse;

  @override
  void initState() {
    super.initState();
    _ensurePulse();
  }

  void _ensurePulse() {
    _pulse ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
    if (widget.online && !(_pulse?.isAnimating ?? false)) {
      _pulse!.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PresenceBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensurePulse();
    if (widget.online && !(_pulse?.isAnimating ?? false)) {
      _pulse?.repeat();
    } else if (!widget.online && (_pulse?.isAnimating ?? false)) {
      _pulse
        ?..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse?.dispose();
    _pulse = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _ensurePulse();
    final pulse = _pulse!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.38),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: pulse,
                builder: (context, _) {
                  final wave = widget.online ? (math.sin(pulse.value * math.pi * 2) + 1) / 2 : 0.0;
                  return Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: widget.online ? MtaaniColors.like : const Color(0xFFC4BBC4),
                      shape: BoxShape.circle,
                      boxShadow: widget.online
                          ? [
                              BoxShadow(
                                color: MtaaniColors.like.withValues(alpha: 0.35 + wave * 0.35),
                                blurRadius: 4 + wave * 4,
                              ),
                            ]
                          : null,
                    ),
                  );
                },
              ),
              const SizedBox(width: 6),
              Text(
                widget.online ? 'Online' : 'Offline',
                style: GoogleFonts.josefinSans(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatOrb extends StatelessWidget {
  final bool busy;
  final VoidCallback? onTap;

  const ChatOrb({super.key, required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Ink(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFF6B74), MtaaniColors.coralDeep],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.5),
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(11),
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.chat_bubble_rounded, size: 18, color: Colors.white),
        ),
      ),
    );
  }
}

class _FallbackPortrait extends StatelessWidget {
  final String name;

  const _FallbackPortrait({required this.name});

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFD4CC), Color(0xFFFFB3AE), Color(0xFFEF3F55)],
        ),
      ),
      child: Center(
        child: Text(
          letter,
          style: GoogleFonts.josefinSans(
            fontSize: 48,
            fontWeight: FontWeight.w800,
            color: Colors.white.withValues(alpha: 0.92),
          ),
        ),
      ),
    );
  }
}
