--  Shared.Packages.ObjectScope.Wire (Dance Dance Step adapter)
--
--  AB routes some fields over ByteNet packets. This game has no packets yet
--  (phase 8 of the framework port), so no wire kind is supported and every
--  field rides Replica, which Replicator falls back to when Supports is false.
--  Replace this module with AB's when ByteNet and Signals.ByteNet arrive.

local Log = require(script.Parent.Log)

local Wire = {}

function Wire.Supports(_Kind: string?): boolean
	return false
end

function Wire.Kinds(): {string}
	return {}
end

function Wire.Start(_Apply: (ObjectId: number, FieldIndex: number, Value: any) -> ()) end

function Wire.Send(Kind: string, _ObjectId: number, _FieldIndex: number, _Value: any)
	Log.Error(`Wire kind "%s" needs ByteNet, which this game does not have yet`, Kind)
end

return Wire
