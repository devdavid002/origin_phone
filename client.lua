local ESX = exports['es_extended']:getSharedObject()

local isOpen = false
local callState = nil
local reqSeq = 0
local pending = {}
local prop = nil
local animNow = nil

local function rpc(name, data)
    reqSeq = reqSeq + 1
    local id = reqSeq
    local p = promise.new()
    pending[id] = p
    TriggerServerEvent('origin_phone:rpc', id, name, data or {})
    SetTimeout(10000, function()
        if pending[id] then pending[id] = nil p:resolve(nil) end
    end)
    return Citizen.Await(p)
end

RegisterNetEvent('origin_phone:rpc', function(id, res)
    local p = pending[id]
    if p then pending[id] = nil p:resolve(res) end
end)

local function loadDict(dict)
    RequestAnimDict(dict)
    local t = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
end

local function updateAnim()
    local want = (callState == 'active' or callState == 'outgoing') and 'call' or (isOpen and 'text' or nil)
    if want == animNow then return end
    animNow = want
    local ped = PlayerPedId()
    if not want then
        StopAnimTask(ped, 'cellphone@', 'cellphone_text_read_base', 2.0)
        StopAnimTask(ped, 'cellphone@', 'cellphone_call_listen_base', 2.0)
        if prop then DeleteEntity(prop) prop = nil end
        return
    end
    if IsPedInAnyVehicle(ped, false) and want == 'text' then return end
    loadDict('cellphone@')
    if not prop then
        local model = joaat('prop_npc_phone_02')
        RequestModel(model)
        local t = GetGameTimer() + 2000
        while not HasModelLoaded(model) and GetGameTimer() < t do Wait(10) end
        local c = GetEntityCoords(ped)
        prop = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
        AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(model)
    end
    TaskPlayAnim(ped, 'cellphone@', want == 'call' and 'cellphone_call_listen_base' or 'cellphone_text_read_base', 3.0, 3.0, -1, 50, 0, false, false, false)
end

local WEATHER = { 'CLEAR', 'EXTRASUNNY', 'CLOUDS', 'OVERCAST', 'RAIN', 'CLEARING', 'THUNDER', 'SMOG', 'FOGGY', 'XMAS', 'SNOW', 'SNOWLIGHT', 'BLIZZARD', 'HALLOWEEN', 'NEUTRAL' }
local weatherOf = {}
for _, w in ipairs(WEATHER) do weatherOf[GetHashKey(w)] = w end

local function sendClock()
    local w = weatherOf[GetPrevWeatherTypeHashName()] or 'CLEAR'
    SendNUIMessage({ type = 'clock', h = GetClockHours(), m = GetClockMinutes(), w = w, d = GetClockDayOfWeek() })
end

CreateThread(function()
    while true do
        sendClock()
        Wait(isOpen and 2000 or 5000)
    end
end)

local preloading = false

local function preload()
    if preloading then return end
    preloading = true
    CreateThread(function()
        local data = rpc('load', {})
        preloading = false
        if not data or data.error then SendNUIMessage({ type = 'reset' }) return end
        SendNUIMessage({ type = 'preload', data = data, lang = Config.Locale })
    end)
end

local camOn = false

local function open(slot, app)
    if isOpen or camOn or IsPauseMenuActive() or IsEntityDead(PlayerPedId()) or LocalPlayer.state.downed or LocalPlayer.state.cuffed then return end
    local data = rpc('load', { slot = slot })
    if not data then return end
    if data.error then ESX.ShowNotification(_T(data.error)) return end
    isOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ type = 'open', data = data, app = app, lang = Config.Locale, h = GetClockHours(), m = GetClockMinutes() })
    sendClock()
    updateAnim()
end

local function close()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'close' })
    updateAnim()
end

RegisterCommand(Config.Command, function() if isOpen then close() else open() end end, false)
RegisterCommand('+origin_phone', function() if isOpen then close() else open() end end, false)
RegisterCommand('-origin_phone', function() end, false)
RegisterKeyMapping('+origin_phone', 'Telefon', 'keyboard', Config.OpenKey)

RegisterNUICallback('close', function(_, cb) close() cb('ok') end)

local adminLabel = nil

AddEventHandler('origin_hud:duty', function(state, label)
    adminLabel = state and label or nil
end)

RegisterNUICallback('status', function(_, cb)
    CreateThread(function()
        local r = rpc('status')
        if r then
            if adminLabel then r.adminDuty = true r.adminLabel = adminLabel end
            if not r.levels then r.levels = LocalPlayer.state.levels end
        end
        cb(r or {})
    end)
end)

