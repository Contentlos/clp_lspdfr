local C = LSPDFR.Client

C.npcAi = {
    states = {},
}

function C.SetNpcState(ped, state)
    if not ped or ped == 0 then return end
    C.npcAi.states[ped] = state
end

function C.ReactToArrest(ped)
    ped = ped or C.currentTrafficPed
    if not C.IsNpcPed(ped) then return false end
    local behavior = C.trafficStop and C.trafficStop.behavior or 'cooperative'
    ClearPedTasks(ped)
    if behavior == 'aggressive' or behavior == 'hostile' then
        TaskCombatPed(ped, PlayerPedId(), 0, 16)
        C.SetNpcState(ped, 'attacking')
        return true
    end
    if behavior == 'fleeing' or behavior == 'wanted' then
        TaskSmartFleePed(ped, PlayerPedId(), 250.0, -1, false, false)
        C.SetNpcState(ped, 'fleeing_foot')
        return true
    end
    TaskHandsUp(ped, 8000, PlayerPedId(), -1, true)
    C.SetNpcState(ped, 'surrendered')
    return true
end

function C.SecureCurrentPed()
    local ped = C.currentTrafficPed
    if not C.IsNpcPed(ped) then return false end
    ClearPedTasksImmediately(ped)
    TaskHandsUp(ped, 10000, PlayerPedId(), -1, true)
    C.SetNpcState(ped, 'surrendered')
    C.Notify('Person gesichert.', 'success')
    return true
end

CreateThread(function()
    while true do
        Wait(1000)
        local ped = C.currentTrafficPed
        if C.IsNpcPed(ped) and C.trafficStop then
            local player = PlayerPedId()
            local _, weapon = GetCurrentPedWeapon(player, true)
            local state = C.npcAi.states[ped]
            if weapon and weapon ~= GetHashKey('WEAPON_UNARMED') and not state then
                if C.trafficStop.behavior == 'nervous' or C.trafficStop.behavior == 'wanted' then
                    TaskSmartFleePed(ped, player, 180.0, -1, false, false)
                    C.SetNpcState(ped, 'fleeing_foot')
                    C.Notify('Die Person bekommt Panik und flieht.', 'error')
                elseif C.trafficStop.behavior == 'aggressive' or C.trafficStop.behavior == 'hostile' then
                    TaskCombatPed(ped, player, 0, 16)
                    C.SetNpcState(ped, 'attacking')
                    C.Notify('Die Person greift an.', 'error')
                end
            end
        end
    end
end)
