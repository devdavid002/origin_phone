local ESX, rpc, numberOf, srcOf = Phone.ESX, Phone.rpc, Phone.numberOf, Phone.srcOf

local function trim(s, max)
    s = tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if max then s = s:sub(1, max) end
    return s
end

local function xp(src) return ESX.GetPlayerFromId(src) end

local function addBankLog(identifier, amount, label)
    MySQL.insert('INSERT INTO origin_phone_bank (identifier, amount, label) VALUES (?, ?, ?)', { identifier, amount, label })
end

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_courier (
            identifier VARCHAR(80) NOT NULL PRIMARY KEY,
            total BIGINT NOT NULL DEFAULT 0,
            count INT NOT NULL DEFAULT 0
        ) DEFAULT CHARSET=utf8mb4
    ]])
end)

local C = Config.Courier
local orders, orderSeq = {}, 0
local couriers = {}
local active = {}
local today = {}

local function dist2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function newOrder(from, to, item, reward)
    orderSeq = orderSeq + 1
    local o = { id = orderSeq, from = from, to = to, item = item, reward = reward, created = os.time() }
    orders[o.id] = o
    return o
end

local function randomOrder()
    local from = C.Pickups[math.random(#C.Pickups)]
    local to = C.Dropoffs[math.random(#C.Dropoffs)]
    local d = dist2(from, to)
    local reward = math.floor(math.max(C.PayMin, math.min(C.PayMax, C.PayBase + d * C.PayPerMeter)))
    return newOrder({ label = from.label, x = from.x, y = from.y }, { label = to.label, x = to.x, y = to.y }, C.Items[math.random(#C.Items)], reward)
end

local function publicOrder(o)
    if not o then return nil end
    return { id = o.id, from = o.from, to = o.to, item = o.item, reward = o.reward, distance = math.floor(dist2(o.from, o.to)) }
end

local function openOrders()
    local list = {}
    for _, o in pairs(orders) do if not o.taken then list[#list + 1] = publicOrder(o) end end
    table.sort(list, function(a, b) return a.reward > b.reward end)
    return list
end

local function broadcastOrders()
    local list = openOrders()
    for src in pairs(couriers) do TriggerClientEvent('origin_phone:courierOrders', src, list) end
end

CreateThread(function()
    while true do
        Wait(C.IntervalSeconds * 1000)
        if C.AutoOrders and next(couriers) then
            local now, open = os.time(), 0
            for id, o in pairs(orders) do
                if not o.taken and now - o.created > C.ExpireMinutes * 60 then orders[id] = nil
                elseif not o.taken then open = open + 1 end
            end
            if open < C.MaxOrders then randomOrder() end
            broadcastOrders()
        end
    end
end)

local function stats(src)
    local x = xp(src)
    local row = MySQL.single.await('SELECT total, count FROM origin_phone_courier WHERE identifier = ?', { x.identifier }) or { total = 0, count = 0 }
    local t = today[x.identifier] or { total = 0, count = 0 }
    return { total = row.total, count = row.count, today = t.total, todayCount = t.count }
end

local function activeState(src)
    local a = active[src]
    if not a then return nil end
    return { order = publicOrder(a.order), stage = a.stage }
end

rpc.courier = function(src)
    return { available = couriers[src] == true, orders = couriers[src] and openOrders() or {}, active = activeState(src), stats = stats(src), simple = C.SimpleMode, payAccount = C.PayAccount }
end

rpc.courierToggle = function(src)
    if couriers[src] then
        if active[src] then return { ok = false, error = 'Előbb fejezd be vagy mondd le az aktív rendelést.' } end
        couriers[src] = nil
    else
        couriers[src] = true
        if C.AutoOrders then
            local open = #openOrders()
            for _ = open + 1, math.min(C.MaxOrders, 3) do randomOrder() end
        end
    end
    return { ok = true, data = rpc.courier(src) }
end

local function sendActive(src)
    TriggerClientEvent('origin_phone:courierActive', src, activeState(src), C.SimpleMode)
end

rpc.courierAccept = function(src, d)
    if not couriers[src] then return { ok = false, error = 'Előbb kapcsold be a futár módot.' } end
    if active[src] then return { ok = false, error = 'Már van aktív rendelésed.' } end
    local o = orders[tonumber(d.id) or 0]
    if not o or o.taken then return { ok = false, error = 'Ezt a rendelést már elvitték.' } end
    o.taken = src
    active[src] = { order = o, stage = 'pickup' }
    sendActive(src)
    broadcastOrders()
    TriggerEvent('origin_phone:courierAccepted', src, publicOrder(o))
    return { ok = true, data = rpc.courier(src) }
end

local function release(src, back)
    local a = active[src]
    if not a then return end
    active[src] = nil
    if back and orders[a.order.id] then orders[a.order.id].taken = nil orders[a.order.id].created = os.time() else orders[a.order.id] = nil end
end

rpc.courierCancel = function(src)
    if not active[src] then return { ok = false } end
    local o = active[src].order
    release(src, true)
    sendActive(src)
    broadcastOrders()
    TriggerEvent('origin_phone:courierCancelled', src, publicOrder(o))
    return { ok = true, data = rpc.courier(src) }
end

local function complete(src)
    local a = active[src]
    if not a then return false end
    local x = xp(src)
    local reward = a.order.reward
    x.addAccountMoney(C.PayAccount, reward, 'Futár')
    if C.PayAccount == 'bank' then addBankLog(x.identifier, reward, 'Futár: ' .. a.order.item) end
    MySQL.query('INSERT INTO origin_phone_courier (identifier, total, count) VALUES (?, ?, 1) ON DUPLICATE KEY UPDATE total = total + VALUES(total), count = count + 1', { x.identifier, reward })
    local t = today[x.identifier] or { total = 0, count = 0 }
    t.total, t.count = t.total + reward, t.count + 1
    today[x.identifier] = t
    local o = a.order
    release(src, false)
    sendActive(src)
    Phone.notify(src, 'Futár', ('Kézbesítve: %s. Jutalom: $%d.'):format(o.item, reward))
    TriggerEvent('origin_phone:courierCompleted', src, publicOrder(o))
    return true
end

local function advance(src)
    local a = active[src]
    if not a then return false end
    if a.stage == 'pickup' then
        a.stage = 'deliver'
        sendActive(src)
        Phone.notify(src, 'Futár', ('Felvetted: %s. Vidd ide: %s.'):format(a.order.item, a.order.to.label))
        return true
    end
    return complete(src)
end

rpc.courierProgress = function(src)
    if not C.SimpleMode then return { ok = false } end
    local a = active[src]
    if not a then return { ok = false } end
    local target = a.stage == 'pickup' and a.order.from or a.order.to
    local c = GetEntityCoords(GetPlayerPed(src))
    if dist2(c, target) > C.Radius + 4.0 then return { ok = false } end
    return { ok = advance(src) }
end

AddEventHandler('playerDropped', function()
    local src = source
    couriers[src] = nil
    release(src, true)
end)

exports('CourierGetActive', function(src) return activeState(src) end)
exports('CourierAdvance', function(src) return advance(src) end)
exports('CourierCancel', function(src) return rpc.courierCancel(src).ok end)
exports('CourierAddOrder', function(from, to, item, reward)
    local o = newOrder(from, to, item, math.floor(tonumber(reward) or C.PayMin))
    broadcastOrders()
    return o.id
end)
exports('IsCourier', function(src) return couriers[src] == true end)
