# Changelog

## 1.2.0

For the game 0.5.0 and newer (mod API 1.30).

- `map`: what stands on the map and whether it is opened: chests, altars, terminals, camps, ruins, the landing zone.
- `truce`: enemies may not strike for a time, all of them, a kind or a squad.
- `enemies` and `squad`: enemies one by one, and squads made of those who are there already.
- New orders `move` and `patrol`; `hold` and `move` take an object of the map; a distance to keep for `surround`, `harass`, `flank` and `fall_back`.
- `pause`: Claude may stop the match for up to two minutes. The host ends it with the pause key.
- Claude's lines in the chat are as bright as the players'. They were grey, as notices of the server are.
- Whoever uses the connector in `connector/` has to download it again.

## 1.1.0

For the game 0.5.0 and newer (mod API 1.30).

- Claude reads the chat of the match, in the lobby too, and answers there with the new tool `say`. Players see "Claude: ..." and need no mod for it. What a team says to itself alone stays with the team.
- The connector in `connector/` knows its tools from the `tools.json` beside it: whoever uses it has to download it again.

## 1.0.0

For the game 0.5.0 and newer (mod API 1.30).

- An MCP server in the match: Claude sees the fight, buys enemies instead of the game's director and gives them orders.
- Six orders, to everybody, a kind or a squad: attack, surround, flank, harass, hold, fall back.
- A connector over stdio for Claude Desktop, and for a Claude that is up before the match.
