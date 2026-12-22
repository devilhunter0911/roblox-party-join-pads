# Roblox Party Join Pads (`PartyPadSystem.luau`)

A lightweight, strictly typed (`--!strict`) Luau module for creating floor-based multiplayer matchmaking pads (`1P`, `2P`, `4P`, `8P`) in Roblox experiences.

## Features
- **Floor-Printed Queue Counters:** Automatically generates `SurfaceGui` player counts (`1P`, `2P`, `4P`, `8P`) directly on pad parts.
- **Compact Overhead Timer:** Displays a live countdown (`15s` default) as soon as the first player steps on.
- **Instant Full-Party Launch:** Launches immediately when max capacity is reached, or launches with available players when the timer hits `0`.
- **Walk-Off & Disconnect Safe:** Automatically removes players who step off the pad or leave the server.

## Quick Usage

```lua
local ServerScriptService = game:GetService("ServerScriptService")
local PartyPadSystem = require(ServerScriptService.PartyPadSystem)

local pads = PartyPadSystem.new({
	{
		Part = workspace.LobbyPads.Pad1P,
		MaxPlayers = 1,
		CountdownSeconds = 5,
		OnLaunch = function(players, padName)
			print("Launching solo match for", players[1].Name)
		end,
	},
	{
		Part = workspace.LobbyPads.Pad4P,
		MaxPlayers = 4,
		CountdownSeconds = 15,
		OnLaunch = function(players, padName)
			print("Launching squad match with", #players, "players!")
		end,
	},
})
```

## License
MIT License — free to use in any personal or commercial Roblox project.
