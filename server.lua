Phone = Phone or {}
local ESX = exports['es_extended']:getSharedObject()

local numberOf = {}
local srcOf = {}
local calls = {}
local inCall = {}
local callSeq = 0
local alerts = {}
local alertSeq = 0
local lastMsg = {}

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_users (
            identifier VARCHAR(80) NOT NULL PRIMARY KEY,
            number VARCHAR(20) NOT NULL UNIQUE,
            settings LONGTEXT NULL
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_contacts (
            id INT AUTO_INCREMENT PRIMARY KEY,
            owner VARCHAR(80) NOT NULL,
            name VARCHAR(40) NOT NULL,
            number VARCHAR(20) NOT NULL,
            INDEX (owner)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_messages (
            id INT AUTO_INCREMENT PRIMARY KEY,
            sender VARCHAR(20) NOT NULL,
            receiver VARCHAR(20) NOT NULL,
            message VARCHAR(400) NOT NULL,
            is_read TINYINT(1) NOT NULL DEFAULT 0,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (sender), INDEX (receiver, is_read)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_calls (
            id INT AUTO_INCREMENT PRIMARY KEY,
            caller VARCHAR(20) NOT NULL,
            receiver VARCHAR(20) NOT NULL,
            status VARCHAR(12) NOT NULL,
            duration INT NOT NULL DEFAULT 0,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (caller), INDEX (receiver)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_bank (
            id INT AUTO_INCREMENT PRIMARY KEY,
            identifier VARCHAR(80) NOT NULL,
            amount INT NOT NULL,
            label VARCHAR(120) NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (identifier)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_ads (
            id INT AUTO_INCREMENT PRIMARY KEY,
            identifier VARCHAR(80) NOT NULL,
            number VARCHAR(20) NOT NULL,
            name VARCHAR(80) NOT NULL,
            text VARCHAR(400) NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (created_at)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_notes (
            id INT AUTO_INCREMENT PRIMARY KEY,
            identifier VARCHAR(80) NOT NULL,
            title VARCHAR(60) NOT NULL,
            body TEXT NOT NULL,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            INDEX (identifier)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phones (
            number VARCHAR(20) NOT NULL PRIMARY KEY,
            owner VARCHAR(80) NOT NULL,
            pin VARCHAR(8) NULL,
            settings LONGTEXT NULL,
            bound TINYINT(1) NOT NULL DEFAULT 1,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (owner)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_groups (
            id INT AUTO_INCREMENT PRIMARY KEY,
            name VARCHAR(40) NOT NULL,
            owner VARCHAR(20) NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_group_members (
            group_id INT NOT NULL,
            number VARCHAR(20) NOT NULL,
            last_read INT NOT NULL DEFAULT 0,
            PRIMARY KEY (group_id, number),
            INDEX (number)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_group_messages (
            id INT AUTO_INCREMENT PRIMARY KEY,
            group_id INT NOT NULL,
            sender VARCHAR(20) NOT NULL,
            message VARCHAR(600) NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (group_id, id)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS origin_phone_photos (
            id INT AUTO_INCREMENT PRIMARY KEY,
            number VARCHAR(20) NOT NULL,
            url VARCHAR(400) NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (number, id)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await('ALTER TABLE origin_phone_messages MODIFY message VARCHAR(600) NOT NULL')
    if GetResourceKvpInt('origin_phone_v5') ~= 1 then
        MySQL.query.await('INSERT IGNORE INTO origin_phones (number, owner, settings, bound) SELECT number, identifier, settings, 0 FROM origin_phone_users')
        MySQL.query.await('UPDATE origin_phone_contacts c JOIN origin_phone_users u ON c.owner = u.identifier SET c.owner = u.number')
        MySQL.query.await('UPDATE origin_phone_notes n JOIN origin_phone_users u ON n.identifier = u.identifier SET n.identifier = u.number')
        SetResourceKvpInt('origin_phone_v5', 1)
        print('[origin_phone] Régi telefonszámok átköltöztetve az egyedi telefon rendszerbe.')
    end
end)

local reserved = {}
for _, n in ipairs(Config.ReservedNumbers or {}) do reserved[tostring(n)] = true end

local phonesOf = {}
local activeSlot = {}
local unlocked = {}

local function invType()
    if not Config.RequireItem then return 'none' end
    local t = Config.Inventory or 'auto'
    if t ~= 'auto' then return t end
    if GetResourceState('origin_inventory') == 'started' then return 'origin' end
    if GetResourceState('ox_inventory') == 'started' then return 'ox' end
    return 'esx'
end

local function invOn() return invType() ~= 'none' end

local function invItems(src, x)
    local t = invType()
    if t == 'origin' then
        local ok, items = pcall(function() return exports.origin_inventory:FindItems(src, Config.RequireItem) end)
        if ok and type(items) == 'table' then return items, true end
        local out = {}
        local ok2, all = pcall(function() return exports.origin_inventory:GetPlayerItems(src) end)
        for _, it in ipairs(ok2 and type(all) == 'table' and all or {}) do
            if it.name == Config.RequireItem then out[#out + 1] = it end
        end
        return out, true
    elseif t == 'ox' then
        local ok, slots = pcall(function() return exports.ox_inventory:Search(src, 'slots', Config.RequireItem) end)
        local out = {}
        for _, it in ipairs(ok and type(slots) == 'table' and slots or {}) do out[#out + 1] = { slot = it.slot, metadata = it.metadata } end
        return out, true
    end
    local it = x.getInventoryItem(Config.RequireItem)
    if it and (it.count or 0) > 0 then return { { slot = 0 } }, false end
    return {}, false
end

local function invSetMeta(src, slot, number)
    local t = invType()
    local n = tostring(number)
    local meta = { number = n, description = 'Telefonszám: ' .. (#n == 7 and (n:sub(1, 3) .. ' ' .. n:sub(4)) or n) }
    if t == 'origin' then
        return pcall(function() exports.origin_inventory:SetMetadata(src, slot, meta) end)
    elseif t == 'ox' then
        return pcall(function() exports.ox_inventory:SetMetadata(src, slot, meta) end)
    end
    return false
end

local function newNumber()
    for _ = 1, 200 do
        local n = tostring(math.random(2, 9))
        for _ = 2, Config.NumberLength do n = n .. tostring(math.random(0, 9)) end
        if not reserved[n] and not MySQL.scalar.await('SELECT 1 FROM origin_phones WHERE number = ?', { n }) then return n end
    end
end

local function createPhone(identifier, number, legacy)
    number = number or newNumber()
    MySQL.insert.await('INSERT IGNORE INTO origin_phones (number, owner, settings, bound) VALUES (?, ?, ?, ?)', { number, identifier, '{}', legacy and 0 or 1 })
    return number
end

local function claimNumber(identifier)
    local legacy = MySQL.scalar.await('SELECT number FROM origin_phones WHERE owner = ? AND bound = 0 LIMIT 1', { identifier })
    if legacy then
        MySQL.update.await('UPDATE origin_phones SET bound = 1 WHERE number = ?', { legacy })
        return legacy
    end
    return createPhone(identifier)
end

local function setActive(src, number)
    local old = numberOf[src]
    if old and old ~= number and srcOf[old] == src and not (phonesOf[src] or {})[old] then srcOf[old] = nil end
    numberOf[src] = number
    if number then srcOf[number] = src end
end

local function stopRingNear(c)
    if not c.near then return end
    for _, p in ipairs(c.near) do if GetPlayerName(p) then TriggerClientEvent('origin_phone:ringStop', p, c.b) end end
    c.near = nil
end

local function endCallOf(src, reason)
    local id = inCall[src]
    if not id then return end
    local c = calls[id]
    if c then
        local other = c.a == src and c.b or c.a
        inCall[other] = nil
        stopRingNear(c)
        if other and GetPlayerName(other) then TriggerClientEvent('origin_phone:call', other, { id = id, state = 'ended', reason = reason or 'A hívás megszakadt.', number = other == c.a and c.nb or c.na }) end
        if GetPlayerName(src) then TriggerClientEvent('origin_phone:call', src, { id = id, state = 'ended', reason = reason or 'A hívás megszakadt.', number = src == c.a and c.nb or c.na }) end
        calls[id] = nil
    end
    inCall[src] = nil
end

local function ownNumber(identifier)
    local n = MySQL.scalar.await('SELECT number FROM origin_phones WHERE owner = ? ORDER BY bound DESC LIMIT 1', { identifier })
    if not n then return createPhone(identifier) end
    return n
end

local function scan(src)
    local x = ESX.GetPlayerFromId(src)
    if not x then return {} end
    local list = {}
    if invOn() then
        local items, perItem = invItems(src, x)
        local own
        for _, it in ipairs(items) do
            local n = perItem and it.metadata and it.metadata.number or nil
            if not n and not perItem then
                own = own or ownNumber(x.identifier)
                n = own
            end
            list[#list + 1] = { slot = it.slot, number = n and tostring(n) or nil }
        end
    else
        local n = ownNumber(x.identifier)
        MySQL.update('UPDATE origin_phones SET bound = 1 WHERE number = ?', { n })
        list[1] = { slot = 0, number = n }
    end
    return list
end

local function refresh(src)
    local list = scan(src)
    local now = {}
    for _, p in ipairs(list) do if p.number then now[p.number] = true end end
    for n in pairs(phonesOf[src] or {}) do
        if not now[n] and srcOf[n] == src then srcOf[n] = nil end
    end
    for n in pairs(now) do
        local other = srcOf[n]
        if other and other ~= src and phonesOf[other] then phonesOf[other][n] = nil if numberOf[other] == n then numberOf[other] = nil end end
        srcOf[n] = src
    end
    phonesOf[src] = now
    if numberOf[src] and not now[numberOf[src]] then
        endCallOf(src, 'A hívás megszakadt.')
        numberOf[src] = nil
        TriggerClientEvent('origin_phone:lost', src)
    end
    if not numberOf[src] then
        for _, p in ipairs(list) do
            if p.number then
                numberOf[src] = p.number
                activeSlot[src] = p.slot
                TriggerClientEvent('origin_phone:active', src)
                break
            end
        end
    end
    return list
end

local function choose(src, slot)
    local x = ESX.GetPlayerFromId(src)
    if not x then return nil, 'A karaktered még töltődik.' end
    local list = refresh(src)
    if #list == 0 then return nil, 'Nincs nálad telefon.' end
    local pick
    slot = tonumber(slot) or activeSlot[src]
    if inCall[src] then slot = nil end
    for _, p in ipairs(list) do if slot and p.slot == slot then pick = p end end
    if not pick and numberOf[src] then for _, p in ipairs(list) do if p.number == numberOf[src] then pick = p end end end
    pick = pick or list[1]
    if not pick.number then
        pick.number = claimNumber(x.identifier)
        invSetMeta(src, pick.slot, pick.number)
        phonesOf[src] = phonesOf[src] or {}
        phonesOf[src][pick.number] = true
        srcOf[pick.number] = src
    end
    activeSlot[src] = pick.slot
    if numberOf[src] ~= pick.number then endCallOf(src) end
    setActive(src, pick.number)
    return pick.number
end

local function unbind(src)
    endCallOf(src)
    for n in pairs(phonesOf[src] or {}) do if srcOf[n] == src then srcOf[n] = nil end end
    local n = numberOf[src]
    if n and srcOf[n] == src then srcOf[n] = nil end
    numberOf[src], phonesOf[src], activeSlot[src], lastMsg[src] = nil, nil, nil, nil
    for k in pairs(unlocked) do if k:find('^' .. src .. ':') then unlocked[k] = nil end end
end

AddEventHandler('esx:playerLoaded', function(src) SetTimeout(3000, function() if GetPlayerName(src) then refresh(src) end end) end)
AddEventHandler('esx:playerDropped', function(src) unbind(src) end)
AddEventHandler('playerDropped', function() unbind(source) end)

CreateThread(function()
    Wait(3000)
    while true do
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            if ESX.GetPlayerFromId(src) then pcall(refresh, src) end
            Wait(50)
        end
        Wait(Config.ScanInterval * 1000)
    end
end)

local usableDone = false

local function registerUsable()
    if not Config.RequireItem then return end
    CreateThread(function()
        Wait(1500)
        if invType() == 'origin' then
            local ok = pcall(function()
                exports.origin_inventory:RegisterUsable(Config.RequireItem, function(src, _, slot)
                    TriggerClientEvent('origin_phone:useItem', src, slot)
                end)
            end)
            if not ok then print('^1[origin_phone] Nem sikerült a telefont használható tárgyként regisztrálni.^0') end
        elseif not usableDone then
            usableDone = true
            ESX.RegisterUsableItem(Config.RequireItem, function(src, _, item)
                TriggerClientEvent('origin_phone:useItem', src, type(item) == 'table' and item.slot or nil)
            end)
        end
    end)
end

registerUsable()
AddEventHandler('onResourceStart', function(r) if r == 'origin_inventory' or r == 'ox_inventory' then registerUsable() end end)

local function hasPhone(src)
    return numberOf[src] ~= nil and srcOf[numberOf[src]] == src
end

local function isUnlocked(src)
    local n = numberOf[src]
    if not n then return false end
    if unlocked[src .. ':' .. n] then return true end
    local pin = MySQL.scalar.await('SELECT pin FROM origin_phones WHERE number = ?', { n })
    if not pin or pin == '' then unlocked[src .. ':' .. n] = true return true end
    return false
end

local function started(r) return GetResourceState(r) == 'started' end

local function trim(s, max)
    s = tostring(s or ''):gsub('[%c]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if utf8.len(s) == nil then return '' end
    if max and utf8.len(s) > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

local function digits(s) return (tostring(s or ''):gsub('%D', '')):sub(1, 15) end

local function numberExists(n)
    if Config.TestMode and n == Config.TestNumber then return true end
    return srcOf[n] ~= nil or MySQL.scalar.await('SELECT 1 FROM origin_phones WHERE number = ?', { n }) ~= nil
end

local function identifierOf(number)
    return MySQL.scalar.await('SELECT owner FROM origin_phones WHERE number = ?', { number })
end

local function jobOf(src)
    local x = ESX.GetPlayerFromId(src)
    return x and x.getJob().name or nil
end

local function serviceByKey(key)
    for _, s in ipairs(Config.Services) do if s.key == key then return s end end
end

local function servicesOfJob(job)
    local out = {}
    for _, s in ipairs(Config.Services) do
        for _, j in ipairs(s.jobs) do if j == job then out[s.key] = true end end
    end
    return out
end

local function notify(src, title, text, app)
    TriggerClientEvent('origin_phone:notify', src, { title = title, text = text, app = app })
end

local rpc = {}

local function deliverMessage(from, to, text)
    MySQL.insert.await('INSERT INTO origin_phone_messages (sender, receiver, message) VALUES (?, ?, ?)', { from, to, text })
    local msg = { sender = from, message = text, at = os.date('%m.%d. %H:%M') }
    local t = srcOf[to]
    if t then
        if numberOf[t] == to then TriggerClientEvent('origin_phone:message', t, msg)
        else TriggerClientEvent('origin_phone:notify', t, { title = 'Üzenetek', text = 'Üzenet érkezett a másik telefonodra (' .. to .. ').', app = 'messages' }) end
    end
    return msg
end

local open = { load = true, unlock = true }
local lockedOk = { answer = true, hangup = true }

RegisterNetEvent('origin_phone:rpc', function(reqId, name, data)
    local src = source
    local fn = rpc[name]
    local res
    if fn and not open[name] and invOn() and (lastMsg['r' .. src] or 0) < GetGameTimer() - 2000 then
        lastMsg['r' .. src] = GetGameTimer()
        refresh(src)
    end
    if fn and (open[name] or (hasPhone(src) and (lockedOk[name] or isUnlocked(src)))) then
        local ok, r = pcall(fn, src, type(data) == 'table' and data or {})
        if ok then res = r else print(('^1[origin_phone] %s: %s^0'):format(name, r)) end
    end
    TriggerClientEvent('origin_phone:rpc', src, reqId, res)
end)

local function contactsOf(identifier)
    return MySQL.query.await('SELECT id, name, number FROM origin_phone_contacts WHERE owner = ? ORDER BY name', { identifier }) or {}
end

local function threadsOf(number)
    local rows = MySQL.query.await([[
        SELECT sender, receiver, message, is_read, DATE_FORMAT(created_at, '%Y.%m.%d. %H:%i') AS at
        FROM origin_phone_messages WHERE sender = ? OR receiver = ? ORDER BY id DESC LIMIT 400
    ]], { number, number }) or {}
    local list, index = {}, {}
    for _, r in ipairs(rows) do
        local other = r.sender == number and r.receiver or r.sender
        local t = index[other]
        if not t then
            t = { number = other, last = r.message, at = r.at, unread = 0 }
            index[other] = t
            list[#list + 1] = t
        end
        if r.receiver == number and r.is_read == 0 then t.unread = t.unread + 1 end
    end
    return list
end

local function callsOf(number)
    return MySQL.query.await([[
        SELECT id, caller, receiver, status, duration, DATE_FORMAT(created_at, '%m.%d. %H:%i') AS at
        FROM origin_phone_calls WHERE caller = ? OR receiver = ? ORDER BY id DESC LIMIT 40
    ]], { number, number }) or {}
end

local function linkedBank() return Config.UseOriginBank ~= false and GetResourceState('origin_bank') == 'started' end

local function bankOf(src)
    if linkedBank() then
        local ok, o = pcall(function() return exports.origin_bank:Mobile(src, 'overview') end)
        if ok and type(o) == 'table' and not o.error then
            local hist = {}
            for _, h in ipairs(o.recent or {}) do
                hist[#hist + 1] = { amount = tonumber(h.amount) or 0, label = h.label or '', other = h.other, kind = h.kind, at = tostring(h.at or ''):sub(1, 17) }
            end
            return {
                linked = true, balance = o.bank, cash = o.cash, savings = o.savings, debt = o.debt, number = o.number,
                bankName = o.brand and o.brand.name or 'Origin Bank', fee = o.fee, transferMax = o.transferMax,
                canTransfer = o.mobileTransfer, canSave = o.mobileSavings, savingsRate = o.savingsRate, prefix = o.prefix, history = hist,
            }
        end
    end
    local x = ESX.GetPlayerFromId(src)
    local history = MySQL.query.await('SELECT amount, label, DATE_FORMAT(created_at, "%m.%d. %H:%i") AS at FROM origin_phone_bank WHERE identifier = ? ORDER BY id DESC LIMIT 20', { x.identifier }) or {}
    return { balance = x.getAccount('bank').money, history = history }
end

local function alertsFor(job)
    local mine = servicesOfJob(job)
    local out = {}
    for _, a in pairs(alerts) do if mine[a.service] then out[#out + 1] = a end end
    table.sort(out, function(a, b) return a.id > b.id end)
    return out
end

local function settingsOf(number)
    local ok, st = pcall(json.decode, MySQL.scalar.await('SELECT settings FROM origin_phones WHERE number = ?', { number }) or '{}')
    st = ok and type(st) == 'table' and st or {}
    if st.lockscreen == nil then st.lockscreen = Config.LockScreen ~= false end
    if st.previews == nil then st.previews = true end
    st.volume = tonumber(st.volume) or 70
    st.ringtone = st.ringtone or Config.Ringtones[1].id
    st.notif = st.notif or Config.NotifSounds[1].id
    return st
end

Phone.ui = function()
    return {
        os = Config.OSName,
        model = Config.Model,
        carrier = Config.Carrier,
        city = Config.CityName,
        key = Config.OpenKey,
        ringtones = Config.Ringtones,
        notifSounds = Config.NotifSounds,
        lang = Config.Locale,
    }
end

rpc.status = function(src)
    local x = ESX.GetPlayerFromId(src)
    if not x then return nil end
    local function acc(n) local a = x.getAccount(n) return a and a.money or 0 end
    local job = x.getJob() or {}
    local pp
    if started('origin_pp') then
        local ok, r = pcall(function() return exports.origin_pp:GetPP(src) end)
        if ok then pp = tonumber(r) or 0 end
    end
    local jobDuty
    if started('origin_jobtag') then
        local ok, r = pcall(function() return exports.origin_jobtag:IsOnDuty(src) end)
        if ok then jobDuty = r and true or false end
    end
    local adminDuty = false
    if started('origin_core') then
        local ok, r = pcall(function() return exports.origin_core:IsOnDuty(src) end)
        if ok then adminDuty = r and true or false end
    end
    local st = Player(src).state
    return {
        id = src,
        name = x.getName(),
        cash = x.getMoney(),
        bank = acc('bank'),
        black = acc('black_money'),
        pp = pp,
        job = job.label,
        grade = job.grade_label,
        jobDuty = jobDuty,
        adminDuty = adminDuty,
        levels = st and st.levels or nil,
        online = #GetPlayers(),
        max = GetConvarInt('sv_maxclients', 48),
        at = os.date('%H:%M:%S'),
    }
end

rpc.load = function(src, d)
    local number, err = choose(src, d.slot)
    if not number then return { error = err } end
    local x = ESX.GetPlayerFromId(src)
    local settings = settingsOf(number)
    if not isUnlocked(src) then
        return { locked = true, number = number, settings = { wallpaper = settings.wallpaper, lockscreen = settings.lockscreen, light = settings.light, ringtone = settings.ringtone, notif = settings.notif, volume = settings.volume, silent = settings.silent, dnd = settings.dnd, previews = false }, wallpapers = Config.Wallpapers, ui = Phone.ui() }
    end
    local services = {}
    for _, s in ipairs(Config.Services) do services[#services + 1] = { key = s.key, label = s.label, icon = s.icon } end
    local job = x.getJob()
    settings.pin = MySQL.scalar.await('SELECT pin FROM origin_phones WHERE number = ?', { number }) ~= nil
    return {
        number = number,
        name = x.getName(),
        settings = settings,
        wallpapers = Config.Wallpapers,
        apps = {
            garage = started('origin_garage'),
            gov = true,
            bills = started('origin_szamla'),
            camera = true,
            fuel = started('origin_fuel'),
        },
        adFee = Config.Ads.fee,
        adLength = Config.Ads.length,
        maxTransfer = Config.MaxTransfer,
        numberLength = Config.NumberLength,
        contacts = contactsOf(number),
        threads = threadsOf(number),
        groups = Phone.groupsOf(number),
        calls = callsOf(number),
        bank = bankOf(src),
        services = services,
        alertsEnabled = next(servicesOfJob(job.name)) ~= nil,
        alerts = alertsFor(job.name),
        maxMessage = Config.MessageLength,
        social = Phone.socialAccount(number),
        mail = Phone.mailAccount(number),
        mailDomain = Config.Mail.domain,
        ui = Phone.ui(),
        test = Config.TestMode and { number = Config.TestNumber, name = Config.TestName } or nil,
    }
end

rpc.unlock = function(src, d)
    local n = numberOf[src]
    if not n then return { error = 'Nincs aktív telefon.' } end
    local key = 'pin' .. src
    if lastMsg[key] and lastMsg[key].n >= 5 and os.time() - lastMsg[key].t < 60 then return { error = 'Túl sok hibás próbálkozás, várj egy percet.' } end
    local pin = MySQL.scalar.await('SELECT pin FROM origin_phones WHERE number = ?', { n })
    if pin and pin ~= '' and tostring(d.pin or '') ~= pin then
        local l = lastMsg[key] or { n = 0, t = os.time() }
        if os.time() - l.t > 60 then l = { n = 0, t = os.time() } end
        l.n = l.n + 1
        lastMsg[key] = l
        return { error = 'Hibás PIN-kód.' }
    end
    lastMsg[key] = nil
    unlocked[src .. ':' .. n] = true
    return rpc.load(src, {})
end

rpc.setPin = function(src, d)
    local pin = tostring(d.pin or '')
    if pin ~= '' and not pin:match('^%d%d%d%d$') then return { error = 'A PIN 4 számjegyből álljon.' } end
    MySQL.update.await('UPDATE origin_phones SET pin = ? WHERE number = ?', { pin ~= '' and pin or nil, numberOf[src] })
    return { ok = true, pin = pin ~= '' }
end

rpc.thread = function(src, d)
    local me, other = numberOf[src], digits(d.number)
    local rows = MySQL.query.await([[
        SELECT id, sender, message, DATE_FORMAT(created_at, '%m.%d. %H:%i') AS at FROM origin_phone_messages
        WHERE (sender = ? AND receiver = ?) OR (sender = ? AND receiver = ?) ORDER BY id DESC LIMIT 60
    ]], { me, other, other, me }) or {}
    MySQL.update('UPDATE origin_phone_messages SET is_read = 1 WHERE sender = ? AND receiver = ? AND is_read = 0', { other, me })
    local out = {}
    for i = #rows, 1, -1 do out[#out + 1] = rows[i] end
    return out
end

rpc.send = function(src, d)
    local me, to = numberOf[src], digits(d.number)
    local text = tostring(d.message or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if d.gps then
        local c = GetEntityCoords(GetPlayerPed(src))
        text = ('GPS:%.1f,%.1f'):format(c.x, c.y)
    end
    if text == '' then return { ok = false } end
    if #text > Config.MessageLength * 2 then text = text:sub(1, Config.MessageLength * 2) end
    if lastMsg[src] and GetGameTimer() - lastMsg[src] < 800 then return { ok = false, error = 'Túl gyorsan küldesz üzeneteket.' } end
    if to == '' or to == me then return { ok = false, error = 'Érvénytelen szám.' } end
    if not numberExists(to) then return { ok = false, error = 'Ez a szám nem létezik.' } end
    lastMsg[src] = GetGameTimer()
    local msg = deliverMessage(me, to, text)
    if Phone.testReply and to == Config.TestNumber then Phone.testReply(src, me, text) end
    return { ok = true, message = msg }
end

rpc.contactSave = function(src, d)
    local x = { identifier = numberOf[src] }
    local name = tostring(d.name or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 40)
    local number = digits(d.number)
    if name == '' or #number < 4 then return { ok = false, error = 'Adj meg nevet és számot.' } end
    if tonumber(d.id) then
        MySQL.update.await('UPDATE origin_phone_contacts SET name = ?, number = ? WHERE id = ? AND owner = ?', { name, number, tonumber(d.id), x.identifier })
    else
        MySQL.insert.await('INSERT INTO origin_phone_contacts (owner, name, number) VALUES (?, ?, ?)', { x.identifier, name, number })
    end
    return { ok = true, contacts = contactsOf(x.identifier) }
end

rpc.contactDelete = function(src, d)
    local x = { identifier = numberOf[src] }
    MySQL.update.await('DELETE FROM origin_phone_contacts WHERE id = ? AND owner = ?', { tonumber(d.id) or 0, x.identifier })
    return { ok = true, contacts = contactsOf(x.identifier) }
end

local function startRingNear(c)
    local st = settingsOf(c.nb)
    if st.silent or st.dnd or (Config.RingDistance or 0) <= 0 then return end
    local ped = GetPlayerPed(c.b)
    if not ped or ped == 0 then return end
    local pos = GetEntityCoords(ped)
    local near = {}
    for _, id in ipairs(GetPlayers()) do
        local p = tonumber(id)
        if p ~= c.b then
            local pp = GetPlayerPed(p)
            if pp and pp ~= 0 and #(GetEntityCoords(pp) - pos) < Config.RingDistance * 2 then
                near[#near + 1] = p
                TriggerClientEvent('origin_phone:ringNear', p, c.b, st.ringtone, st.volume)
            end
        end
    end
    c.near = near
end

local function logCall(c, status)
    local dur = c.started and (os.time() - c.started) or 0
    MySQL.insert('INSERT INTO origin_phone_calls (caller, receiver, status, duration) VALUES (?, ?, ?, ?)', { c.na, c.nb, status, dur })
end

local function endCall(id, status, reasonA, reasonB)
    local c = calls[id]
    if not c then return end
    calls[id] = nil
    inCall[c.a], inCall[c.b] = nil, nil
    logCall(c, status)
    stopRingNear(c)
    if c.a and GetPlayerName(c.a) then TriggerClientEvent('origin_phone:call', c.a, { id = id, state = 'ended', reason = reasonA, number = c.nb, status = status }) end
    if c.b and GetPlayerName(c.b) then TriggerClientEvent('origin_phone:call', c.b, { id = id, state = 'ended', reason = reasonB, number = c.na, status = status, missed = status == 'missed' }) end
end

rpc.call = function(src, d)
    local me, to = numberOf[src], digits(d.number)
    if inCall[src] then return { ok = false, error = 'Már hívásban vagy.' } end
    if to == '' or to == me then return { ok = false, error = 'Érvénytelen szám.' } end
    if not numberExists(to) then return { ok = false, error = 'Ez a szám nem létezik.' } end
    if Phone.testCall and to == Config.TestNumber then return Phone.testCall(src, me) end
    local t = srcOf[to]
    if t and numberOf[t] ~= to and not inCall[t] then setActive(t, to) activeSlot[t] = nil end
    if not t or numberOf[t] ~= to then
        MySQL.insert('INSERT INTO origin_phone_calls (caller, receiver, status) VALUES (?, ?, ?)', { me, to, 'missed' })
        return { ok = false, error = 'A hívott fél jelenleg nem elérhető.' }
    end
    if inCall[t] then return { ok = false, error = 'A vonal foglalt.' } end
    callSeq = callSeq + 1
    local id = callSeq
    calls[id] = { a = src, b = t, na = me, nb = to, state = 'ringing' }
    inCall[src], inCall[t] = id, id
    TriggerClientEvent('origin_phone:call', t, { id = id, state = 'incoming', number = me })
    TriggerClientEvent('origin_phone:call', src, { id = id, state = 'ringing', number = to })
    startRingNear(calls[id])
    SetTimeout(Config.RingSeconds * 1000, function()
        local c = calls[id]
        if c and c.state == 'ringing' then endCall(id, 'missed', 'Nem vették fel.', 'Nem fogadott hívás.') end
    end)
    return { ok = true, id = id, number = to }
end

rpc.answer = function(src, d)
    local c = calls[tonumber(d.id) or 0]
    if not c or c.b ~= src or c.state ~= 'ringing' then return { ok = false } end
    c.state, c.started = 'active', os.time()
    stopRingNear(c)
    local channel = Config.CallChannelBase + tonumber(d.id)
    if c.a then TriggerClientEvent('origin_phone:call', c.a, { id = d.id, state = 'active', number = c.nb, channel = channel }) end
    if c.onAnswer then c.onAnswer(tonumber(d.id)) end
    TriggerClientEvent('origin_phone:call', c.b, { id = d.id, state = 'active', number = c.na, channel = channel })
    return { ok = true }
end

rpc.hangup = function(src, d)
    local id = tonumber(d.id) or inCall[src]
    local c = id and calls[id]
    if not c or (c.a ~= src and c.b ~= src) then return { ok = false } end
    if c.state == 'active' then
        endCall(id, 'answered', 'Hívás vége.', 'Hívás vége.')
    elseif src == c.b then
        endCall(id, 'declined', 'A hívott fél elutasította a hívást.', nil)
    else
        endCall(id, 'missed', nil, 'Nem fogadott hívás.')
    end
    return { ok = true }
end

rpc.calls = function(src) return callsOf(numberOf[src]) end
rpc.threads = function(src) return threadsOf(numberOf[src]) end

local function bankTarget(input)
    input = tostring(input or ''):gsub('%s', ''):upper()
    local digitsOnly = input:gsub('%D', '')
    if input:match('^%a+%d+$') then return input end
    if digitsOnly ~= '' and #digitsOnly == Config.NumberLength then
        local owner = identifierOf(digitsOnly)
        if not owner then return nil, 'Ehhez a telefonszámhoz nem tartozik bankszámla.' end
        local acc = MySQL.scalar.await('SELECT number FROM origin_bank_accounts WHERE identifier = ?', { owner })
        if not acc then return nil, 'A címzettnek még nincs bankszámlája.' end
        return acc
    end
    return nil, 'Adj meg telefonszámot vagy számlaszámot.'
end

rpc.bankLookup = function(src, d)
    if not linkedBank() then return { error = 'Nem elérhető.' } end
    local to, err = bankTarget(d.to)
    if not to then return { error = err } end
    return exports.origin_bank:Mobile(src, 'lookup', { to = to })
end

rpc.bankSave = function(src, d)
    if not linkedBank() then return { error = 'Nem elérhető.' } end
    local r = exports.origin_bank:Mobile(src, 'save', { amount = tonumber(d.amount), out = d.out == true })
    if r and r.ok then r.bank = bankOf(src) end
    return r
end

rpc.bankHistory = function(src)
    if not linkedBank() then return { list = (bankOf(src) or {}).history or {} } end
    local r = exports.origin_bank:Mobile(src, 'history', {})
    local out = {}
    for _, h in ipairs((r and r.list) or {}) do
        out[#out + 1] = { amount = tonumber(h.amount) or 0, label = h.label or '', other = h.other, kind = h.kind, at = tostring(h.at or ''):sub(1, 17) }
    end
    return { list = out }
end

local function legacyTransfer(src, d)
    local x = ESX.GetPlayerFromId(src)
    local to = digits(d.number)
    local amount = math.floor(tonumber(d.amount) or 0)
    local note = tostring(d.note or ''):sub(1, 60)
    if amount < 1 or amount > Config.MaxTransfer then return { ok = false, error = ('Az összeg 1 és %d között lehet.'):format(Config.MaxTransfer) } end
    if to == numberOf[src] then return { ok = false, error = 'Magadnak nem utalhatsz.' } end
    local targetId = identifierOf(to)
    if not targetId then return { ok = false, error = 'Ehhez a számhoz nem tartozik bankszámla.' } end
    if x.getAccount('bank').money < amount then return { ok = false, error = 'Nincs elég pénz a számládon.' } end
    x.removeAccountMoney('bank', amount, 'Telefonos utalás')
    local t = srcOf[to]
    local xt = t and ESX.GetPlayerFromId(t)
    if xt and xt.identifier == targetId then
        xt.addAccountMoney('bank', amount, 'Telefonos utalás')
        notify(t, 'Bank', ('$%d érkezett a számládra (%s).'):format(amount, numberOf[src]))
    else
        MySQL.update.await("UPDATE users SET accounts = JSON_SET(accounts, '$.bank', CAST(JSON_EXTRACT(accounts, '$.bank') AS SIGNED) + ?) WHERE identifier = ?", { amount, targetId })
    end
    local label = note ~= '' and (' – ' .. note) or ''
    MySQL.insert('INSERT INTO origin_phone_bank (identifier, amount, label) VALUES (?, ?, ?)', { x.identifier, -amount, 'Utalás: ' .. to .. label })
    MySQL.insert('INSERT INTO origin_phone_bank (identifier, amount, label) VALUES (?, ?, ?)', { targetId, amount, 'Utalás tőle: ' .. numberOf[src] .. label })
    return { ok = true, bank = bankOf(src) }
end

rpc.transfer = function(src, d)
    if not linkedBank() then return legacyTransfer(src, d) end
    local to, err = bankTarget(d.number)
    if not to then return { ok = false, error = err } end
    local r = exports.origin_bank:Mobile(src, 'transfer', { to = to, amount = tonumber(d.amount), note = d.note })
    if not r or r.error then return { ok = false, error = (r and r.error) or 'Sikertelen utalás.' } end
    return { ok = true, message = r.message, bank = bankOf(src) }
end

rpc.bank = function(src) return bankOf(src) end

rpc.service = function(src, d)
    local s = serviceByKey(d.service)
    local text = tostring(d.message or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 200)
    if not s or #text < 3 then return { ok = false, error = 'Írd le röviden, mi történt.' } end
    if lastMsg['s' .. src] and os.time() - lastMsg['s' .. src] < 30 then return { ok = false, error = 'Várj egy kicsit a következő hívás előtt.' } end
    lastMsg['s' .. src] = os.time()
    local x = ESX.GetPlayerFromId(src)
    local c = GetEntityCoords(GetPlayerPed(src))
    alertSeq = alertSeq + 1
    local a = { id = alertSeq, service = s.key, label = s.label, from = numberOf[src], name = x.getName(), message = text, x = c.x, y = c.y, at = os.date('%H:%M'), created = os.time() }
    alerts[a.id] = a
    local sent = 0
    for _, id in ipairs(GetPlayers()) do
        local p = tonumber(id)
        if servicesOfJob(jobOf(p))[s.key] then sent = sent + 1 TriggerClientEvent('origin_phone:alert', p, a) end
    end
    return { ok = true, none = sent == 0 }
end

rpc.serviceAccept = function(src, d)
    local a = alerts[tonumber(d.id) or 0]
    if not a or not servicesOfJob(jobOf(src))[a.service] then return { ok = false } end
    local x = ESX.GetPlayerFromId(src)
    a.accepted = x.getName()
    local r = srcOf[a.from]
    if r then notify(r, a.label, ('%s elfogadta a hívásodat, úton van.'):format(a.accepted)) end
    for _, id in ipairs(GetPlayers()) do
        local p = tonumber(id)
        if servicesOfJob(jobOf(p))[a.service] then TriggerClientEvent('origin_phone:alertUpdate', p, { id = a.id, accepted = a.accepted }) end
    end
    return { ok = true }
end

local function pickId(list, id, def)
    for _, v in ipairs(list or {}) do if v.id == id then return id end end
    return def
end

rpc.settings = function(src, d)
    local cur = settingsOf(numberOf[src])
    local function bool(k) if d[k] == nil then return cur[k] == true end return d[k] == true end
    local vol = math.floor(tonumber(d.volume) or tonumber(cur.volume) or 70)
    local st = {
        wallpaper = pickId(Config.Wallpapers, d.wallpaper or cur.wallpaper, Config.Wallpapers[1].id),
        ringtone = pickId(Config.Ringtones, d.ringtone or cur.ringtone, Config.Ringtones[1].id),
        notif = pickId(Config.NotifSounds, d.notif or cur.notif, Config.NotifSounds[1].id),
        volume = math.max(0, math.min(100, vol)),
        silent = bool('silent'),
        dnd = bool('dnd'),
        streamer = bool('streamer'),
        light = bool('light'),
        lockscreen = d.lockscreen == nil and cur.lockscreen ~= false or d.lockscreen == true,
        previews = d.previews == nil and cur.previews ~= false or d.previews == true,
        callsSeen = math.floor(tonumber(d.callsSeen) or tonumber(cur.callsSeen) or 0),
    }
    MySQL.update.await('UPDATE origin_phones SET settings = ? WHERE number = ?', { json.encode(st), numberOf[src] })
    st.pin = MySQL.scalar.await('SELECT pin FROM origin_phones WHERE number = ?', { numberOf[src] }) ~= nil
    return { ok = true, settings = st }
end

rpc.bills = function(src)
    if not started('origin_szamla') then return { bills = {}, fines = {}, history = {} } end
    return exports.origin_szamla:List(src)
end

rpc.payBill = function(src, d)
    if not started('origin_szamla') then return { error = 'A számlarendszer nem elérhető.' } end
    local r = d.fine and exports.origin_szamla:PayFine(src, tonumber(d.id)) or exports.origin_szamla:Pay(src, tonumber(d.id))
    if r and r.ok then
        local x = ESX.GetPlayerFromId(src)
        MySQL.insert('INSERT INTO origin_phone_bank (identifier, amount, label) VALUES (?, ?, ?)', { x.identifier, -(tonumber(d.total) or 0), d.fine and 'Bírság befizetése' or 'Számla kifizetése' })
        r.bank = bankOf(src)
    end
    return r
end

local function adsList()
    return MySQL.query.await("SELECT id, number, name, text, DATE_FORMAT(created_at, '%m.%d. %H:%i') AS at FROM origin_phone_ads WHERE created_at > NOW() - INTERVAL ? HOUR ORDER BY id DESC LIMIT 60", { Config.Ads.keepHours }) or {}
end

rpc.ads = function(src)
    local x = ESX.GetPlayerFromId(src)
    local list = adsList()
    for _, a in ipairs(list) do a.mine = a.number == numberOf[src] end
    return list
end

rpc.adPost = function(src, d)
    local x = ESX.GetPlayerFromId(src)
    local text = trim(d.text, Config.Ads.length)
    if utf8.len(text) < 10 then return { error = 'A hirdetés legalább 10 karakter legyen.' } end
    local key = 'ad' .. x.identifier
    if lastMsg[key] and os.time() - lastMsg[key] < Config.Ads.cooldown then return { error = 'Nemrég adtál fel hirdetést, várj egy kicsit.' } end
    if Config.Ads.fee > 0 then
        if x.getAccount('bank').money < Config.Ads.fee then return { error = ('A hirdetés díja $%d, nincs ennyi a számládon.'):format(Config.Ads.fee) } end
        x.removeAccountMoney('bank', Config.Ads.fee, 'Hirdetés')
        MySQL.insert('INSERT INTO origin_phone_bank (identifier, amount, label) VALUES (?, ?, ?)', { x.identifier, -Config.Ads.fee, 'Hirdetés díja' })
    end
    lastMsg[key] = os.time()
    MySQL.insert.await('INSERT INTO origin_phone_ads (identifier, number, name, text) VALUES (?, ?, ?, ?)', { x.identifier, numberOf[src], x.getName(), text })
    for p, n in pairs(numberOf) do
        if p ~= src then TriggerClientEvent('origin_phone:notify', p, { title = 'Hirdetések', text = text:sub(1, 80), app = 'ads', quiet = true }) end
    end
    return { ok = true, list = rpc.ads(src) }
end

rpc.adDelete = function(src, d)
    local x = ESX.GetPlayerFromId(src)
    MySQL.update.await('DELETE FROM origin_phone_ads WHERE id = ? AND identifier = ?', { tonumber(d.id) or 0, x.identifier })
    return { ok = true, list = rpc.ads(src) }
end

rpc.notes = function(src)
    local x = { identifier = numberOf[src] }
    return MySQL.query.await("SELECT id, title, body, DATE_FORMAT(updated_at, '%Y.%m.%d. %H:%i') AS at FROM origin_phone_notes WHERE identifier = ? ORDER BY updated_at DESC LIMIT 100", { x.identifier }) or {}
end

rpc.noteSave = function(src, d)
    local x = { identifier = numberOf[src] }
    local title = trim(d.title, 60)
    local body = tostring(d.body or ''):sub(1, 4000)
    if title == '' then title = trim(body, 40) end
    if title == '' then return { error = 'Üres jegyzet.' } end
    if tonumber(d.id) then
        MySQL.update.await('UPDATE origin_phone_notes SET title = ?, body = ? WHERE id = ? AND identifier = ?', { title, body, tonumber(d.id), x.identifier })
    else
        local n = MySQL.scalar.await('SELECT COUNT(*) FROM origin_phone_notes WHERE identifier = ?', { x.identifier }) or 0
        if n >= 100 then return { error = 'Legfeljebb 100 jegyzeted lehet.' } end
        MySQL.insert.await('INSERT INTO origin_phone_notes (identifier, title, body) VALUES (?, ?, ?)', { x.identifier, title, body })
    end
    return { ok = true, list = rpc.notes(src) }
end

rpc.noteDelete = function(src, d)
    local x = { identifier = numberOf[src] }
    MySQL.update.await('DELETE FROM origin_phone_notes WHERE id = ? AND identifier = ?', { tonumber(d.id) or 0, x.identifier })
    return { ok = true, list = rpc.notes(src) }
end

rpc.garage = function(src)
    local x = ESX.GetPlayerFromId(src)
    if started('origin_garage') then
        local ok, list = pcall(function() return exports.origin_garage:GetOwnedVehicles(x.identifier) end)
        if ok and list then return list end
    end
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT plate, vehicle, stored FROM owned_vehicles WHERE owner = ?', { x.identifier }) or {}) do
        local ok, p = pcall(json.decode, r.vehicle or '{}')
        out[#out + 1] = { plate = r.plate, model = ok and p and p.model or 0, state = (tonumber(r.stored) == 1) and 'stored' or 'out' }
    end
    return out
end

rpc.locate = function(src, d)
    local x = ESX.GetPlayerFromId(src)
    local plate = trim(d.plate, 12)
    if not MySQL.scalar.await('SELECT 1 FROM owned_vehicles WHERE owner = ? AND plate = ?', { x.identifier, plate }) then return { error = 'Nem a te járműved.' } end
    local want = plate:gsub('%s', ''):upper()
    for _, v in ipairs(GetAllVehicles()) do
        if (GetVehicleNumberPlateText(v) or ''):gsub('%s', ''):upper() == want then
            local c = GetEntityCoords(v)
            return { ok = true, x = c.x, y = c.y }
        end
    end
    return { error = 'A jármű nem található a városban.' }
end

rpc.gov = function(src)
    local x = ESX.GetPlayerFromId(src)
    local u = MySQL.single.await('SELECT firstname, lastname, dateofbirth, sex, height FROM users WHERE identifier = ?', { x.identifier }) or {}
    local out = { name = ((u.firstname or '') .. ' ' .. (u.lastname or '')), dob = u.dateofbirth, sex = (u.sex == 'f' or u.sex == 'F') and 'Nő' or 'Férfi', height = u.height, job = (x.getJob().grade_label and x.getJob().grade_label ~= '' and x.getJob().grade_label ~= x.getJob().label) and (x.getJob().label .. ' – ' .. x.getJob().grade_label) or x.getJob().label }
    if started('origin_okmanyok') then pcall(function() out.idNumber = exports.origin_okmanyok:GetIdNumber(src) end) end
    local ok, lic = pcall(MySQL.query.await, 'SELECT ul.type, l.label FROM user_licenses ul LEFT JOIN licenses l ON l.type = ul.type WHERE ul.owner = ?', { x.identifier })
    if ok and type(lic) == 'table' then
        out.licenses = {}
        for _, l in ipairs(lic) do
            if not Config.SkipLicenses[l.type] then out.licenses[#out.licenses + 1] = { label = l.label or l.type } end
        end
    end
    if started('origin_dmv') then
        pcall(function()
            local l = exports.origin_dmv:GetLicenseByIdentifier(x.identifier)
            if l then out.driving = { number = l.number, categories = l.categories, points = l.points, suspended = l.suspended } end
        end)
    end
    if started('origin_szamla') then pcall(function() out.debt = exports.origin_szamla:GetUnpaidTotal(src) end) end
    return out
end

CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        for id, a in pairs(alerts) do if now - a.created > 1800 then alerts[id] = nil end end
    end
end)

exports('GetNumber', function(src) return numberOf[src] end)
exports('HasPhone', function(src)
    local x = ESX.GetPlayerFromId(src)
    if not x then return false end
    if not invOn() then return true end
    local items = invItems(src, x)
    return items ~= nil and #items > 0
end)
exports('SendMessage', function(from, to, text) return deliverMessage(tostring(from), tostring(to), tostring(text)) end)
exports('Notify', function(src, title, text, app) TriggerClientEvent('origin_phone:notify', src, { title = title, text = text, app = app }) end)
exports('IsInCall', function(src) return inCall[src] ~= nil end)
exports('GetSource', function(number) return srcOf[tostring(number)] end)

Phone.ESX, Phone.rpc, Phone.numberOf, Phone.srcOf = ESX, rpc, numberOf, srcOf
Phone.notify, Phone.digits, Phone.deliverMessage, Phone.hasPhone, Phone.trim = notify, digits, deliverMessage, hasPhone, trim
Phone.lastMsg, Phone.contactsOf, Phone.started = lastMsg, contactsOf, started
Phone.calls, Phone.inCall, Phone.endCall, Phone.alerts = calls, inCall, endCall, alerts
Phone.newCallId = function() callSeq = callSeq + 1 return callSeq end
