--!strict
local Players = game:GetService("Players");
local Workspace = game:GetService("Workspace");
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Utility.Signal);

export type Target = Vector3 | PVInstance | Attachment;
export type Relative = "Camera" | "Character" | PVInstance | Attachment | () -> Vector3?;

type Fields = {
	Target: Target?,
	Radius: number?,
	ViewRadius: number?,
	Relative: Relative,
	Margin: number,
	SwitchDebounce: number,
	UpdateRate: number,
	Activations: { () -> boolean },
	Active: boolean,
	SwitchedAt: number,
	Elapsed: number,
	Optimizer: any,
	Destroyed: boolean,
	OnStreamingRegionEntered: Signal.Signal<>,
	OnStreamingRegionLeft: Signal.Signal<>,
	Connections: { Signal.Connection<> },
	TargetConnection: RBXScriptConnection?,
};

local CullerState = {};
CullerState.__index = CullerState;

export type CullerState = typeof(setmetatable({} :: Fields, CullerState));

local function positionOf(target: Target?): Vector3?
	if typeof(target) == "Vector3" then
		return target;
	elseif typeof(target) ~= "Instance" or target.Parent == nil then
		return nil;
	elseif target:IsA("BasePart") then
		return target.Position;
	elseif target:IsA("Attachment") then
		return target.WorldPosition;
	elseif target:IsA("PVInstance") then
		return target:GetPivot().Position;
	end;

	return nil;
end;

local function focusOf(relative: Relative): Vector3?
	if relative == "Character" then
		local player = Players.LocalPlayer;
		local character = if player ~= nil then player.Character else nil;
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil;

		if root ~= nil and root:IsA("BasePart") then
			return root.Position;
		end;

		relative = "Camera";
	end;

	if relative == "Camera" then
		local camera = Workspace.CurrentCamera;

		return if camera ~= nil then camera.CFrame.Position else nil;
	elseif type(relative) == "function" then
		return relative();
	end;

	return positionOf(relative :: PVInstance | Attachment);
end;

-- Whether a sphere touches the camera's view cone. Side planes only: how far is the
-- distance check's job.
local function inView(camera: Camera, position: Vector3, radius: number): boolean
	local point = camera.CFrame:PointToObjectSpace(position);
	local viewport = camera.ViewportSize;
	local tanY = math.tan(math.rad(camera.FieldOfView) * 0.5);
	local tanX = tanY * viewport.X / math.max(viewport.Y, 1);

	return point.Z < radius
		and math.abs(point.X) + tanX * point.Z < radius * math.sqrt(1 + tanX * tanX)
		and math.abs(point.Y) + tanY * point.Z < radius * math.sqrt(1 + tanY * tanY);
end;

-- Something that is only worth running or drawing while it matters: inside its
-- region (Target within Radius of the Relative point), and while every activation
-- function agrees. Without a Target or Radius only the activation functions decide.
function CullerState.new(target: Target?, radius: number?): CullerState
	local self = setmetatable({} :: Fields, CullerState);

	self.Target = target;
	self.Radius = radius;
	self.ViewRadius = nil;
	self.Relative = "Camera";
	self.Margin = 0;
	self.SwitchDebounce = 0;
	self.UpdateRate = 0;
	self.Activations = {};

	self.Active = false;
	self.SwitchedAt = -math.huge;
	self.Elapsed = 0;
	self.Optimizer = nil;
	self.Destroyed = false;

	self.OnStreamingRegionEntered = Signal.new();
	self.OnStreamingRegionLeft = Signal.new();
	self.Connections = {};
	self.TargetConnection = nil;

	-- A target that leaves the game takes its state with it, so it can't hold a Stepper slot.
	if typeof(target) == "Instance" then
		self.TargetConnection = target.Destroying:Connect(function()
			self:Destroy();
		end);
	end;

	return self;
end;

-- Default is RelativeToCamera
function CullerState.SetRelatives(self: CullerState, relative: Relative): CullerState
	self.Relative = relative;

	return self;
end;

