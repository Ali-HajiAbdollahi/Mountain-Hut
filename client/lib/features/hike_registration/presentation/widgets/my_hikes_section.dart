import 'package:flutter/material.dart';
import '../../../../core/network/mountain_hut_api.dart';

class MyHikesSection extends StatefulWidget {
  const MyHikesSection({required this.api, super.key});
  final MountainHutApi api;
  @override
  State<MyHikesSection> createState() => _MyHikesSectionState();
}

class _MyHikesSectionState extends State<MyHikesSection> {
  List<Map<String, dynamic>> _hikes = [];
  bool _loading = true;
  int? _busy;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final result = await widget.api.myOpenHikes();
      if (mounted) setState(() => _hikes = result);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException
          ? e.message : 'Unable to load hikes. Please retry.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirm(Map<String, dynamic> hike) async {
    final id = (hike['hID'] as num).toInt();
    if (_busy != null) return;
    setState(() => _busy = id);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm safe arrival?'),
        content: Text('Mark your hike to ${hike['destination']} as safely completed?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep hike open')),
          FilledButton(onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm safe arrival')),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed != true) { setState(() => _busy = null); return; }
    try {
      await widget.api.confirmSafeArrival(id);
      if (!mounted) return;
      setState(() => _hikes.removeWhere((h) => h['hID'] == id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Safe arrival confirmed.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e is ApiException ? e.message : 'Unable to confirm. Please retry.'),
      ));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('My Hikes', style: Theme.of(context).textTheme.titleLarge)),
          IconButton(onPressed: _loading || _busy != null ? null : _load,
              tooltip: 'Refresh hikes', icon: const Icon(Icons.refresh)),
        ]),
        if (_loading) const LinearProgressIndicator()
        else if (_error != null) ...[
          Text(_error!),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ] else if (_hikes.isEmpty) const Text('No open hikes.')
        else ..._hikes.map((hike) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${hike['destination']}'),
            Text('Departure: ${hike['departure_time']}'),
            Text('Expected return: ${hike['expected_return']}'),
            FilledButton(onPressed: _busy != null ? null : () => _confirm(hike),
              child: Text(_busy == hike['hID'] ? 'Please wait…' : 'Confirm safe arrival')),
          ]),
        )),
      ]),
    ));
  }
}