RegisterNetEvent('origin_phone:useItem', function(slot)
    if isOpen then close() Wait(150) end
    CreateThread(function() open(slot) end)
end)

RegisterNetEvent('origin_phone:lost', function()
    if isOpen then close() end
    SendNUIMessage({ type = 'reset' })
end)

RegisterNetEvent('origin_phone:active', function() if not isOpen then preload() end end)

RegisterNetEvent('esx:playerLoaded', function() SetTimeout(4000, preload) end)

CreateThread(function()
    Wait(2000)
    if ESX.IsPlayerLoaded and ESX.IsPlayerLoaded() then preload() end
end)

RegisterNUICallback('preload', function(_, cb) cb('ok') preload() end)

RegisterNetEvent('origin_phone:groupMessage', function(m) SendNUIMessage({ type = 'groupMessage', message = m }) end)
RegisterNetEvent('origin_phone:photoSaved', function(url) SendNUIMessage({ type = 'photoSaved', url = url }) end)

local uploadWait

RegisterNetEvent('origin_phone:uploadTarget', function(target, err)
    if uploadWait then uploadWait:resolve({ target = target, err = err }) uploadWait = nil end
end)

RegisterNetEvent('origin_phone:take', function(id)
    SendNUIMessage({ type = 'shot', id = id, quality = 0.85, width = 1600 })
end)

RegisterNUICallback('shot', function(d, cb)
    cb(1)
    if type(d) ~= 'table' or not d.id then return end
    TriggerLatentServerEvent('origin_phone:shotData', 600000, d.id, type(d.data) == 'string' and d.data or nil)
end)

local function frontCam(on) Citizen.InvokeNative(0x2491A93618B7D838, on) end

local function capture()
    if Config.Upload == 'builtin' then
        PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
        SendNUIMessage({ type = 'camFlash' })
        TriggerServerEvent('origin_phone:builtinShot')
        return
    end
    if GetResourceState('screenshot-basic') ~= 'started' then
        PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
        SendNUIMessage({ type = 'camFlash' })
        SendNUIMessage({ type = 'camNote', text = _T('A fotó mentéséhez a screenshot-basic resource szükséges.') })
        return
    end
    uploadWait = promise.new()
    TriggerServerEvent('origin_phone:uploadTarget')
    local r = Citizen.Await(uploadWait)
    if not r.target then
        if r.err then ESX.ShowNotification(_T(r.err)) end
        return
    end
    PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
    SendNUIMessage({ type = 'camFlash' })
    if r.target == 'server' then
        TriggerServerEvent('origin_phone:serverShot')
        return
    end
    exports['screenshot-basic']:requestScreenshotUpload(r.target, 'files[]', { encoding = 'jpg', quality = 0.85 }, function(data)
        local ok, res = pcall(json.decode, data or '')
        local url = ok and res and res.attachments and res.attachments[1] and res.attachments[1].url
        if url then TriggerServerEvent('origin_phone:photoUploaded', url) else ESX.ShowNotification(_T('Nem sikerült feltölteni a képet.')) end
    end)
end

local function camera()
    if camOn then return end
    if IsPedInAnyVehicle(PlayerPedId(), false) and GetPedInVehicleSeat(GetVehiclePedIsIn(PlayerPedId(), false), -1) == PlayerPedId() then
        return ESX.ShowNotification(_T('Vezetés közben nem fényképezhetsz.'))
    end
    close()
    Wait(100)
    camOn = true
    local selfie = false
    CreateMobilePhone(0)
    CellCamActivate(true, true)
    frontCam(false)
    SendNUIMessage({ type = 'cam', on = true, selfie = false })
    CreateThread(function()
        local busy = false
        while camOn do
            Wait(0)
            HideHudAndRadarThisFrame()
            for _, c in ipairs({ 24, 25, 37, 44, 140, 141, 142, 177, 199, 200, 257, 263 }) do DisableControlAction(0, c, true) end
            if IsControlJustPressed(0, 38) then
                selfie = not selfie
                frontCam(selfie)
                SendNUIMessage({ type = 'cam', on = true, selfie = selfie })
            end
            if (IsDisabledControlJustPressed(0, 24) or IsControlJustPressed(0, 191)) and not busy then
                busy = true
                CreateThread(function()
                    SendNUIMessage({ type = 'cam', on = true, selfie = selfie, hide = true })
                    Wait(120)
                    capture()
                    Wait(400)
                    if camOn then SendNUIMessage({ type = 'cam', on = true, selfie = selfie }) end
                    busy = false
                end)
            end
            if IsDisabledControlJustPressed(0, 25) or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) or IsEntityDead(PlayerPedId()) or LocalPlayer.state.cuffed then
                camOn = false
            end
        end
        SendNUIMessage({ type = 'cam', on = false })
        frontCam(false)
        CellCamActivate(false, false)
        DestroyMobilePhone()
        Wait(250)
        open(nil, 'gallery')
    end)
