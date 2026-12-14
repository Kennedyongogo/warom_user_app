import 'package:flutter/material.dart';

import '../../models/profile.dart';
import '../../services/warom_api.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';

/// Buyer UI: spend coins to unlock a Chatter's private photos.
Future<void> showUnlockPhotosSheet(
  BuildContext context, {
  required String ownerId,
  required String ownerName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _UnlockPhotosSheet(ownerId: ownerId, ownerName: ownerName),
  );
}

class _UnlockPhotosSheet extends StatefulWidget {
  final String ownerId;
  final String ownerName;

  const _UnlockPhotosSheet({required this.ownerId, required this.ownerName});

  @override
  State<_UnlockPhotosSheet> createState() => _UnlockPhotosSheetState();
}

class _UnlockPhotosSheetState extends State<_UnlockPhotosSheet> {
  late Future<List<dynamic>> _future;
  String? _unlockingId;

  @override
  void initState() {
    super.initState();
    _future = WaromApi.instance.lockedPhotosForOwner(widget.ownerId);
  }

  void _reload() => setState(() {
        _future = WaromApi.instance.lockedPhotosForOwner(widget.ownerId);
      });

  Future<void> _unlock(Map raw) async {
    final id = '${raw['id'] ?? ''}';
    if (id.isEmpty || _unlockingId != null) return;
    final price = (raw['coin_price'] as num?)?.toInt() ?? 0;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlock photo'),
        content: Text('Spend $price coins to unlock this private photo from ${widget.ownerName}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: MtaaniColors.coralDeep),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _unlockingId = id);
    try {
      await WaromApi.instance.unlockLockedPhoto(id);
      if (!mounted) return;
      showSuccessSnack(context, 'Photo unlocked');
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _unlockingId = null);
    }
  }

  void _preview(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: InteractiveViewer(
          child: Image.network(
            resolveMediaUrl(url),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const SizedBox(
              height: 200,
              child: Center(child: Icon(Icons.broken_image_outlined)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.72;
    return SafeArea(
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: MtaaniColors.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.ownerName}\'s private photos',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                  ),
                  IconButton(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Spend coins to unlock. Unlocked photos stay available on your account.',
                style: TextStyle(color: MtaaniColors.muted, fontSize: 13),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<dynamic>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const LoadingBody();
                  }
                  if (snap.hasError) {
                    return ErrorBody(error: snap.error!, onRetry: _reload);
                  }
                  final photos = snap.data ?? const [];
                  if (photos.isEmpty) {
                    return const EmptyLike(
                      icon: Icons.lock_outline_rounded,
                      title: 'No private photos',
                      message: 'This chatter has not listed any locked photos yet.',
                    );
                  }
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.78,
                    ),
                    itemCount: photos.length,
                    itemBuilder: (context, i) {
                      final raw = photos[i];
                      if (raw is! Map) return const SizedBox.shrink();
                      final unlocked = raw['unlocked'] == true;
                      final thumb = '${raw['thumbnail_url'] ?? raw['media_url'] ?? ''}';
                      final media = '${raw['media_url'] ?? ''}';
                      final price = (raw['coin_price'] as num?)?.toInt() ?? 0;
                      final caption = '${raw['caption'] ?? ''}';
                      final busy = _unlockingId == '${raw['id']}';

                      return Material(
                        color: MtaaniColors.blush,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: unlocked
                              ? () {
                                  final url = media.isNotEmpty ? media : thumb;
                                  if (url.isNotEmpty) _preview(url);
                                }
                              : () => _unlock(raw),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (unlocked && (media.isNotEmpty || thumb.isNotEmpty))
                                Image.network(
                                  resolveMediaUrl(media.isNotEmpty ? media : thumb),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const ColoredBox(
                                    color: MtaaniColors.blush,
                                    child: Icon(Icons.image_not_supported_outlined),
                                  ),
                                )
                              else if (thumb.isNotEmpty)
                                ColorFiltered(
                                  colorFilter: const ColorFilter.mode(
                                    Colors.black54,
                                    BlendMode.darken,
                                  ),
                                  child: Image.network(
                                    resolveMediaUrl(thumb),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const ColoredBox(
                                      color: MtaaniColors.blush,
                                    ),
                                  ),
                                )
                              else
                                const ColoredBox(
                                  color: MtaaniColors.blush,
                                  child: Icon(Icons.lock_rounded, size: 36, color: MtaaniColors.muted),
                                ),
                              if (!unlocked)
                                Center(
                                  child: busy
                                      ? const CircularProgressIndicator(color: Colors.white)
                                      : Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.lock_rounded, color: Colors.white, size: 28),
                                            const SizedBox(height: 6),
                                            Text(
                                              '$price coins',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              if (unlocked)
                                const Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Icon(Icons.lock_open_rounded, color: Colors.white, size: 20),
                                ),
                              if (caption.isNotEmpty)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(8),
                                    color: Colors.black45,
                                    child: Text(
                                      caption,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white, fontSize: 12),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
