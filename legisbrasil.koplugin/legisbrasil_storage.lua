local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local JSON = require("json")
local util = require("util")

local Storage = {}
Storage.__index = Storage
Storage.VERSION = "0.6.0"
Storage.MAX_HISTORY = 20
Storage.DEFAULT_FONT_SIZE = 23
Storage.DEFAULT_STUDY_REPO = "https://github.com/vadeinkbrasil-collab/study-repo-template"
local LEGACY_EMPTY_STUDY_REPO = "https://github.com/vadeinkbrasil-collab/Vade-Ink"

local function readFile(path)
    if type(path) ~= "string" or path == "" then return nil end
    local handle = io.open(path, "rb")
    if not handle then return nil end
    local content = handle:read("*all")
    handle:close()
    return content
end

local function decodeJsonFile(path)
    local raw = readFile(path)
    if not raw or raw == "" then return nil end
    local ok, decoded = pcall(JSON.decode, raw)
    if ok and type(decoded) == "table" then
        return decoded
    end
    return nil
end

-- Never pass arbitrary decoded JSON values (null sentinels, functions, tables)
-- to table.concat or string helpers.
function Storage.asText(value, fallback)
    local kind = type(value)
    if kind == "string" then return value end
    if kind == "number" or kind == "boolean" then return tostring(value) end
    return fallback or ""
end

function Storage.normalize(value)
    local s = Storage.asText(value)
    local replacements = {
        ["Á"]="a", ["À"]="a", ["Ã"]="a", ["Â"]="a", ["Ä"]="a",
        ["á"]="a", ["à"]="a", ["ã"]="a", ["â"]="a", ["ä"]="a",
        ["É"]="e", ["Ê"]="e", ["È"]="e", ["Ë"]="e",
        ["é"]="e", ["ê"]="e", ["è"]="e", ["ë"]="e",
        ["Í"]="i", ["Ì"]="i", ["Ï"]="i",
        ["í"]="i", ["ì"]="i", ["ï"]="i",
        ["Ó"]="o", ["Ô"]="o", ["Õ"]="o", ["Ò"]="o", ["Ö"]="o",
        ["ó"]="o", ["ô"]="o", ["õ"]="o", ["ò"]="o", ["ö"]="o",
        ["Ú"]="u", ["Ù"]="u", ["Ü"]="u",
        ["ú"]="u", ["ù"]="u", ["ü"]="u",
        ["Ç"]="c", ["ç"]="c",
    }
    for from, to in pairs(replacements) do
        s = s:gsub(from, to)
    end
    return s:lower()
end

function Storage.shortText(value, limit)
    local s = Storage.asText(value):gsub("%s+", " ")
    limit = limit or 145
    if #s > limit then
        s = s:sub(1, limit - 3) .. "..."
    end
    return s
end

function Storage.getArticleNumber(article)
    if type(article) ~= "table" then return "" end
    local number = Storage.asText(article.number)
    if number == "" then
        local label = Storage.asText(article.label)
        number = label:match("[Aa]rt%.?%s*(%d+[%w%-]*)")
            or label:match("^(%d+[%w%-]*)")
            or ""
    end
    number = number:gsub("%s+", "")
    return number
end

local function splitArticleKey(num)
    local s = Storage.asText(num)
    local is_adct = s:find("ADCT", 1, true) ~= nil
    local digits = tonumber(s:match("^(%d+)")) or 999999
    local suffix = s:gsub("^%d+", "")
    return is_adct and 1 or 0, digits, suffix
end

function Storage.compareArticleNumbers(a, b)
    local a_adct, a_num, a_suf = splitArticleKey(Storage.getArticleNumber(a))
    local b_adct, b_num, b_suf = splitArticleKey(Storage.getArticleNumber(b))
    if a_adct ~= b_adct then return a_adct < b_adct end
    if a_num ~= b_num then return a_num < b_num end
    return a_suf < b_suf
end

function Storage.slugForNorm(norm)
    if type(norm) ~= "table" then return "" end
    local slug = Storage.asText(norm.slug)
    if slug ~= "" then return slug end
    return Storage.asText(norm.id):gsub(":", "_")
end

function Storage.new(plugin_path)
    local self = setmetatable({}, Storage)
    self.plugin_path = Storage.asText(plugin_path)
    self.data_dir = DataStorage:getDataDir() .. "/legisbrasil"
    util.makePath(self.data_dir)
    util.makePath(self.data_dir .. "/library")
    util.makePath(self.data_dir .. "/education")
    self.settings = LuaSettings:open(self.data_dir .. "/user.lua")
    self:loadPreferences()
    self:reload()
    return self