function CullerState.AddActivationFunction(self: CullerState, activation: () -> boolean): CullerState
	table.insert(self.Activations, activation);

	return self;
end;

-- A state that is already active when connected calls onEntered at once.
function CullerState.Connect(self: CullerState, onEntered: () -> (), onLeft: (() -> ())?): CullerState
	table.insert(self.Connections, self.OnStreamingRegionEntered:Connect(onEntered));

	if onLeft ~= nil then
		table.insert(self.Connections, self.OnStreamingRegionLeft:Connect(onLeft));
	end;

	if self.Active then
		onEntered();
	end;

	return self;
end;

-- The least time between two switches, so a value near the edge can't flicker.
function CullerState.SetSwitchDebounce(self: CullerState, seconds: number): CullerState
	self.SwitchDebounce = math.max(seconds, 0);

	return self;
end;

-- Studs past Radius before an active state leaves, so it enters at Radius and leaves at Radius + margin.
function CullerState.SetDebounceMargin(self: CullerState, studs: number): CullerState
	self.Margin = math.max(studs, 0);

	return self;
end;

-- Also off while a sphere this wide around the target is outside the camera's view; nil
-- turns it off. It uses the same margin: back on within one margin of the screen's edge,
-- off only once two margins clear, so a turning camera finds it already running.
function CullerState.SetViewRadius(self: CullerState, radius: number?): CullerState
	self.ViewRadius = radius;

	return self;
end;

-- Checks per second; 0 checks on every optimizer tick.
function CullerState.SetUpdateRate(self: CullerState, rate: number): CullerState
	self.UpdateRate = math.max(rate, 0);

	return self;
end;

function CullerState.IsActive(self: CullerState): boolean
	return self.Active;
end;

function CullerState._Wanted(self: CullerState): boolean
	for _, activation in self.Activations do
		if not activation() then
			return false;
		end;
	end;

	local radius = self.Radius;

	if self.Target == nil or radius == nil then
		return true;
	end;

	local target = positionOf(self.Target);
	local focus = focusOf(self.Relative);

	if target == nil or focus == nil then
		return false;
	end;

	local reach = if self.Active then radius + self.Margin else radius;

	if (target - focus).Magnitude > reach then
		return false;
	end;

	local viewRadius = self.ViewRadius;
	local camera = Workspace.CurrentCamera;

	if viewRadius == nil or camera == nil then
		return true;
	end;

	return inView(camera, target, viewRadius + (if self.Active then 2 else 1) * self.Margin);
end;

-- force skips the switch debounce, for a jump the player made on purpose (a teleport).
function CullerState.Update(self: CullerState, force: boolean?)
	if self.Destroyed then
		return;
	end;

	local wanted = self:_Wanted();

	if wanted == self.Active then
		return;
	end;

	local now = os.clock();

	if not force and now - self.SwitchedAt < self.SwitchDebounce then
		return;
	end;

	self.Active = wanted;
	self.SwitchedAt = now;

	if wanted then
		self.OnStreamingRegionEntered:Fire();
	else
		self.OnStreamingRegionLeft:Fire();
	end;
end;

-- Called by the optimizer's Stepper.
function CullerState.Step(self: CullerState, deltaTime: number)
	if self.UpdateRate > 0 then
		self.Elapsed += deltaTime;

		if self.Elapsed < 1 / self.UpdateRate then
			return;
		end;

		self.Elapsed = 0;
	end;

	self:Update();
end;

function CullerState.Destroy(self: CullerState)
	if self.Destroyed then
		return;
	end;

	self.Destroyed = true;

	if self.TargetConnection ~= nil then
		self.TargetConnection:Disconnect();
		self.TargetConnection = nil;
	end;

	if self.Optimizer ~= nil then
		self.Optimizer:RemoveCullerState(self);
	end;

	for _, connection in self.Connections do
		connection:Disconnect();
	end;

	table.clear(self.Connections);
	table.clear(self.Activations);
	self.OnStreamingRegionEntered:Destroy();
	self.OnStreamingRegionLeft:Destroy();
end;

return CullerState
