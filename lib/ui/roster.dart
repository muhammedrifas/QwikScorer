import 'package:flutter/material.dart';

import '../domain/model.dart';
import '../domain/match.dart';
import '../state/archive.dart';
import 'directory.dart';
import '../domain/players.dart';

class RosterForm extends StatefulWidget {
  final Game game;
  final MatchArchive archive;
  const RosterForm(this.game, this.archive, {super.key});
  @override
  State<RosterForm> createState() => _RosterState();
}

class _RosterState extends State<RosterForm> {
  int team = 0;
  late final squad = Squad(widget.game.players);
  String? identity(Player p) => p.profile ?? widget.archive.named(p.name)?.id;
  Set<String> assigned(int side) => squad.players.values
      .where((p) => p.team == side)
      .map(identity)
      .whereType<String>()
      .toSet();
  Future<void> paste() async {
    String input = '';
    final names = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Add to ${widget.game.teams[team]}'),
        content: TextField(
          minLines: 2,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'One per line or separated by commas',
          ),
          onChanged: (v) => input = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, input),
            child: const Text('Add names'),
          ),
        ],
      ),
    );
    if (names == null || !mounted) return;
    final blocked = squad.players.values.map((p) => nameKey(p.name)).toSet();
    var reused = 0;
    for (final text in names.split(RegExp(r'[,\n]'))) {
      final name = cleanName(text);
      if (name.isEmpty || !blocked.add(nameKey(name))) continue;
      final profile = widget.archive.named(name);
      if (profile?.removed == true) continue;
      if (profile != null) reused++;
      final id = squad.add(team, 'Player', profile?.name ?? name);
      if (profile != null)
        squad.players[id] = Player(
          id,
          team,
          squad.players[id]!.fallback,
          profile.name,
          profile.id,
        );
    }
    setState(() {});
    if (reused > 0)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Selected $reused existing player profiles.')),
      );
  }

  @override
  Widget build(BuildContext c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<int>(
        segments: [
          for (int i = 0; i < 2; i++)
            ButtonSegment(value: i, label: Text(widget.game.teams[i])),
        ],
        selected: {team},
        onSelectionChanged: (s) => setState(() => team = s.single),
      ),
      const SizedBox(height: 12),
      MemberPicker(
        widget.archive,
        assigned(team),
        (id) {
          setState(() {
            final existing = squad.players.values
                .where((p) => identity(p) == id)
                .toList();

            if (existing.isNotEmpty) {
              // Removing a player leaves their global profile intact.
              squad.players.remove(existing.single.id);
            } else {
              final p = widget.archive.profiles[id]!;
              final local = squad.add(team, 'Player', p.name);
              squad.players[local] = Player(
                local,
                team,
                squad.players[local]!.fallback,
                p.name,
                id,
              );
            }
          });
        },
        blocked: {
          // Players on the other side must be removed there first.
          ...assigned(1 - team),
          for (final p in squad.players.values)
            if (rosterLocks(widget.game).contains(p.id) && identity(p) != null)
              identity(p)!,
        },
      ),
      TextButton(onPressed: paste, child: const Text('Paste multiple names')),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () =>
            Navigator.pop(c, widget.game.copy(players: squad.players)),
        child: const Text('Save team players'),
      ),
    ],
  );
}

class TournamentRoster extends StatefulWidget {
  final MatchArchive archive;
  final Tournament series;
  const TournamentRoster(this.archive, this.series, {super.key});
  @override
  State<TournamentRoster> createState() => _TournamentRosterState();
}

class _TournamentRosterState extends State<TournamentRoster> {
  int team = 0;
  @override
  Widget build(BuildContext c) => ListenableBuilder(
    listenable: widget.archive,
    builder: (c, _) {
      Set<String> members(int i) =>
          (widget.archive.squads[MatchArchive.squadKey(widget.series.id, i)] ??
                  [])
              .toSet();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int>(
            initialValue: team,
            items: [
              for (int i = 0; i < widget.series.teams.length; i++)
                DropdownMenuItem(value: i, child: Text(widget.series.teams[i])),
            ],
            onChanged: (i) => setState(() => team = i!),
          ),
          const SizedBox(height: 12),
          MemberPicker(
            widget.archive,
            members(team),
            (id) async {
              final selection = members(team);
              if (!selection.remove(id)) selection.add(id);
              await playerAction(
                c,
                () => widget.archive.teamRoster(
                  widget.series.id,
                  team,
                  selection.toList(),
                ),
              );
            },
            blocked: {
              for (int i = 0; i < widget.series.teams.length; i++)
                if (i != team) ...members(i),
            },
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Done'),
          ),
        ],
      );
    },
  );
}
