import 'package:flutter/material.dart';

import '../../models/account.dart';
import '../../models/profile.dart';
import '../../services/mtaani_api.dart';
import '../../theme.dart';
import '../../widgets/profile_fields.dart';

import 'onboarding_flow.dart';

class BasicsStepPage extends StatefulWidget {
  const BasicsStepPage({super.key});

  @override
  State<BasicsStepPage> createState() => _BasicsStepPageState();
}

class _BasicsStepPageState extends State<BasicsStepPage> {
  final _me = MtaaniApi.instance.me!;
  late final _name = TextEditingController(text: _me.name);
  late Gender? _gender = _me.name.isEmpty ? null : _me.gender;
  late ShowMe? _showMe = _me.name.isEmpty ? null : _me.showMe;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _name.text.trim().length >= 2 && _gender != null && _showMe != null;
    return OnboardingScaffold(
      step: OnboardingStep.basics,
      title: 'Tell us about you',
      subtitle: 'We only show you to people looking for someone like you, and the other way round.',
      busy: _busy,
      primaryLabel: 'Continue',
      onPrimary: ready
          ? () => submitStep(
                context,
                () => MtaaniApi.instance.saveBasics(name: _name.text, gender: _gender!, showMe: _showMe!),
                OnboardingStep.photos,
                setBusy: (b) => setState(() => _busy = b),
              )
          : null,
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          maxLength: 30,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'First name', helperText: 'This is how you\'ll appear on Warom'),
        ),
        const SizedBox(height: 18),
        const FieldLabel('I am a'),
        ChoiceRow<Gender?>(
          options: Gender.values,
          value: _gender,
          label: (g) => g!.label,
          onChanged: (g) => setState(() => _gender = g),
        ),
        const SizedBox(height: 22),
        const FieldLabel('Show me'),
        ChoiceRow<ShowMe?>(
          options: ShowMe.values,
          value: _showMe,
          label: (s) => s!.label,
          onChanged: (s) => setState(() => _showMe = s),
        ),
      ],
    );
  }
}

class PhotosStepPage extends StatefulWidget {
  const PhotosStepPage({super.key});

  @override
  State<PhotosStepPage> createState() => _PhotosStepPageState();
}

class _PhotosStepPageState extends State<PhotosStepPage> {
  late List<String> _photos = [...MtaaniApi.instance.me!.photos];
  List<String> _covers = [];
  bool _busy = false;
  bool _uploading = false;

  @override
  Widget build(BuildContext context) {
    final canContinue = _photos.isNotEmpty && !_uploading && !_busy;
    return OnboardingScaffold(
      step: OnboardingStep.photos,
      title: 'Add your photos',
      subtitle: _uploading
          ? 'Hang tight — your photo is uploading. Continue unlocks when it’s done.'
          : 'Add at least one clear profile photo. Cover photos are optional.',
      busy: _busy || _uploading,
      primaryLabel: _uploading ? 'Uploading…' : 'Continue',
      onPrimary: !canContinue
          ? null
          : () => submitStep(
                context,
                () => MtaaniApi.instance.savePhotos(_photos, coverPhotos: _covers),
                OnboardingStep.about,
                setBusy: (b) => setState(() => _busy = b),
              ),
      children: [
        const FieldLabel('Profile photos'),
        PhotoGrid(
          photos: _photos,
          upload: MtaaniApi.instance.uploadPhoto,
          onChanged: (p) => setState(() => _photos = p),
          onUploadingChanged: (v) => setState(() => _uploading = v),
        ),
        const SizedBox(height: 18),
        const FieldLabel('Cover photos', hint: 'Optional'),
        PhotoGrid(
          photos: _covers,
          upload: MtaaniApi.instance.uploadCover,
          limit: 4,
          onChanged: (p) => setState(() => _covers = p),
          onUploadingChanged: (v) => setState(() => _uploading = v),
        ),
        const SizedBox(height: 16),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.shield_outlined, size: 16, color: MtaaniColors.muted),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Photos are reviewed before your profile goes live. Nudity, other people\'s photos and contact '
                'details aren\'t allowed.',
                style: TextStyle(fontSize: 13, color: MtaaniColors.muted, height: 1.4),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class LocationStepPage extends StatefulWidget {
  const LocationStepPage({super.key});

  @override
  State<LocationStepPage> createState() => _LocationStepPageState();
}

class _LocationStepPageState extends State<LocationStepPage> {
  final _country = TextEditingController();
  final _city = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _country.dispose();
    _city.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _country.text.trim().isNotEmpty && _city.text.trim().isNotEmpty;
    return OnboardingScaffold(
      step: OnboardingStep.location,
      title: 'Where are you?',
      subtitle: 'Country and city help chatters and matches find people near them.',
      busy: _busy,
      primaryLabel: 'Continue',
      onPrimary: ready
          ? () => submitStep(
                context,
                () => MtaaniApi.instance.saveLocationFields(
                  country: _country.text,
                  city: _city.text,
                ),
                OnboardingStep.activate,
                setBusy: (b) => setState(() => _busy = b),
              )
          : null,
      children: [
        TextField(
          controller: _country,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Country',
            hintText: 'e.g. Kenya',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _city,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'City / State',
            hintText: 'e.g. Nairobi',
          ),
        ),
      ],
    );
  }
}

class AboutStepPage extends StatefulWidget {
  const AboutStepPage({super.key});

  @override
  State<AboutStepPage> createState() => _AboutStepPageState();
}

class _AboutStepPageState extends State<AboutStepPage> {
  final _me = MtaaniApi.instance.me!;
  late final _bio = TextEditingController(text: _me.bio);
  late final _work = TextEditingController(text: _me.work ?? '');
  late List<String> _interests = [..._me.interests];
  bool _busy = false;

  @override
  void dispose() {
    _bio.dispose();
    _work.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _interests.length >= 3 && _bio.text.trim().length >= 10;
    return OnboardingScaffold(
      step: OnboardingStep.about,
      title: 'Show your personality',
      subtitle: 'Pick 3 to 5 interests and write a short bio. Matches love a good conversation starter.',
      busy: _busy,
      primaryLabel: 'Continue',
      onPrimary: ready
          ? () => submitStep(
                context,
                () => MtaaniApi.instance.saveAbout(bio: _bio.text, interests: _interests, work: _work.text),
                OnboardingStep.location,
                setBusy: (b) => setState(() => _busy = b),
              )
          : null,
      children: [
        FieldLabel('Interests', hint: '${_interests.length}/$maxInterests'),
        InterestsPicker(selected: _interests, onChanged: (i) => setState(() => _interests = i)),
        const SizedBox(height: 22),
        const FieldLabel('Bio'),
        TextField(
          controller: _bio,
          maxLines: 4,
          maxLength: 300,
          scrollPadding: const EdgeInsets.only(bottom: 120),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Weekend plans, favourite food, what makes you laugh...'),
        ),
        const SizedBox(height: 6),
        const FieldLabel('Work', hint: 'Optional'),
        TextField(
          controller: _work,
          scrollPadding: const EdgeInsets.only(bottom: 120),
          decoration: const InputDecoration(hintText: 'What do you do?'),
        ),
      ],
    );
  }
}
