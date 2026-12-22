--!strict
--[[
	PartyPadSystem.luau
	Open-source floor matchmaking pad controller for Roblox experiences.
	Supports 1P, 2P, 4P, and 8P floor queues with dynamic countdowns,
	early start when full, and clean disconnect/leave handling.

	License: MIT
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

export type PadConfig = {
	Part: BasePart,
	MaxPlayers: number,
	CountdownSeconds: number?,
	OnLaunch: (players: { Player }, padName: string) -> (),
}

type PadState = {
	Config: PadConfig,
	Queue: { Player },
	TimeRemaining: number?,
	Launching: boolean,
	FloorLabel: TextLabel?,
	TimerLabel: TextLabel?,
}

local PartyPadSystem = {}
PartyPadSystem.__index = PartyPadSystem

local ACTIVE_PLAYER_PAD: { [Player]: PadState } = {}

local function createPadVisuals(part: BasePart, maxPlayers: number): (TextLabel, TextLabel)
	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "PartyFloorGui"
	surfaceGui.Face = Enum.NormalId.Top
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surfaceGui.PixelsPerStud = 30
	surfaceGui.Parent = part

	local floorLabel = Instance.new("TextLabel")
	floorLabel.Name = "CountLabel"
	floorLabel.Size = UDim2.fromScale(1, 1)
	floorLabel.BackgroundTransparency = 1
	floorLabel.Font = Enum.Font.FredokaOne
	floorLabel.TextScaled = true
	floorLabel.TextColor3 = Color3.new(1, 1, 1)
	floorLabel.Text = string.format("%dP\n0 / %d", maxPlayers, maxPlayers)
	floorLabel.Parent = surfaceGui

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PartyTimerGui"
	billboard.Size = UDim2.fromOffset(110, 32)
	billboard.StudsOffset = Vector3.new(0, 4.5, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = part

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.Size = UDim2.fromScale(1, 1)
	timerLabel.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
	timerLabel.BackgroundTransparency = 0.2
	timerLabel.Font = Enum.Font.GothamBold
	timerLabel.TextSize = 14
	timerLabel.TextColor3 = Color3.fromRGB(255, 225, 85)
	timerLabel.Text = "STEP ON TO JOIN"
	timerLabel.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = timerLabel

	return floorLabel, timerLabel
end

function PartyPadSystem.new(configs: { PadConfig })
	local self = setmetatable({}, PartyPadSystem)
	self._pads = {} :: { PadState }

	for _, cfg in ipairs(configs) do
		local floorLabel, timerLabel = createPadVisuals(cfg.Part, cfg.MaxPlayers)
		local state: PadState = {
			Config = cfg,
			Queue = {},
			TimeRemaining = nil,
			Launching = false,
			FloorLabel = floorLabel,
			TimerLabel = timerLabel,
		}
		table.insert(self._pads, state)
		self:_bindPadTouch(state)
	end

	self._playerRemovingConn = Players.PlayerRemoving:Connect(function(player)
		self:RemovePlayerFromAnyPad(player)
	end)

	self._heartbeatConn = RunService.Heartbeat:Connect(function(dt)
		self:_step(dt)
	end)

	return self
end

function PartyPadSystem:_updateUI(state: PadState)
	local count = #state.Queue
	local maxP = state.Config.MaxPlayers

	if state.FloorLabel then
		state.FloorLabel.Text = string.format("%dP\n%d / %d", maxP, count, maxP)
	end

	if state.TimerLabel then
		if state.Launching then
			state.TimerLabel.Text = "LAUNCHING!"
		elseif state.TimeRemaining ~= nil then
			state.TimerLabel.Text = string.format("Starting in %ds", math.ceil(state.TimeRemaining))
		else
			state.TimerLabel.Text = "STEP ON TO JOIN"
		end
	end
end

function PartyPadSystem:RemovePlayerFromAnyPad(player: Player)
	local current = ACTIVE_PLAYER_PAD[player]
	if not current then
		return
	end

	ACTIVE_PLAYER_PAD[player] = nil
	local idx = table.find(current.Queue, player)
	if idx then
		table.remove(current.Queue, idx)
	end

	if #current.Queue == 0 and not current.Launching then
		current.TimeRemaining = nil
	end

	self:_updateUI(current)
end

function PartyPadSystem:_launchPad(state: PadState)
	if state.Launching or #state.Queue == 0 then
		return
	end

	state.Launching = true
	state.TimeRemaining = nil
	self:_updateUI(state)

	local partySnapshot = table.clone(state.Queue)
	for _, plr in ipairs(partySnapshot) do
		ACTIVE_PLAYER_PAD[plr] = nil
	end
	table.clear(state.Queue)

	task.spawn(function()
		state.Config.OnLaunch(partySnapshot, state.Config.Part.Name)
		task.wait(1.5)
		state.Launching = false
		self:_updateUI(state)
	end)
end

function PartyPadSystem:_bindPadTouch(state: PadState)
	state.Config.Part.Touched:Connect(function(hit: BasePart)
		if state.Launching then
			return
		end

		local character = hit.Parent
		if not character then
			return
		end

		local player = Players:GetPlayerFromCharacter(character)
		if not player or ACTIVE_PLAYER_PAD[player] ~= nil then
			return
		end

		if #state.Queue >= state.Config.MaxPlayers then
			return
		end

		ACTIVE_PLAYER_PAD[player] = state
		table.insert(state.Queue, player)

		if state.TimeRemaining == nil then
			state.TimeRemaining = state.Config.CountdownSeconds or 15
		end

		self:_updateUI(state)

		if #state.Queue >= state.Config.MaxPlayers then
			self:_launchPad(state)
		end
	end)
end

function PartyPadSystem:_step(dt: number)
	for _, state in ipairs(self._pads) do
		-- Remove players who walked more than 12 studs away from the pad center
		for i = #state.Queue, 1, -1 do
			local plr = state.Queue[i]
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root or (root.Position - state.Config.Part.Position).Magnitude > 14 then
				self:RemovePlayerFromAnyPad(plr)
			end
		end

		if state.TimeRemaining ~= nil and not state.Launching then
			state.TimeRemaining -= dt
			if state.TimeRemaining <= 0 then
				self:_launchPad(state)
			else
				self:_updateUI(state)
			end
		end
	end
end

function PartyPadSystem:Destroy()
	self._playerRemovingConn:Disconnect()
	self._heartbeatConn:Disconnect()
end

return PartyPadSystem
