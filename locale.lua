local dict, pats, loaded

local function load()
    loaded = true
    local lang = tostring(Config.Locale or 'hu'):lower()
    if lang == 'hu' then return end
    local raw = LoadResourceFile(GetCurrentResourceName(), ('html/locales/%s.json'):format(lang))
    if not raw then
        print(('^3[origin_phone] Nem található nyelvi fájl: html/locales/%s.json^0'):format(lang))
        return
    end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then return end
    dict = data.strings or {}
    pats = {}
    for _, p in ipairs(data.patterns or {}) do
        local h = p[1]:gsub('[%^%$%(%)%%%.%[%]%*%+%-%?]', '%%%0')
        h = h:gsub('{%d+}', '(.-)')
        pats[#pats + 1] = { '^' .. h .. '$', p[2] }
    end
end

function _T(s)
    if not loaded then load() end
    if not dict or type(s) ~= 'string' then return s end
    local k = s:gsub('%s+', ' '):match('^%s*(.-)%s*$')
    if dict[k] then return dict[k] end
    for _, p in ipairs(pats) do
        local caps = { k:match(p[1]) }
        if caps[1] then
            return (p[2]:gsub('{(%d+)}', function(i) return caps[tonumber(i)] or '' end))
        end
    end
    return s
end
