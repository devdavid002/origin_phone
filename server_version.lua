local ESX = exports['es_extended']:getSharedObject()
local RES = GetCurrentResourceName()
local current = GetResourceMetadata(RES, 'version', 0) or '0.0.0'
local announced

local function parts(v)
    local t = {}
    for n in tostring(v or ''):gmatch('%d+') do t[#t + 1] = tonumber(n) end
    return t
end

local function newer(a, b)
    a, b = parts(a), parts(b)
    for i = 1, math.max(#a, #b) do
        local x, y = a[i] or 0, b[i] or 0
        if x ~= y then return x > y end
    end
    return false
end

local function firstLines(body, n)
    local out = {}
    for raw in tostring(body or ''):gmatch('[^\r\n]+') do
        local line = raw:gsub('^%s*[-*#]+%s*', '')
        if line ~= '' then out[#out + 1] = line end
        if #out >= n then break end
    end
    return out
end

local function get(url, cb)
    PerformHttpRequest(url, function(code, body)
        local data
        if code == 200 and body then
            local ok, d = pcall(json.decode, body)
            if ok then data = d end
        end
        cb(code, data)
    end, 'GET', '', { ['User-Agent'] = RES, ['Accept'] = 'application/vnd.github+json' })
end

local function report(tag, url, notes, date)
    if newer(tag, current) then
        if announced == tag then return end
        announced = tag
        print(('^3[%s] Új verzió érhető el a GitHubon: %s (jelenlegi: %s)^0'):format(RES, tag, current))
        if date then print(('^3[%s] Kiadva: %s^0'):format(RES, date:sub(1, 10))) end
        for _, l in ipairs(notes or {}) do print(('^3[%s]   - %s^0'):format(RES, l)) end
        if url then print(('^3[%s] Letöltés: %s^0'):format(RES, url)) end
        TriggerEvent('origin_phone:updateAvailable', tag, current, url)
        if Config.GitHub.notifyAdmins then
            for _, id in ipairs(GetPlayers()) do
                local src = tonumber(id)
                local x = ESX and ESX.GetPlayerFromId(src)
                local group = x and x.getGroup and x.getGroup()
                for _, g in ipairs(Config.GitHub.adminGroups or {}) do
                    if g == group then
                        TriggerClientEvent('origin_phone:notify', src, { title = 'OriginOS', text = ('Új telefon frissítés: %s (jelenlegi: %s)'):format(tag, current), app = 'settings' })
                        break
                    end
                end
            end
        end
    elseif not announced then
        announced = current
        print(('^2[%s] A legfrissebb verzió fut (%s).^0'):format(RES, current))
    end
end

local function check()
    local G = Config.GitHub
    if not G or not G.enabled then return end
    if not G.repo or G.repo == '' or not G.repo:find('/') then
        print(('^3[%s] GitHub figyelő: állítsd be a Config.GitHub.repo értékét (pl. felhasznalo/origin_phone).^0'):format(RES))
        return
    end
    get(('https://api.github.com/repos/%s/releases/latest'):format(G.repo), function(code, d)
        if code == 200 and d and d.tag_name then
            return report(d.tag_name, d.html_url, firstLines(d.body, G.changelogLines or 5), d.published_at)
        end
        if code ~= 404 then
            print(('^1[%s] GitHub figyelő: a lekérdezés nem sikerült (HTTP %s).^0'):format(RES, tostring(code)))
            return
        end
        get(('https://api.github.com/repos/%s/tags?per_page=1'):format(G.repo), function(c2, t)
            if c2 == 200 and type(t) == 'table' and t[1] and t[1].name then
                return report(t[1].name, ('https://github.com/%s/releases'):format(G.repo))
            end
            print(('^3[%s] GitHub figyelő: a %s repóban még nincs kiadás vagy tag (HTTP %s).^0'):format(RES, G.repo, tostring(c2)))
        end)
    end)
end

CreateThread(function()
    Wait(8000)
    check()
    local hours = math.max(1, tonumber(Config.GitHub and Config.GitHub.intervalHours) or 6)
    while true do
        Wait(hours * 3600000)
        check()
    end
end)

AddEventHandler('esx:playerLoaded', function(src, x)
    local G = Config.GitHub
    if not G or not G.notifyAdmins or not announced or announced == current then return end
    local group = x and x.getGroup and x.getGroup()
    for _, g in ipairs(G.adminGroups or {}) do
        if g == group then
            SetTimeout(15000, function()
                TriggerClientEvent('origin_phone:notify', src, { title = 'OriginOS', text = ('Új telefon frissítés: %s (jelenlegi: %s)'):format(announced, current), app = 'settings' })
            end)
            return
        end
    end
end)

RegisterCommand('phoneversion', function(src)
    if src ~= 0 then return end
    announced = nil
    check()
end, true)

exports('GetVersion', function() return current, announced end)
