local Entity_IsValid = Entity.IsValid

MODULE.ClientFiles = {
    "shared.lua"
}

---@type ash.entity
local ash_entity = import "ash.entity"

---@type ash.entity.door
local ash_door = import "ash.entity.door"

---@type ash.view
local ash_view = import "ash.view"

---@type ash.player
local ash_player = import "ash.player"

---@type ash.entity.damage
local ash_damage = import "ash.entity.damage"

---@type ash.trace
local ash_trace = import "ash.trace"
local trace_cast = ash_trace.cast

include( "shared.lua" )

hook.Add( "ash.entity.door.State", "DoorUnlocker", function( entity, state )
    if state ~= 0 and ash_door.isLocked( entity ) then
        ash_door.unlock( entity )
    end
end )

do

    ---@type table<integer, integer>
    local state2state = {
        [ 0 ] = 1,
        [ 1 ] = 0,
        [ 2 ] = 0,
        [ 3 ] = 1,
        [ 4 ] = 0
    }

    hook.Add( "ash.player.SelectsUseType", "Default", function( pl, entity )
        if entity:GetClass() == "prop_door_rotating" then
            return state2state[ ash_door.getState( entity ) ] or 0
        end
    end )

end

do

    local table_remove = table.remove

    ---@type Entity[]
    local button_list = {}

    ---@type integer
    local button_count = 0

    hook.Add( "ash.player.UsedEntity", "momentary_rot_button", function( pl, entity, is_used )
        if entity:GetClass() == "momentary_rot_button" then
            if is_used then
                button_count = button_count + 1
                button_list[ button_count ] = { pl, entity }
                return
            end

            for i = button_count, 1, -1 do
                if button_list[ i ][ 2 ] == entity then
                    button_count = button_count - 1
                    table_remove( button_list, i )
                    return
                end
            end
        end
    end )

    local entity_use = ash_entity.use

    ---@type ash.trace.Output
    ---@diagnostic disable-next-line: missing-fields
    local trace_result = {}

    ---@type ash.trace.Params
    local trace = {
        output = trace_result
    }

    local player_getUseDistance = ash_player.getUseDistance

    local view_getAimVector = ash_view.getAimVector

    hook.Add( "Tick", "momentary_rot_button", function()
        for i = button_count, 1, -1 do
            local data = button_list[ i ]
            local pl, entity = data[ 1 ], data[ 2 ]

            if Entity_IsValid( pl ) and Entity_IsValid( entity ) then
                local start = pl:EyePos()

                trace.start = start
                trace.endpos = start + view_getAimVector( pl ) * player_getUseDistance( pl )
                trace.filter = pl

                trace_cast( trace )

                if trace_result.Hit and not trace_result.HitWorld and trace_result.Entity == entity then
                    entity_use( entity, pl, pl )
                else
                    button_count = button_count - 1
                    table_remove( button_list, i )
                end
            else
                button_count = button_count - 1
                table_remove( button_list, i )
            end
        end
    end )

end

hook.Add( "ash.entity.WaterLevel", "WaterWash", function( entity, old, new )
    if new == 3 and old < new then
        entity:EmitSound( "ambient/water/water_splash" .. math.random( 1, 3 ) .. ".wav" )
        entity:RemoveAllDecals()
    end
end )

do
    local ash_damage_isCrash = ash_damage.isCrush

    local flame_damage_scale_crash = console.Variable( {
        name = "flame_damage_scale_crash",
        type = "number",
        default = 0.5,
        min = 0,
        max = 8,
        description = "DMG_CRUSH damage scale",
        archive = true,
    } )

    hook.Add( "PreEntityTakeDamage", "ScaleDamage", function( _, dmginfo )
        if ash_damage_isCrash( dmginfo:GetDamageType() ) then
            local scale = flame_damage_scale_crash.value

            if scale <= 0 then
                return false
            end

            dmginfo:ScaleDamage( scale )
        end
    end )
end
