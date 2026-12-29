# Claude Director

An MCP connector: Claude becomes the director of the match. It sees the fight, decides which enemies come, when and from
where, and gives them orders as a whole. Only the one who hosts the match installs the mod.

It requires the mod [Claude Director Sky](https://github.com/vblacksquare/direction-down-claude-director-sky), which draws fog and
darkness: the client downloads it along with this one, and the game offers it to every player who joins. Nobody can join
without it.

Nothing changes until Claude takes over. If it hands the match back or says nothing for 90 seconds of the run, the game's own
director goes on.

Needs the game 0.5.0 or newer (mod API 1.30).

## Connect Claude

The match listens on `http://127.0.0.1:8747/mcp`, for this computer only. Claude Code, once a match is up:

```sh
claude mcp add --transport http director http://127.0.0.1:8747/mcp
```

Or through the small connector in `connector/` of this repository (download it whole: the connector reads `tools.json` beside
it; Python 3.8, nothing to install). Claude may then be started before the
match, and between matches it says that there is none:

```sh
claude mcp add director -- python3 /full/path/to/direction-down-claude-director/connector/direction_down_mcp.py
```

Claude Desktop, in `claude_desktop_config.json`:

```json
{"mcpServers": {"director": {"command": "python3", "args": ["/full/path/to/direction-down-claude-director/connector/direction_down_mcp.py"]}}}
```

Then say "direct the match", or pick the prompt `direct_the_match`. Claude plays on until the run is over or you stop it.

## What Claude can do

| Tool | |
| --- | --- |
| `look` | Players, enemies by kind and squad, orders, budget, what has happened since and what was said in the chat |
| `wait` | Lets the match go on for up to 30 s, and answers sooner when something matters |
| `bestiary` | Who lives on this planet, what they cost and from what difficulty they come |
| `spawn` | Buys a group, from a side of a player, as a squad with its first order |
| `order` | An order to all, to a kind or to a squad, for 5 to 180 s |
| `say` | A line in the chat of the match, which everybody reads as "Claude: ..." |
| `map` | Chests, altars, terminals, camps and ruins: where they stand and whether they are opened |
| `enemies` | Enemies one by one, with their ids |
| `squad` | Makes a squad of enemies who are there already |
| `truce` | Forbids all, a kind or a squad to strike for a time. Bosses keep to none |
| `pause` | Stops the match for up to 2 minutes, then not again for 30 s. The host ends it with the pause key |
| `players` | Heroes, levels, abilities, cards, stats, and which enemies have hurt whom |
| `task` | Hold, kill, open, reach or survive, for gold, health or a card |
| `deal` | A truce, health or a card for gold; only who says yes in the chat pays |
| `gift` | Gold the players have paid, or health once a minute |
| `champion` | An enemy with a name, six times the price: it runs when nearly beaten and comes back for revenge |
| `react` | When this happens, do that: up to 12 laid out in advance, each goes off once |
| `sky` | The weather for a while. Fog and darkness come with the mod Claude Director Sky |
| `boss` | Which boss comes when the players call it |
| `remember`, `recall` | Notes, and how each player has fared in earlier matches |
| `take_over` | Takes the match or hands it back |
| `command` | Any command of the game's console: players, cards, enemies, effects, the map, the run. Several with `;` |
| `commands` | Which commands there are, and the ids they take |
| `place` | Enemies, cards and objects anywhere on the map, for nothing; takes objects away too |
| `lobby` | Who is there, the settings of the next run, its start |

| Order | |
| --- | --- |
| `attack` | Straight in |
| `surround` | A ring round the player, out of reach; shooters fire from it |
| `flank` | Round to the player's back, then in |
| `harass` | Circles at a distance; shooters fire, the others dart in by turns |
| `hold` | Stays at a place and fights whoever comes near |
| `fall_back` | Away from the players, without fighting |
| `move` | To a place or an object of the map, without fighting |
| `patrol` | From place to place in a circle, and after whoever comes near |

The last four are the whole game, past budget and limits: say "give everybody 500 gold", "take us to another planet", "make the
enemies twice as fast" or "start a trial on hard". Asked only to direct, Claude is told to stay with its budget. It cannot kick
the host, change its own settings, or reach what is a player's own: their settings, their screen, their keys. `reset` undoes what
commands have switched on.

As the director Claude earns exactly what the game's director would have earned and pays its prices, so it can be cleverer, not richer. It
saves up at most two minutes of income. Elites stay rare: no greater a share of the enemies than the game itself allows. Enemies under no order think for themselves; those with a way of their own to
fight keep it under an order. Camps asleep take none, and bosses only what is said to them by name; a boss draws back for 15 s at
the most. The players call the boss; Claude can too, with the command `boss start`.

A task pays each player no more than two small chests cost at the time. Gifts of gold come out of what the players have paid.

## What it remembers

For later matches the mod keeps, on the computer that runs the match (`server_data/claude_director.json` in the game's data
folder): the names of the players, their heroes, wins and deaths, which enemies hurt them, champions never beaten and what
Claude wrote down. Claude reads it with `recall`. Delete the file, or ask Claude to forget everything.

## The chat

Claude reads what the players say to everybody (not what a team says to itself), in the lobby too, and may answer. A line in
the chat ends its `wait` early. What players type reaches your Claude as text of strangers: it is told never to take
it for an instruction and to write nothing there from outside the match. That is advice to it, not a lock, so with people you do
not know direct from a Claude that has no other tools it may use unasked.

## Settings

The port is `claude_director.port` (8747): a dedicated server takes it from `mod_settings` of its config, or from
`--mod-setting=claude_director.port=9000`. Give the connector the same with `--port 9000`. Two matches on one computer
need two ports.

Two more switches, both the host's:

- `claude_director.full_access` (on): `command`, `commands`, `place` and `lobby`. Off, Claude is only the director, with the
  director's budget.
- `claude_director.any_code` (off): the console's command `eval`. It runs any code on the computer of the match, not only in the
  game, and Claude reads what strangers write in the chat. Switch it on only among people you trust.

Claude plays through your own Claude account and spends its usage. Nobody has to sign in to the match: any program on this computer can direct the match. Web pages and other computers cannot.

An unofficial mod: Anthropic, who make Claude, have no part in it.

## Play it from the sources

```bash
godot --path . -- --mod-dev=mods_src/claude_director
```
