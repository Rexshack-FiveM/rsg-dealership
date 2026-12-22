-- 3D preview: a local (client-only) copy of the car on a display spot with an orbit camera.
local allowed = {}
for _, v in ipairs(Config.Vehicles) do allowed[v.model] = true end

local veh, cam, active, loading = nil, nil, false, false
local yaw, pitch, radius, rmin, rmax, center = 0.0, 12.0, 6.0, 3.0, 12.0, vector3(0, 0, 0)
local lastDrag = 0

local function spot()
    local ped = GetEntityCoords(PlayerPedId())
    local best, bd = Config.Dealerships[1], 1e9
    for _, d in ipairs(Config.Dealerships) do
        local dist = #(ped - d.coords)
        if dist < bd then best, bd = d, dist end
    end
    return best.preview or best.bay
end

function StopPreview()
    if not active then return end
    active = false
    RenderScriptCams(false, true, 400, true, false)
    if cam then DestroyCam(cam, false) cam = nil end
    if veh and DoesEntityExist(veh) then DeleteEntity(veh) end
    veh = nil
    ClearFocus()
    SendNUIMessage({ action = 'preview', on = false })
end

RegisterNUICallback('preview', function(d, cb)
    cb('ok')
    if not DealerIsOpen() or active or loading or type(d) ~= 'table' or type(d.model) ~= 'string' or not allowed[d.model] then return end
    local hash = GetHashKey(d.model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return exports['rsg-core']:Notify(L('err_generic'), 'error') end
    loading = true -- a second click must not make a second car
    RequestModel(hash)
    local t = 0
    while not HasModelLoaded(hash) and t < 100 do Wait(50) t = t + 1 end
    loading = false
    if not DealerIsOpen() then return SetModelAsNoLongerNeeded(hash) end -- closed while the car was loading
    if not HasModelLoaded(hash) then return exports['rsg-core']:Notify(L('err_generic'), 'error') end
    local p = spot()
    SetFocusPosAndVel(p.x, p.y, p.z, 0.0, 0.0, 0.0)
    veh = CreateVehicle(hash, p.x, p.y, p.z, p.w, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not veh or veh == 0 then ClearFocus() return end
    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleOnGroundProperly(veh)
    SetEntityInvincible(veh, true)
    FreezeEntityPosition(veh, true)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleNumberPlateText(veh, 'PREVIEW')
    SetVehicleEngineOn(veh, false, true, true)
    SetEntityCollision(veh, false, false)
    local mn, mx = GetModelDimensions(hash)
    local size = math.max(mx.x - mn.x, mx.y - mn.y)
    center = GetEntityCoords(veh) + vector3(0.0, 0.0, (mx.z - mn.z) * 0.45)
    rmin, rmax = size * 0.9 + 1.5, size * 2.6 + 4.0
    radius = size * 1.5 + 3.0
    yaw, pitch, lastDrag = GetEntityHeading(veh) + 35.0, 12.0, 0
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamFov(cam, 55.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, false)
    active = true
    SendNUIMessage({ action = 'preview', on = true })
    CreateThread(function()
        while active do
            if GetGameTimer() - lastDrag > 3000 then yaw = yaw + 0.15 end
            local r, pr, y = radius, math.rad(pitch), math.rad(yaw)
            SetCamCoord(cam, center.x + math.sin(y) * math.cos(pr) * r, center.y + math.cos(y) * math.cos(pr) * r, center.z + math.sin(pr) * r)
            PointCamAtCoord(cam, center.x, center.y, center.z)
            Wait(0)
        end
    end)
end)

RegisterNUICallback('previewMove', function(d, cb)
    cb('ok')
    if not active or type(d) ~= 'table' then return end
    lastDrag = GetGameTimer()
    yaw = yaw - (tonumber(d.dx) or 0) * 0.4
    pitch = math.max(-4.0, math.min(40.0, pitch + (tonumber(d.dy) or 0) * 0.25))
    radius = math.max(rmin, math.min(rmax, radius + (tonumber(d.zoom) or 0) * 0.4))
end)

RegisterNUICallback('previewEnd', function(_, cb) cb('ok') StopPreview() end)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then StopPreview() end end)