end

RegisterNUICallback('camera', function(_, cb) cb('ok') CreateThread(camera) end)
local function modelName(m)
    m = tonumber(m) or 0
    if m == 0 then return 'Ismeretlen' end
    local n = GetDisplayNameFromVehicleModel(m)
    local l = GetLabelText(n)
    if l == 'NULL' or l == '' then l = n end
    return (l:sub(1, 1) .. l:sub(2):lower())
end

RegisterNUICallback('rpc', function(d, cb)
    CreateThread(function()
        local r = rpc(d.name, d.data)
        if d.name == 'fuelInfo' and type(r) == 'table' and r.stations then
            local me = GetEntityCoords(PlayerPedId())
            for _, st in ipairs(r.stations) do
                st.zone = GetLabelText(GetNameOfZone(st.x + 0.0, st.y + 0.0, st.z + 0.0))
                st.street = GetStreetNameFromHashKey((GetStreetNameAtCoord(st.x + 0.0, st.y + 0.0, st.z + 0.0)))
                st.dist = math.floor(#(vector2(st.x, st.y) - vector2(me.x, me.y)))
            end
            table.sort(r.stations, function(a, b) return a.dist < b.dist end)
        end
        if d.name == 'garage' and type(r) == 'table' then
            for _, v in ipairs(r) do v.name = modelName(v.model) end
        elseif d.name == 'locate' and type(r) == 'table' and r.ok then
            SetNewWaypoint(r.x + 0.0, r.y + 0.0)
        end
        cb(r or false)
    end)
end)

RegisterNUICallback('location', function(_, cb)
    local c = GetEntityCoords(PlayerPedId())
    local s1 = GetStreetNameAtCoord(c.x, c.y, c.z)
    local street = GetStreetNameFromHashKey(s1)
    local zone = GetLabelText(GetNameOfZone(c.x, c.y, c.z))
    cb({ area = (street ~= '' and (street .. ', ') or '') .. zone })
end)
RegisterNUICallback('waypoint', function(d, cb)
    SetNewWaypoint(tonumber(d.x) + 0.0, tonumber(d.y) + 0.0)
    cb('ok')
end)

local function setChannel(ch)
    if GetResourceState('pma-voice') == 'started' then exports['pma-voice']:setCallChannel(ch) end
end

RegisterNetEvent('origin_phone:call', function(c)
    if c.state == 'incoming' then
        callState = 'incoming'
    elseif c.state == 'active' then
        callState = 'active'
        setChannel(c.channel)
    elseif c.state == 'ended' then
        callState = nil
        setChannel(0)
    end
    SendNUIMessage({ type = 'call', call = c })
    updateAnim()
end)

local nearRings = {}

RegisterNetEvent('origin_phone:ringNear', function(id, tone, vol)
    nearRings[id] = { tone = tone, vol = (tonumber(vol) or 70) / 100 }
    SendNUIMessage({ type = 'nearRing', id = id, tone = tone, vol = 0 })
    CreateThread(function()
        local r = nearRings[id]
        while nearRings[id] == r do
            local p = GetPlayerFromServerId(id)
            local v = 0.0
            if p ~= -1 then
                local d = #(GetEntityCoords(GetPlayerPed(p)) - GetEntityCoords(PlayerPedId()))
                if d < Config.RingDistance then v = (1.0 - d / Config.RingDistance) ^ 1.6 * r.vol * 0.8 end
            end
            SendNUIMessage({ type = 'nearRing', id = id, tone = tone, vol = v })
            Wait(300)
        end
    end)
end)

RegisterNetEvent('origin_phone:testRing', function(x, y, z, sec)
    if not Config.TestMode then return end
    local p = vector3(x, y, z)
    local stopAt = GetGameTimer() + (tonumber(sec) or 30) * 1000
    SendNUIMessage({ type = 'nearRing', id = 'test', tone = 'origin', vol = 0 })
    CreateThread(function()
        while GetGameTimer() < stopAt do
            DrawMarker(28, p.x, p.y, p.z - 0.6, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.25, 0.25, 0.25, 48, 209, 88, 180, false, false, 2, false, nil, nil, false)
            Wait(0)
        end
    end)
    CreateThread(function()
        while GetGameTimer() < stopAt do
            local d = #(GetEntityCoords(PlayerPedId()) - p)
            local v = d < Config.RingDistance and (1.0 - d / Config.RingDistance) ^ 1.6 * 0.6 or 0.0
            SendNUIMessage({ type = 'nearRing', id = 'test', tone = 'origin', vol = v })
            Wait(300)
        end
        SendNUIMessage({ type = 'nearRingStop', id = 'test' })
    end)
end)

RegisterNetEvent('origin_phone:ringStop', function(id)
    nearRings[id] = nil
    SendNUIMessage({ type = 'nearRingStop', id = id })
end)

RegisterNUICallback('outgoing', function(d, cb)
    callState = d.active and 'outgoing' or (callState == 'outgoing' and nil or callState)
    updateAnim()
    cb('ok')
end)

RegisterNetEvent('origin_phone:message', function(m) SendNUIMessage({ type = 'message', message = m }) end)
RegisterNetEvent('origin_phone:alert', function(a) SendNUIMessage({ type = 'alert', alert = a }) end)
RegisterNetEvent('origin_phone:alertUpdate', function(a) SendNUIMessage({ type = 'alertUpdate', alert = a }) end)
RegisterNetEvent('origin_phone:notify', function(n) SendNUIMessage({ type = 'notify', notify = n }) end)

local courier = nil
local courierBlip = nil

local function clearCourierBlip()
    if courierBlip then RemoveBlip(courierBlip) courierBlip = nil end
end

RegisterNetEvent('origin_phone:courierOrders', function(list) SendNUIMessage({ type = 'courierOrders', orders = list }) end)

RegisterNetEvent('origin_phone:courierActive', function(state, simple)
    courier = state
    clearCourierBlip()
    SendNUIMessage({ type = 'courierActive', active = state })
    if not state then return end
    local t = state.stage == 'pickup' and state.order.from or state.order.to
    courierBlip = AddBlipForCoord(t.x, t.y, 0.0)
    SetBlipSprite(courierBlip, state.stage == 'pickup' and 478 or 501)
    SetBlipColour(courierBlip, 17)
    SetBlipRoute(courierBlip, true)
    SetBlipRouteColour(courierBlip, 17)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(state.stage == 'pickup' and ('Felvétel: ' .. t.label) or ('Kézbesítés: ' .. t.label))
    EndTextCommandSetBlipName(courierBlip)
    if not simple then return end
    local my = state
    CreateThread(function()
        local busy, ground = false, nil
        while courier == my do
            local c = GetEntityCoords(PlayerPedId())
            local d = #(vector2(c.x, c.y) - vector2(t.x, t.y))
            if d < 60.0 then
                if not ground then
                    local found, gz = GetGroundZFor_3dCoord(t.x, t.y, c.z + 5.0, false)
                    ground = found and gz or c.z
                end
                DrawMarker(1, t.x, t.y, ground - 0.95, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, Config.Courier.Radius * 0.6, Config.Courier.Radius * 0.6, 0.8, 45, 212, 191, 120, false, false, 2, false, nil, nil, false)
                if d < Config.Courier.Radius and not busy then
                    busy = true
                    CreateThread(function() rpc('courierProgress') Wait(1500) busy = false end)
                end
                Wait(0)
            else
                Wait(1000)
            end
        end
    end)
end)

AddEventHandler('esx:onPlayerDeath', function() close() end)
AddStateBagChangeHandler('cuffed', ('player:%s'):format(GetPlayerServerId(PlayerId())), function(_, _, v) if v then close() end end)
AddEventHandler('origin_phone:forceClose', function() close() end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocus(false, false) end
    if prop then DeleteEntity(prop) end
    clearCourierBlip()
    if callState == 'active' then setChannel(0) end
end)

exports('IsOpen', function() return isOpen end)
exports('Open', function(app) if not isOpen then CreateThread(function() open(nil, app) end) end end)
exports('Close', close)
exports('useItem', function(_, slot)
    if isOpen then close() return end
    CreateThread(function() open(type(slot) == 'table' and slot.slot or nil) end)
end)

