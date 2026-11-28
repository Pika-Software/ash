MODULE.Networks = {
    "network"
}

MODULE.ClientFiles = {
    "cl_init.lua",
    "shared.lua"
}

---@class ash.entity
local ash_entity = include( "shared.lua" )

---@type dreamwork.std
local std = dreamwork.std
local math = std.math

---@type ash.nw3
local ash_nw3 = import "ash.nw3"

local ash_nw3_set = ash_nw3.set

do

    --- [SERVER]
    ---
    --- Sets color for `player_color` matproxy.
    ---
    ---@param entity Entity
    ---@param color Color
    function ash_entity.setPlayerColor( entity, color )
        ash_nw3_set( entity, "player.Color", Vector( color.r / 255, color.g / 255, color.b / 255 ) )
    end
end

do

    local Entity_IsValid = Entity.IsValid
    local Entity_SetName = Entity.SetName
    local Entity_GetName = Entity.GetName
    local Entity_Fire = Entity.Fire

    local string_format = string.format
    local timer_Simple = timer.Simple
    local math_isint = math.isint
    local uuid_v7 = std.uuid.v7
    local tostring = tostring

    local isBoolean = std.isBoolean
    local isNumber = std.isNumber
    local isColor = std.isColor
    local isentity = isentity
    local isvector = isvector
    local isangle = isangle
    local IsColor = IsColor

    --- [SERVER]
    ---
    --- Send input to entity.
    ---
    ---@param entity Entity
    ---@param key string
    ---@param value any | nil
    ---@param delay number | nil
    ---@param activator Entity | nil
    ---@param caller Entity | nil
    function ash_entity.sendInput( entity, key, value, delay, activator, caller )
        if isentity( value ) then
            if not Entity_IsValid( entity ) then
                error( "entity is not valid", 2 )
            end

            local name, temp_name = Entity_GetName( value ), uuid_v7()
            Entity_SetName( value, temp_name )

            timer_Simple( 0, function()
                if Entity_IsValid( entity ) then
                    Entity_Fire( entity, key, temp_name, delay, activator, caller )
                    Entity_SetName( value, name or "" )
                end
            end )

            return
        end

        if isNumber( value ) then
            if math_isint( value ) then
                value = string_format( "%d", value )
            else
                value = string_format( "%f", value )
            end
        elseif IsColor( value ) or isColor( value ) then
            value = string_format( "%d %d %d %d", value.r, value.g, value.b, value.a )
        elseif isvector( value ) or isangle( value ) then
            value = string_format( "%f %f %f", value[ 1 ], value[ 2 ], value[ 3 ] )
        elseif isBoolean( value ) then
            value = value and "1" or "0"
        else
            value = tostring( value )
        end

        Entity_Fire( entity, key, value, delay, activator, caller )
    end

end

do
    SafeRemoveEntity = _G.SafeRemoveEntity

    --- [SHARED]
    ---
    --- Removes all entities of the given classes.
    ---
    ---@param ... string
    function ash_entity.removeEntities( ... )
        for i = 1, select( "#", ... ) do
            local v = select( i, ... )
            local ents_list, ents_count = ash_entity.findByClass( v )

            for j = 1, ents_count do
                SafeRemoveEntity( ents_list[ j ] )
            end
        end
    end
end

return ash_entity