end

function Storage.getEducation(article)
    if type(article) ~= "table" then return nil end
    if type(article._education_pack) == "table" then
        return article._education_pack
    end
    if type(article.education) == "table" then
        return article.education
    end
    return nil
end

function Storage.hasEducation(article)
    local edu = Storage.getEducation(article)
    if type(edu) ~= "table" then return false end
    return Storage.asText(edu.summary) ~= ""
        or Storage.asText(edu.plain_language_summary) ~= ""
        or Storage.asText(edu.explanation) ~= ""
        or Storage.asText(edu.general_rule) ~= ""
        or (type(edu.points) == "table" and #edu.points > 0)
        or (type(edu.examples) == "table" and #edu.examples > 0)
        or (type(edu.questions) == "table" and #edu.questions > 0)
end

function Storage:loadPreferences()
    local auto_update = self.settings:readSetting("auto_update", false)
    self.auto_update = type(auto_update) == "boolean" and auto_update or false

    local confirm_exit = self.settings:readSetting("confirm_exit", true)
    self.confirm_exit = type(confirm_exit) == "boolean" and confirm_exit or true

    local study_repo = self.settings:readSetting("study_repo_url", Storage.DEFAULT_STUDY_REPO)
    local cleaned_repo = Storage.asText(study_repo):gsub("^%s+", ""):gsub("%s+$", ""):gsub("/+$", "")
    if cleaned_repo == "" or cleaned_repo == LEGACY_EMPTY_STUDY_REPO then
        cleaned_repo = Storage.DEFAULT_STUDY_REPO
    end
    self.study_repo_url = cleaned_repo

    local tracked = self.settings:readSetting("tracked_norms", nil)
    if type(tracked) ~= "table" then
        tracked = { ["br:cf:1988"] = true }
    end
    self.tracked_norms = tracked

    local favorites = self.settings:readSetting("favorites", nil)
    self.favorites = type(favorites) == "table" and favorites or {}

    local history = self.settings:readSetting("history", nil)
    self.history = type(history) == "table" and history or {}

    local font_size = tonumber(self.settings:readSetting("reader_font_size", Storage.DEFAULT_FONT_SIZE))
    if not font_size or font_size < 17 or font_size > 31 then
        font_size = Storage.DEFAULT_FONT_SIZE
    end
    self.reader_font_size = font_size

    local notes = self.settings:readSetting("notes", nil)
    self.notes = type(notes) == "table" and notes or {}
end

function Storage:flush()
    if not self.settings then return end
    self.settings:saveSetting("schema_version", 1)
    self.settings:saveSetting("auto_update", self.auto_update)
    self.settings:saveSetting("confirm_exit", self.confirm_exit)
    self.settings:saveSetting("study_repo_url", self.study_repo_url)
    self.settings:saveSetting("tracked_norms", self.tracked_norms)
    self.settings:saveSetting("favorites", self.favorites)
    self.settings:saveSetting("history", self.history)
    self.settings:saveSetting("reader_font_size", self.reader_font_size)
    self.settings:saveSetting("notes", self.notes)
    self.settings:flush()
end

function Storage:adjustReaderFontSize(delta)
    local cur = tonumber(self.reader_font_size) or Storage.DEFAULT_FONT_SIZE
    local nxt = math.max(17, math.min(31, cur + (tonumber(delta) or 0)))
    if nxt ~= cur then
        self.reader_font_size = nxt
        self:flush()
    end
    return self.reader_font_size
end

local function noteKey(norm_id, number)
    return Storage.asText(norm_id) .. "#" .. Storage.asText(number)
end

function Storage:getNote(norm_id, number)
    if type(self.notes) ~= "table" then return "" end
    return Storage.asText(self.notes[noteKey(norm_id, number)])
end

function Storage:hasNote(norm_id, number)
    return self:getNote(norm_id, number) ~= ""
end

function Storage:setNote(norm_id, number, text)
    if type(self.notes) ~= "table" then self.notes = {} end
    local cleaned = Storage.asText(text):gsub("^%s+", ""):gsub("%s+$", "")
    local key = noteKey(norm_id, number)
    if cleaned == "" then
        self.notes[key] = nil
    else
        self.notes[key] = cleaned
    end
    self:flush()
    return cleaned ~= ""
end

function Storage:setConfirmExit(enabled)
    self.confirm_exit = enabled == true
    self:flush()
end

function Storage:setStudyRepoUrl(url)
    local cleaned = Storage.asText(url):gsub("^%s+", ""):gsub("%s+$", ""):gsub("/+$", "")
    self.study_repo_url = cleaned ~= "" and cleaned or Storage.DEFAULT_STUDY_REPO
    self:flush()
end

function Storage:reload()
    local bundled = decodeJsonFile(self.plugin_path .. "/data/catalog.json")
    local override_catalog = decodeJsonFile(self.data_dir .. "/catalog/catalog.json")
        or decodeJsonFile(self.data_dir .. "/catalog.json")

    local base_catalog = override_catalog or bundled or { schema_version = 1, norms = {} }
    if type(base_catalog.norms) ~= "table" then
        base_catalog.norms = {}
    end

    local bundled_by_id = {}
    if bundled and type(bundled.norms) == "table" then
        for idx, bnorm in ipairs(bundled.norms) do
            if type(bnorm) == "table" and Storage.asText(bnorm.id) ~= "" then
                bundled_by_id[Storage.asText(bnorm.id)] = bnorm
            end
        end
    end

    local manifest = decodeJsonFile(self.data_dir .. "/manifest.json")
    local manifest_by_id = {}
    if manifest and type(manifest.norms) == "table" then
        for idx, mnorm in ipairs(manifest.norms) do
            if type(mnorm) == "table" and Storage.asText(mnorm.id) ~= "" then
                manifest_by_id[Storage.asText(mnorm.id)] = mnorm
            end
        end
    end

    local norms = {}
    local seen_ids = {}
    local candidate_slugs = {}

    for idx, norm in ipairs(base_catalog.norms) do
        if type(norm) == "table" and Storage.asText(norm.id) ~= "" then
            local norm_id = Storage.asText(norm.id)
            seen_ids[norm_id] = true
            local slug = Storage.slugForNorm(norm)
            if slug ~= "" then
                candidate_slugs[slug] = norm
            end
            table.insert(norms, norm)
        end
    end

    -- Descobre pastas extras em library/ usando lfs quando disponível.
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if ok_lfs and lfs and lfs.dir then
        local library_root = self.data_dir .. "/library"
        local ok_iter, iter, dir_obj = pcall(lfs.dir, library_root)
        if ok_iter and iter then
            for entry in iter, dir_obj do
                if entry ~= "." and entry ~= ".." and not candidate_slugs[entry] then
                    local content_try = decodeJsonFile(library_root .. "/" .. entry .. "/content.json")
                    if content_try and Storage.asText(content_try.id) ~= "" then
                        local extra_id = Storage.asText(content_try.id)
                        if not seen_ids[extra_id] then
                            seen_ids[extra_id] = true
                            table.insert(norms, content_try)
                        end
                    end
                end
            end
        end
    end

    local enriched = {}
    for idx, norm in ipairs(norms) do
        local norm_id = Storage.asText(norm.id)
        local slug = Storage.slugForNorm(norm)
        local lib_dir = self.data_dir .. "/library/" .. slug
        local usb_content = slug ~= "" and decodeJsonFile(lib_dir .. "/content.json") or nil
        local usb_meta = slug ~= "" and decodeJsonFile(lib_dir .. "/metadata.json") or nil
        local manifest_entry = manifest_by_id[norm_id]

        local active_norm = norm
        local origin = "catalog_only"
        local status = "not_installed"

        if usb_content and type(usb_content.articles) == "table" and #usb_content.articles > 0 then
            active_norm = usb_content
            local via = usb_meta and Storage.asText(usb_meta.downloaded_via) or ""
            origin = via == "koreader_wifi" and "wifi_library" or "local_library"
            status = "installed"
            if manifest_entry and usb_meta then
                local m_hash = Storage.asText(manifest_entry.content_hash)
                local u_hash = Storage.asText(usb_meta.content_hash)
                if m_hash ~= "" and u_hash ~= "" and m_hash ~= u_hash then
                    status = "update_available"
                end
            end
        else
            local fallback_norm = bundled_by_id[norm_id] or norm
            if type(fallback_norm.articles) == "table" and #fallback_norm.articles > 0 then
                active_norm = fallback_norm
                origin = "bundled_demo"
                status = "installed"
            end
        end

        active_norm._slug = slug
        active_norm._origin = origin
        active_norm._status = status
        active_norm._metadata = usb_meta
        active_norm._article_count = type(active_norm.articles) == "table" and #active_norm.articles or 0

        -- Mescla pacote educacional externo (education/<slug>.json) sem alterar content.json.
        local edu_pack = slug ~= "" and decodeJsonFile(self.data_dir .. "/education/" .. slug .. ".json") or nil
        local edu_articles = (type(edu_pack) == "table" and type(edu_pack.articles) == "table")
            and edu_pack.articles
            or nil
        local edu_count = 0
        if type(active_norm.articles) == "table" then
            for art_idx, art in ipairs(active_norm.articles) do
                if type(art) == "table" then
                    local num = Storage.getArticleNumber(art)
                    if edu_articles and type(edu_articles[num]) == "table" then
                        art._education_pack = edu_articles[num]
                    else
                        art._education_pack = nil
                    end
                    if Storage.hasEducation(art) then
                        edu_count = edu_count + 1
                    end
                end
            end
        end
        active_norm._study_pack = edu_pack
        active_norm._study_count = edu_count

        table.insert(enriched, active_norm)
    end

    self.catalog = base_catalog
    self.catalog.norms = enriched
    self.manifest = manifest
end

function Storage:getInstalledNorms()
    local installed = {}
    for idx, norm in ipairs(self.catalog.norms or {}) do
        if norm._status == "installed" or norm._status == "update_available" then
            if norm._article_count > 0 then
                table.insert(installed, norm)
            end
        end
    end
    return installed
end

function Storage:getStats()
    local installed = self:getInstalledNorms()
    local total_articles = 0
    for idx, norm in ipairs(installed) do
        total_articles = total_articles + (norm._article_count or 0)
    end
    return #installed, total_articles, #(self.catalog.norms or {})
end

function Storage:findNormById(norm_id)
    local target = Storage.asText(norm_id)
    for idx, norm in ipairs(self.catalog.norms or {}) do
        if Storage.asText(norm.id) == target then
            return norm
        end
    end
    return nil
end

function Storage:findArticle(norm, article_number)
    if type(norm) ~= "table" or type(norm.articles) ~= "table" then return nil, nil end
    local target = Storage.asText(article_number)
    for idx, article in ipairs(norm.articles) do
        if Storage.getArticleNumber(article) == target then
            return article, idx
        end
    end
    return nil, nil
end

function Storage:getArticleMatches(norm, digits)
    local exact, prefix = nil, {}
    local articles = type(norm) == "table" and type(norm.articles) == "table" and norm.articles or {}
    for idx, article in ipairs(articles) do
        if type(article) == "table" then
            local number = Storage.getArticleNumber(article)
            if number ~= "" then
                if digits ~= "" and number == digits then
                    exact = article
                elseif digits == "" or number:sub(1, #digits) == digits then
                    table.insert(prefix, article)
                end
            end
        end
    end
    table.sort(prefix, Storage.compareArticleNumbers)
    return exact, prefix
end

function Storage:getStudyArticles(norm)
    local out = {}
    local articles = type(norm) == "table" and type(norm.articles) == "table" and norm.articles or {}
    for idx, article in ipairs(articles) do
        if type(article) == "table" and Storage.hasEducation(article) then
            table.insert(out, article)
        end
    end
    return out
end

function Storage:getNormSections(norm)
    local sections = {}
    local articles = type(norm) == "table" and type(norm.articles) == "table" and norm.articles or {}
    local current_title = nil
    local current_entry = nil
    for idx, article in ipairs(articles) do
        if type(article) == "table" then
            local sec = Storage.asText(article.section):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
            if sec ~= "" then
                if sec ~= current_title then
                    current_title = sec
                    current_entry = {
                        title = sec,
                        first_article = article,
                        count = 1,
                    }
                    table.insert(sections, current_entry)
                elseif current_entry then
                    current_entry.count = current_entry.count + 1
                end
            end
        end
    end
    return sections
end

function Storage:search(query, limit, norm_filter_id)
    local q = Storage.normalize(query):gsub("^%s+", ""):gsub("%s+$", "")
    if q == "" then return {} end
    limit = limit or 60
    local results = {}
    local q_digits = q:gsub("%D", "")
    local filter_id = Storage.asText(norm_filter_id)

    for idx, norm in ipairs(self:getInstalledNorms()) do
        if filter_id == "" or Storage.asText(norm.id) == filter_id then
            local norm_title = Storage.asText(norm.short_title ~= nil and norm.short_title or norm.title)
            local norm_match = Storage.normalize(norm.title):find(q, 1, true) ~= nil
            for art_idx, article in ipairs(norm.articles or {}) do
                if type(article) == "table" then
                    local num = Storage.getArticleNumber(article)
                    local label = Storage.asText(article.label)
                    local section = Storage.asText(article.section)
                    local text = Storage.asText(article.text)
                    local edu = Storage.getEducation(article)
                    local edu_summary = edu and Storage.asText(edu.summary) or ""
                    local matched = false
                    if q_digits ~= "" and q == q_digits and num == q_digits then
                        matched = true
                    elseif Storage.normalize(label):find(q, 1, true)
                        or Storage.normalize(section):find(q, 1, true)
                        or Storage.normalize(text):find(q, 1, true)
                        or (edu_summary ~= "" and Storage.normalize(edu_summary):find(q, 1, true) ~= nil)
                        or (norm_match and art_idx <= 3) then
                        matched = true
                    end
                    if matched then
                        table.insert(results, {
                            norm = norm,
                            norm_title = norm_title,
                            article = article,
                            number = num,
                        })
                        if #results >= limit then
                            return results
                        end
                    end
                end
            end
        end
    end
    return results
end

function Storage:isFavorite(norm_id, number)
    local nid = Storage.asText(norm_id)
    local num = Storage.asText(number)
    for idx, item in ipairs(self.favorites) do
        if Storage.asText(item.norm_id) == nid and Storage.asText(item.number) == num then
            return true, idx
        end
    end
    return false, nil
end

function Storage:toggleFavorite(norm, article)
    local nid = Storage.asText(norm.id)
    local num = Storage.getArticleNumber(article)
    local exists, idx = self:isFavorite(nid, num)
    if exists and idx then
        table.remove(self.favorites, idx)
        self:flush()
        return false
    end
    table.insert(self.favorites, 1, {
        norm_id = nid,
        norm_title = Storage.asText(norm.short_title ~= nil and norm.short_title or norm.title),
        number = num,
        label = Storage.asText(article.label, "Art. " .. num .. "º"),
    })
    self:flush()
    return true
end

function Storage:addHistory(norm, article)
    local nid = Storage.asText(norm.id)
    local num = Storage.getArticleNumber(article)
    for idx = #self.history, 1, -1 do
        local item = self.history[idx]
        if Storage.asText(item.norm_id) == nid and Storage.asText(item.number) == num then
            table.remove(self.history, idx)
        end
    end
    local ok_date, timestamp = pcall(os.date, "%Y-%m-%d %H:%M")
    table.insert(self.history, 1, {
        norm_id = nid,
        norm_title = Storage.asText(norm.short_title ~= nil and norm.short_title or norm.title),
        number = num,
        label = Storage.asText(article.label, "Art. " .. num .. "º"),
        opened_at = ok_date and Storage.asText(timestamp) or "",
    })
    while #self.history > Storage.MAX_HISTORY do
        table.remove(self.history)
    end
    self:flush()
end

function Storage:clearHistory()
    self.history = {}
    self:flush()
end

function Storage:setAutoUpdate(enabled)
    self.auto_update = enabled == true
    self:flush()
end

function Storage:isTracked(norm_id)
    return self.tracked_norms[Storage.asText(norm_id)] == true
end

function Storage:toggleTracked(norm_id)
    local key = Storage.asText(norm_id)
    if self.tracked_norms[key] then
        self.tracked_norms[key] = nil
    else
        self.tracked_norms[key] = true
    end
    self:flush()
    return self:isTracked(key)
end

function Storage:removeUsbNorm(norm)
    if type(norm) ~= "table" then return false end
    local slug = Storage.asText(norm._slug)
    if slug == "" then return false end
    local lib_dir = self.data_dir .. "/library/" .. slug
    local removed_any = false
    for idx, filename in ipairs({ "content.json", "metadata.json" }) do
        local path = lib_dir .. "/" .. filename
        local exists = readFile(path) ~= nil
        if exists then
            local ok = os.remove(path)
            if ok then removed_any = true end
        end
    end
    self:reload()
    return removed_any
end

return Storage
