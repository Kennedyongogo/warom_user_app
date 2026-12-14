import 'package:flutter/material.dart';

import '../../models/person.dart';
import '../../services/warom_api.dart';
import '../../theme.dart';
import '../../widgets/person_widgets.dart';
import '../profile/person_profile_page.dart';
import '../vip/vip_page.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _country = TextEditingController();
  final _city = TextEditingController();
  String? _gender;
  bool _isVip = false;
  late Future<List<Person>> _future;

  @override
  void initState() {
    super.initState();
    _future = WaromApi.instance.discover();
    _loadVip();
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
    super.dispose();
  }

  void _search() {
    setState(() {
      _future = WaromApi.instance.discover(
        country: _country.text.trim(),
        city: _city.text.trim(),
        gender: _isVip ? _gender : null,
      );
    });
  }

  Future<void> _pickGender() async {
    if (!_isVip) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('VIP filter'),
          content: const Text('Gender filters are a VIP perk. Upgrade to filter Chatters by gender.'),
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Gender filter', style: TextStyle(fontWeight: FontWeight.w800))),
            ListTile(
              title: const Text('Any'),
              trailing: _gender == null ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.pop(ctx, ''),
            ),
            ListTile(
              title: const Text('Women'),
              trailing: _gender == 'female' ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.pop(ctx, 'female'),
            ),
            ListTile(
              title: const Text('Men'),
              trailing: _gender == 'male' ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.pop(ctx, 'male'),
            ),
            ListTile(
              title: const Text('Other'),
              trailing: _gender == 'other' ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.pop(ctx, 'other'),
            ),
            const SizedBox(height: 8),
          ],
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
        return _isVip ? 'Any gender' : 'Gender (VIP)';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const ScreenHeader(
          title: 'Discover',
          subtitle: 'Find Chatters by country, city, and VIP gender filter',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _country,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'Country',
                        prefixIcon: Icon(Icons.public_rounded),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _city,
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        hintText: 'City',
                        prefixIcon: Icon(Icons.location_city_rounded),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _search,
                    style: IconButton.styleFrom(
                      backgroundColor: MtaaniColors.coralDeep,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.search_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: Icon(
                    _isVip ? Icons.filter_alt_rounded : Icons.lock_rounded,
                    size: 18,
                    color: MtaaniColors.coralDeep,
                  ),
                  label: Text(_genderLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                  onPressed: _pickGender,
                  backgroundColor: MtaaniColors.blush,
                  side: BorderSide.none,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Person>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const LoadingBody();
              }
              if (snap.hasError) {
                return ErrorBody(error: snap.error!, onRetry: _search);
              }
              final people = snap.data ?? const <Person>[];
              if (people.isEmpty) {
                return const EmptyLike(
                  icon: Icons.explore_outlined,
                  title: 'No matches nearby',
                  message: 'Try another country or city, or clear VIP gender filters.',
                );
              }
              return RefreshIndicator(
                color: MtaaniColors.coralDeep,
                onRefresh: () async => _search(),
                child: ListView.builder(
                  itemCount: people.length,
                  itemBuilder: (context, i) {
                    final p = people[i];
                    return PersonTile(
                      person: p,
                      subtitle: 'Chatter · ${p.locationLabel}',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => PersonProfilePage(personId: p.id)),
                      ).then((_) => _search()),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
