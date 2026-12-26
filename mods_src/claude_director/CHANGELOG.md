# Changelog

## 1.1.0

For the game 0.5.0 and newer (mod API 1.30).

- Claude reads the chat of the match, in the lobby too, and answers there with the new tool `say`. Players see "Claude: ..." and need no mod for it. What a team says to itself alone stays with the team.
- The connector in `connector/` knows its tools from the `tools.json` beside it: whoever uses it has to download it again.

## 1.0.0

For the game 0.5.0 and newer (mod API 1.30).

- An MCP server in the match: Claude sees the fight, buys enemies instead of the game's director and gives them orders.
- Six orders, to everybody, a kind or a squad: attack, surround, flank, harass, hold, fall back.
- A connector over stdio for Claude Desktop, and for a Claude that is up before the match.
