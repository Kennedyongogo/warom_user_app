import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/profile.dart';
import '../../services/warom_api.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';

class LockedPhotosPage extends StatefulWidget {
  const LockedPhotosPage({super.key});

  @override
  State<LockedPhotosPage> createState() => _LockedPhotosPageState();
}

class _LockedPhotosPageState extends State<LockedPhotosPage> {
  late Future<List<dynamic>> _future;
  final _picker = ImagePicker();
  final _price = TextEditingController(text: '50');
  final _caption = TextEditingController();
  String? _localPreview;
  String? _uploadedUrl;
  bool _uploading = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _future = WaromApi.instance.myLockedPhotos();
  }

  @override
  void dispose() {
    _price.dispose();
    _caption.dispose();
    super.dispose();
  }

  void _reload() => setState(() => _future = WaromApi.instance.myLockedPhotos());

  Future<void> _pickPhoto(ImageSource source) async {
    final file = await _picker.pickImage(source: source, imageQuality: 88, maxWidth: 1800);
    if (file == null || !mounted) return;
    setState(() {
      _localPreview = file.path;
      _uploadedUrl = null;
      _uploading = true;
    });
    try {
      final url = await WaromApi.instance.uploadMedia(file.path, kind: 'locked');
      if (!mounted) return;
      setState(() {
        _uploadedUrl = url;
        _uploading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _localPreview = null;
        _uploading = false;
      });
      showApiError(context, e);
    }
  }

  void _openPickerSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: MtaaniColors.coralDeep),
                title: const Text('Choose from gallery'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: MtaaniColors.coralDeep),
                title: const Text('Take a photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto(ImageSource.camera);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _create() async {
    final price = int.tryParse(_price.text.trim()) ?? 0;
    if (_uploadedUrl == null || _uploadedUrl!.isEmpty || price <= 0) {
      showWarnSnack(context, 'Pick a photo and set a coin price');
      return;
    }
    if (_uploading) {
      showWarnSnack(context, 'Wait for the upload to finish');
      return;
    }
    setState(() => _saving = true);
    try {
      await WaromApi.instance.createLockedPhoto(
        mediaUrl: _uploadedUrl!,
        coinPrice: price,
        caption: _caption.text.trim().isEmpty ? null : _caption.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _localPreview = null;
        _uploadedUrl = null;
        _caption.clear();
      });
      showSuccessSnack(context, 'Locked photo added');
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Locked photos')),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingBody();
          if (snap.hasError) return ErrorBody(error: snap.error!, onRetry: _reload);
          final items = snap.data ?? const [];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
            children: [
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Add locked photo', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    if (_localPreview != null)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image(
                              image: _uploadedUrl != null
                                  ? NetworkImage(resolveMediaUrl(_uploadedUrl!))
                                  : FileImage(File(_localPreview!)) as ImageProvider,
                              width: double.infinity,
                              height: 180,
                              fit: BoxFit.cover,
                            ),
                          ),
                          if (_uploading)
                            Positioned.fill(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.black45,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                alignment: Alignment.center,
                                child: const CircularProgressIndicator(color: Colors.white),
                              ),
                            ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => setState(() {
                                _localPreview = null;
                                _uploadedUrl = null;
                                _uploading = false;
                              }),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ),
                        ],
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: (_uploading || _saving) ? null : _openPickerSheet,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('Choose photo'),
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _price,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(hintText: 'Coin price'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _caption,
                      decoration: const InputDecoration(hintText: 'Caption (optional)'),
                    ),
                    const SizedBox(height: 12),
                    PillButton.primary(
                      onTap: (_saving || _uploading) ? null : _create,
                      height: 48,
                      child: Text(_saving ? 'Saving…' : 'Publish'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionLabel('Yours'),
              if (items.isEmpty)
                const EmptyLike(
                  icon: Icons.lock_outline_rounded,
                  title: 'No locked photos',
                  message: 'Sell unlockable photos to earn coins.',
                )
              else
                for (final raw in items)
                  if (raw is Map)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SoftCard(
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 56,
                                height: 56,
                                child: '${raw['media_url'] ?? ''}'.isEmpty
                                    ? const ColoredBox(
                                        color: MtaaniColors.blush,
                                        child: Icon(Icons.lock_rounded, color: MtaaniColors.coralDeep),
                                      )
                                    : Image.network(
                                        resolveMediaUrl('${raw['media_url']}'),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const ColoredBox(
                                          color: MtaaniColors.blush,
                                          child: Icon(
                                            Icons.lock_rounded,
                                            color: MtaaniColors.coralDeep,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${raw['caption'] ?? 'Locked photo'}',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    '${raw['coin_price'] ?? 0} coins',
                                    style: const TextStyle(color: MtaaniColors.muted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ],
          );
        },
      ),
    );
  }
}
