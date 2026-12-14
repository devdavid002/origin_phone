if not Config.TestMode then return end

local ESX = Phone.ESX
local T = tostring(Config.TestNumber)

local REPLIES = {
    'Megkaptam, köszi!',
    'Oké, mindjárt ott vagyok.',
    'Ez a teszt üzenet visszaérkezett. Minden működik.',
    'Rendben, később hívlak.',
    'Szuper, látom!',
}

local MESSAGES = {
    'Szia! Ez egy teszt üzenet a telefonrendszerből.',
    'Ráérsz ma este? Lenne egy fuvar.',
    'GPS:215.8,-810.3',
    'Ne felejtsd el a holnapi találkozót!',
}

local function isAdmin(src)
    if IsPlayerAceAllowed(src, 'command') then return true end
    local x = ESX.GetPlayerFromId(src)
    local g = x and x.getGroup and x.getGroup() or 'user'
    return g == 'admin' or g == 'superadmin' or g == 'owner' or g == 'developer'
end

local function reply(src, text)
    TriggerClientEvent('origin_phone:notify', src, { title = 'Teszt mód', text = text, app = 'settings' })
end

local function botCall(src, me, ringFor, talkFor)
    local id = Phone.newCallId()
    local c = { a = false, b = src, na = T, nb = me, state = 'ringing', bot = true }
    Phone.calls[id] = c
    Phone.inCall[src] = id
    c.onAnswer = function(cid)
        SetTimeout(talkFor * 1000, function()
            local cc = Phone.calls[cid]
            if cc and cc.state == 'active' then Phone.endCall(cid, 'answered', nil, 'A teszt hívó letette.') end
        end)
    end
    TriggerClientEvent('origin_phone:call', src, { id = id, state = 'incoming', number = T })
    SetTimeout(ringFor * 1000, function()
        local cc = Phone.calls[id]
        if cc and cc.state == 'ringing' then Phone.endCall(id, 'missed', nil, 'Nem fogadott hívás.') end
    end)
    return id
end

Phone.testCall = function(src, me)
    local id = Phone.newCallId()
    local c = { a = src, b = false, na = me, nb = T, state = 'ringing', bot = true }
    Phone.calls[id] = c
    Phone.inCall[src] = id
    TriggerClientEvent('origin_phone:call', src, { id = id, state = 'ringing', number = T })
    SetTimeout(3000, function()
        local cc = Phone.calls[id]
        if not cc or cc.state ~= 'ringing' then return end
        cc.state, cc.started = 'active', os.time()
        TriggerClientEvent('origin_phone:call', src, { id = id, state = 'active', number = T, channel = Config.CallChannelBase + id })
        SetTimeout(10000, function()
            local c2 = Phone.calls[id]
            if c2 and c2.state == 'active' then Phone.endCall(id, 'answered', 'A teszt hívó letette.', nil) end
        end)
    end)
    return { ok = true, id = id, number = T }
end

Phone.testReply = function(src, me, text)
    SetTimeout(2000, function()
        if Phone.numberOf[src] ~= me then return end
        Phone.deliverMessage(T, me, REPLIES[math.random(#REPLIES)])
    end)
end

local cmds = {}

cmds.uzenet = function(src, me)
    Phone.deliverMessage(T, me, MESSAGES[math.random(#MESSAGES)])
end

cmds.hivas = function(src, me)
    if Phone.inCall[src] then return reply(src, 'Már hívásban vagy.') end
    botCall(src, me, Config.RingSeconds, 12)
end

cmds.nemfogadott = function(src, me)
    if Phone.inCall[src] then return reply(src, 'Már hívásban vagy.') end
    botCall(src, me, 6, 12)
end

cmds.ertesites = function(src, me)
    Phone.notify(src, 'Bank', '$2 500 érkezett a számládra (' .. T .. ').', 'bank')
    SetTimeout(1500, function() Phone.notify(src, Config.Social.name, '@teszt.elek kedvelte a bejegyzésedet.', 'social') end)
    SetTimeout(3000, function()
        local c = GetEntityCoords(GetPlayerPed(src))
        TriggerClientEvent('origin_phone:alert', src, { id = 900000 + math.random(99999), service = 'police', label = 'Teszt', from = T, name = Config.TestName, message = 'Ez egy teszt riasztás.', x = c.x + 40.0, y = c.y + 40.0, at = os.date('%H:%M'), created = os.time() })
    end)
end

cmds.csenges = function(src, me)
    local c = GetEntityCoords(GetPlayerPed(src))
    TriggerClientEvent('origin_phone:testRing', src, c.x, c.y, c.z, 30)
end

RegisterCommand(Config.TestCommand, function(src, args)
    if src == 0 then return print('[origin_phone] A teszt parancs csak játékból használható.') end
    if not isAdmin(src) then return end
    local me = Phone.numberOf[src]
    if not me then return TriggerClientEvent('esx:showNotification', src, 'Nincs aktív telefonod.') end
    local fn = cmds[(args[1] or ''):lower()]
    if not fn then return reply(src, ('Parancsok: /%s uzenet | hivas | nemfogadott | ertesites | csenges. Teszt szám: %s'):format(Config.TestCommand, T)) end
    fn(src, me)
end, false)

print(('^3[origin_phone] Teszt mód bekapcsolva. Teszt szám: %s, parancs: /%s^0'):format(T, Config.TestCommand))
