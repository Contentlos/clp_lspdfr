local C = LSPDFR.Client

function C.AddBlip(entityOrCoords, sprite, color, label, route)
    local blip
    if type(entityOrCoords) == 'number' then
        blip = AddBlipForEntity(entityOrCoords)
    else
        blip = AddBlipForCoord(entityOrCoords.x, entityOrCoords.y, entityOrCoords.z)
    end
    SetBlipSprite(blip, sprite or 161)
    SetBlipColour(blip, color or 3)
    SetBlipScale(blip, 0.85)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(label or 'LSPDFR')
    EndTextCommandSetBlipName(blip)
    if route then
        SetBlipRoute(blip, true)
        SetBlipRouteColour(blip, color or 3)
    end
    C.blips[#C.blips + 1] = blip
    return blip
end

function C.ClearBlips()
    for _, blip in ipairs(C.blips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    C.blips = {}
end
