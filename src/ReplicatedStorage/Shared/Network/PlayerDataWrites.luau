--!strict
-- The PlayerData replica's WriteLib. Replica runs each function here on the server and again on
-- the client but sends only its name and arguments, so a write with no Set or SetValues form of
-- its own still crosses as one message.
return {
	-- Several keys under one parent, gone in one message. SetValues cannot carry this: a nil in
	-- a table is no entry at all.
	RemoveKeys = function(replica: any, parent: { any }, keys: { any })
		for _, key in keys do
			local target = table.clone(parent)
			table.insert(target, key)

			replica:Set(target, nil)
		end
	end,
}
