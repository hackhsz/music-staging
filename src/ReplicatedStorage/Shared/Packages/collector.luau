--------------------------------------------------

local ReplicatedStorage = game:GetService('ReplicatedStorage');
local CollectionService = game:GetService('CollectionService');

--------------------------------------------------

local Shared = ReplicatedStorage.Shared;
local Packages = Shared.Packages;

--------------------------------------------------

local LemonSignal = require(Packages.LemonSignal);
local Fusion = require(Packages.Fusion);

--------------------------------------------------

local scoped, peek, doCleanup = Fusion.scoped, Fusion.peek, Fusion.doCleanup;

local DefaultTag = 'Collector';

--------------------------------------------------

-- // Tracks one tagged instance by id across streaming.
-- // Streaming hands the client a different instance every time something comes back,
-- // so an id is the only stable handle - holding a reference is not.

local collector = {}
collector.__index = collector;

--  Both halves read the id from here, so there is one place to change it.
collector.Key = 'CollectorId';

--------------------------------------------------

--  Server-side. The attribute is written BEFORE the tag on purpose: the tag is what
--  wakes every listening collector up, so the id has to already be readable by then.
function collector.register(Subject: Instance, Id: any, Tag: string?): Instance
	Subject:SetAttribute(collector.Key, Id);
	CollectionService:AddTag(Subject, Tag or DefaultTag);

	return Subject;
end;

function collector.unregister(Subject: Instance, Tag: string?)
	CollectionService:RemoveTag(Subject, Tag or DefaultTag);
	Subject:SetAttribute(collector.Key, nil);
end;

--------------------------------------------------

function collector.new(Id: any, Tag: string?)
	local self = setmetatable({}, collector);
	
	self.Id = Id;
	self.Tag = Tag or DefaultTag;
	
	self.Instance = nil;
	
	self.Scope = scoped(Fusion);
	self.Value = self.Scope:Value(nil);
	
	self.Streamed = LemonSignal.new();
	self.Unstreamed = LemonSignal.new();
	
	self.Connections = {};
	self.Destroyed = false;
	
	self:CreateConnections();
	self:Search();
	
	return self;
end;

--------------------------------------------------

function collector:_Matches(Subject: Instance): boolean
	return Subject:GetAttribute(collector.Key) == self.Id;
end;

function collector:_Set(Subject: Instance?)
	if self.Instance == Subject then
		return;
	end
	
	local Previous = self.Instance;
	
	self.Instance = Subject;
	self.Value:set(Subject);
	
	--  A re-stream is a different instance for the same id, so it reads as a loss
	--  followed by a gain rather than a silent swap.
	if Previous then
		self.Unstreamed:Fire(Previous);
	end
	
	if Subject then
		self.Streamed:Fire(Subject);
	end
end;

function collector:_Clear()
	for _, Connection in self.Connections do
		Connection:Disconnect();
	end
	
	table.clear(self.Connections);
end;

--------------------------------------------------

function collector:CreateConnections()
	self:_Clear();
	
	table.insert(self.Connections, CollectionService:GetInstanceAddedSignal(self.Tag):Connect(function(Added)
		if self:_Matches(Added) then
			self:_Set(Added);
		end
	end));
	
	--  Fires for a stream-out and for an outright destroy alike, which is exactly the
	--  distinction a caller does not need to make.
	table.insert(self.Connections, CollectionService:GetInstanceRemovedSignal(self.Tag):Connect(function(Removed)
		if self.Instance == Removed then
			self:_Set(nil);
		end
	end));
end;

function collector:Get()
	return self.Instance;
end;

function collector:IsStreamed(): boolean
	return self.Instance ~= nil;
end;

function collector:Search(): Instance?
	for _, Tagged in CollectionService:GetTagged(self.Tag) do
		--  GetTagged also returns instances tagged while parented to nil, which are
		--  not streamed in by any useful definition.
		if Tagged:IsDescendantOf(game) and self:_Matches(Tagged) then
			self:_Set(Tagged);
			
			return Tagged;
		end
	end
	
	self:_Set(nil);
	
	return nil;
end;

--------------------------------------------------

function collector:OnChange(Callback: (Instance?) -> ()): () -> ()
	return self.Scope:Observer(self.Value):onChange(function()
		Callback(peek(self.Value));
	end);
end;

function collector:Await(Timeout: number?): Instance?
	local Deadline = os.clock() + (Timeout or math.huge);
	
	while not self.Instance and not self.Destroyed and os.clock() < Deadline do
		task.wait();
	end
	
	return self.Instance;
end;

--------------------------------------------------

function collector:Destroy()
	if self.Destroyed then
		return;
	end
	
	self.Destroyed = true;
	
	self:_Clear();
	
	self.Streamed:Destroy();
	self.Unstreamed:Destroy();
	
	doCleanup(self.Scope);
	
	--  Metatable stays so a second Destroy returns at the guard above.
	table.clear(self);
	self.Destroyed = true;
end;

--------------------------------------------------

return collector
