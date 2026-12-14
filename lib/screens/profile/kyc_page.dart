import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/profile.dart';
import '../../services/warom_api.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';

class KycPage extends StatefulWidget {
  const KycPage({super.key});

  @override
  State<KycPage> createState() => _KycPageState();
}

class _KycPageState extends State<KycPage> {
  late Future<_KycBundle> _future;
  String _kind = 'identity';
  final _picker = ImagePicker();
  final List<_PickedDoc> _docs = [];
  bool _submitting = false;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_KycBundle> _load() async {
    final status = await WaromApi.instance.verificationStatus();
    final items = await WaromApi.instance.verifications();
    return _KycBundle(status: status, items: items);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _pickDocument(ImageSource source) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 88, maxWidth: 2000);
      if (file == null || !mounted) return;
      setState(() => _docs.add(_PickedDoc(localPath: file.path)));
      final url = await WaromApi.instance.uploadMedia(file.path, kind: 'verification');
      if (!mounted) return;
      setState(() {
        final idx = _docs.indexWhere((d) => d.localPath == file.path);
        if (idx >= 0) _docs[idx] = _docs[idx].copyWith(remoteUrl: url, uploading: false);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _docs.removeWhere((d) => d.remoteUrl == null && d.uploading);
        });
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _picking = false);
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
                  _pickDocument(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: MtaaniColors.coralDeep),
                title: const Text('Take a photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickDocument(ImageSource.camera);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final urls = _docs
        .map((d) => d.remoteUrl)
        .whereType<String>()
        .where((u) => u.isNotEmpty)
        .toList();
    if (urls.isEmpty) {
      showWarnSnack(context, 'Add at least one document photo first');
      return;
    }
    if (_docs.any((d) => d.uploading)) {
      showWarnSnack(context, 'Wait for uploads to finish');
      return;
    }
    setState(() => _submitting = true);
    try {
      await WaromApi.instance.submitVerification(kind: _kind, documentUrls: urls);
      if (!mounted) return;
      setState(() => _docs.clear());
      showSuccessSnack(context, 'Submitted for review');
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('KYC & verification')),
      body: FutureBuilder<_KycBundle>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingBody();
          if (snap.hasError) return ErrorBody(error: snap.error!, onRetry: _reload);
          final bundle = snap.data!;
          final items = bundle.items;
          final statusLabel = '${bundle.status['verification_status'] ?? 'unverified'}';
          final isVerified = bundle.status['is_verified'] == true;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
            children: [
              SoftCard(
                child: Row(
                  children: [
                    Icon(
                      isVerified ? Icons.verified_rounded : Icons.hourglass_top_rounded,
                      color: isVerified ? MtaaniColors.like : MtaaniColors.coralDeep,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVerified ? 'Verified' : 'Status: $statusLabel',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const Text(
                            'Age and identity checks help keep WAROM safe.',
                            style: TextStyle(color: MtaaniColors.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Submit documents',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Take or upload clear photos of your ID / KYC documents.',
                      style: TextStyle(color: MtaaniColors.muted, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _kind,
                      decoration: const InputDecoration(labelText: 'Verification type'),
                      items: const [
                        DropdownMenuItem(value: 'age', child: Text('Age')),
                        DropdownMenuItem(value: 'identity', child: Text('Identity')),
                      ],
                      onChanged: (v) => setState(() => _kind = v ?? 'identity'),
                    ),
                    const SizedBox(height: 12),
                    if (_docs.isNotEmpty) ...[
                      SizedBox(
                        height: 96,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _docs.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (_, i) {
                            final doc = _docs[i];
                            return Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image(
                                    image: doc.remoteUrl != null
                                        ? NetworkImage(resolveMediaUrl(doc.remoteUrl!))
                                        : FileImage(File(doc.localPath)) as ImageProvider,
                                    width: 96,
                                    height: 96,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                if (doc.uploading)
                                  Positioned.fill(
                                    child: Container(
                                      color: Colors.black45,
                                      alignment: Alignment.center,
                                      child: const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: InkWell(
                                    onTap: () => setState(() => _docs.removeAt(i)),
                                    child: const CircleAvatar(
                                      radius: 12,
                                      backgroundColor: Colors.black54,
                                      child: Icon(Icons.close, size: 14, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    OutlinedButton.icon(
                      onPressed: (_picking || _submitting) ? null : _openPickerSheet,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(_picking ? 'Uploading…' : 'Add document photo'),
                    ),
                    const SizedBox(height: 12),
                    PillButton.primary(
                      onTap: _submitting ? null : _submit,
                      height: 48,
                      child: Text(_submitting ? 'Submitting…' : 'Submit for review'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionLabel('Your submissions'),
              if (items.isEmpty)
                const Text('No submissions yet.', style: TextStyle(color: MtaaniColors.muted))
              else
                for (final raw in items)
                  if (raw is Map)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SoftCard(
                        child: Row(
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              color: '${raw['status']}' == 'approved'
                                  ? MtaaniColors.like
                                  : MtaaniColors.coralDeep,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${raw['kind'] ?? 'Verification'}',
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    '${raw['status'] ?? 'pending'}',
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

class _KycBundle {
  final Map<String, dynamic> status;
  final List<dynamic> items;
  const _KycBundle({required this.status, required this.items});
}

class _PickedDoc {
  final String localPath;
  final String? remoteUrl;
  final bool uploading;

  const _PickedDoc({
    required this.localPath,
    this.remoteUrl,
    this.uploading = true,
  });

  _PickedDoc copyWith({String? remoteUrl, bool? uploading}) => _PickedDoc(
        localPath: localPath,
        remoteUrl: remoteUrl ?? this.remoteUrl,
        uploading: uploading ?? this.uploading,
      );
}
