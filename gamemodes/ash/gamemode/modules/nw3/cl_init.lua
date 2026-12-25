---@class ash.nw3
local nw3 = include "shared.lua"

local registered_vars = nw3.registered_vars

local Entity_EntIndex = Entity.EntIndex

local id_to_name = nw3.id_to_name

local hook_Run = hook.Run

--- entity index -> { [ 0 ] = count, { key, value }, ... }
---@type table<number, table>
local unknown_entity_map = {}

net.Receive( "send", function()
	local seq_recived = net.ReadBool()
	local seq

	if seq_recived then
		seq = net.ReadUInt( 32 )
	end


	local entity_id = net.ReadUInt( 32 )
	local entity = Entity( entity_id )
	local key_id = net.ReadUInt( 12 )
	local key = id_to_name[ key_id ]

	if key == nil then
		ash.Logger:warn( "Unknown key! key = %d", key_id )
		return
	end

	local data = registered_vars[ key ]

	if not data then
		return
	end

	local value = data[ 1 ][ 2 ]( )

	local callback_not_set = hook_Run( "ash.nw3.ClientReceivedValue", entity, key, value, seq )

	if entity ~= game.GetWorld() and not entity:IsValid() and not callback_not_set then
		local pending = unknown_entity_map[ entity_id ]

		if pending == nil then
			pending = { [ 0 ] = 0 }

			unknown_entity_map[ entity_id ] = pending
		end

		local count = pending[ 0 ] + 1

		---@diagnostic disable-next-line: assign-type-mismatch
		pending[ count ] = { key, value }
		pending[ 0 ] = count

		return
	end

	if callback_not_set ~= true then
		nw3.set( entity, key, value )
	end
end )

hook.Add( "InitPostEntity", "RequestData", function()
	net.Start( "send" )
	net.SendToServer()
end )

hook.Add( "ash.entity.Created", "Defaults", function( entity )
	local idx = Entity_EntIndex( entity )
	local pending = unknown_entity_map[ idx ]

	if pending then
		unknown_entity_map[ idx ] = nil

		for i = 1, pending[ 0 ] do
			local kv = pending[ i ]

			nw3.set( entity, kv[ 1 ], kv[ 2 ] )
		end
	end
end )

do
	local debug2
    local developer = console.Variable.get( "developer", "integer" )

    debug2 = developer.value >= 2
    ash.Debug = debug2

    developer:attach( function( _, value )
        debug2 = value >= 2
        ash.Debug = debug2
    end )

	hook.Add( "ash.nw3.Update", "Defaults", function( entity, key, value, value_old )
		if debug2 then
			ash.Logger:debug( "[NW3] update %s, key = %s, value = %s, old_value = %s", tostring( entity ), tostring( key ), tostring( value ), tostring( value_old ) )
		end
	end )
end

return nw3
