local JSON = require("json")
local util = require("util")

local Parser = require("legisbrasil_parser")
local Storage = require("legisbrasil_storage")

local Downloader = {}

local USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

local function atomicWriteJson(target_path, data)
    local encoded = JSON.encode(data)
    local tmp_path = target_path .. ".tmp"
    local handle, open_err = io.open(tmp_path, "wb")
    if not handle then
        return false, "Não foi possível gravar arquivo temporário: " .. tostring(open_err)
    end
    handle:write(encoded)
    handle:close()

    os.remove(target_path)
    local ok_rename, rename_err = os.rename(tmp_path, target_path)
    if not ok_rename then
        os.remove(tmp_path)
        return false, "Falha ao finalizar gravação: " .. tostring(rename_err)
    end
    return true
end

local function fetchUrl(url, max_redirects)
    max_redirects = max_redirects or 3
    local socket = require("socket")
    local socketutil = require("socketutil")
    local http = require("socket.http")
    local https = require("ssl.https")
    local ltn12 = require("ltn12")

    local current_url = url
    for hop = 0, max_redirects do
        local sink = {}
        local requester = current_url:match("^https://") and https or http
        socketutil:set_timeout(socketutil.LARGE_BLOCK_TIMEOUT or 15, socketutil.LARGE_TOTAL_TIMEOUT or 60)
        local ok_call, code, headers, status_line = pcall(function()
            return socket.skip(1, requester.request{
                url = current_url,
                method = "GET",
                headers = {
                    ["User-Agent"] = USER_AGENT,
                    ["Accept"] = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                    ["Accept-Language"] = "pt-BR,pt;q=0.9",
                },
                sink = ltn12.sink.table(sink),
            })
        end)
        socketutil:reset_timeout()

        if not ok_call then
            return nil, nil, "Erro na requisição: " .. tostring(code)
        end

        if code == 301 or code == 302 or code == 303 or code == 307 or code == 308 then
            local location = type(headers) == "table" and (headers["location"] or headers["Location"])
            if type(location) == "string" and location ~= "" then
                current_url = location
            else
                return nil, nil, "Redirecionamento inválido sem cabeçalho Location."
            end
        elseif code == 200 then
            local body = table.concat(sink)
            local content_type = type(headers) == "table" and (headers["content-type"] or headers["Content-Type"]) or ""
            return body, content_type, nil
        else
            return nil, nil, "Servidor retornou HTTP " .. tostring(status_line or code)
        end
    end

    return nil, nil, "Excesso de redirecionamentos HTTP."
end

-- Digest simples em Lua puro (FNV-1a 32-bit + tamanho) para comparar alterações entre versões.
local function computeDigest(articles, title)
    local h = 2166136261
    local function mix(str)
        for idx = 1, #str do
            h = (h * 16777619 + str:byte(idx)) % 4294967296
        end
    end
    mix(Storage.asText(title))
    for idx, art in ipairs(articles) do
        mix(Storage.asText(art.number))
        mix(Storage.asText(art.text))
    end
    return string.format("fnv32-%08x-%d", h, #articles)
end

function Downloader.downloadNormSync(storage, norm)
    if type(norm) ~= "table" or type(norm.source) ~= "table" then
        return false, "Norma sem fonte oficial cadastrada."
    end
    local url = Storage.asText(norm.source.url)
    if url == "" then
        return false, "URL oficial ausente para esta norma."
    end

    local raw_html, content_type, fetch_err = fetchUrl(url)
    if not raw_html or #raw_html == 0 then
        return false, fetch_err or "Resposta vazia do servidor oficial."
    end

    local articles = Parser.parsePlanaltoHtml(raw_html, content_type)
    if type(articles) ~= "table" or #articles == 0 then
        return false, "Nenhum artigo reconhecido no HTML retornado por " .. url
    end

    local slug = Storage.slugForNorm(norm)
    if slug == "" then
        return false, "Identificador inválido para armazenamento local."
    end

    local norm_dir = storage.data_dir .. "/library/" .. slug
    util.makePath(norm_dir)

    local ok_date, collected_at = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")
    local ok_day, today = pcall(os.date, "%Y-%m-%d")
    local timestamp = ok_date and collected_at or ""
    local day_str = ok_day and today or ""
    local digest = computeDigest(articles, norm.title)

    local old_meta = type(norm._metadata) == "table" and norm._metadata or {}
    local prev_ver = tonumber(old_meta.content_version) or 0
    local changed = Storage.asText(old_meta.content_hash) ~= digest
    local new_ver = (changed or prev_ver == 0) and (prev_ver + 1) or prev_ver

    local content_payload = {
        schema_version = 1,
        id = norm.id,
        slug = slug,
        short_title = norm.short_title or norm.title,
        title = norm.title,
        document_type = norm.document_type or "Norma",
        number = norm.number,
        year = norm.year,
        jurisdiction = norm.jurisdiction or { level = "federal" },
        effective_status = norm.effective_status or "in_force",
        source = {
            publisher = norm.source.publisher,
            url = url,
            retrieved_at = timestamp,
        },
        collected_at = timestamp,
        content_hash = digest,
        articles = articles,
    }

    local ok_c, err_c = atomicWriteJson(norm_dir .. "/content.json", content_payload)
    if not ok_c then
        return false, err_c
    end

    local metadata_payload = {
        schema_version = 1,
        id = norm.id,
        slug = slug,
        name = norm.short_title or norm.title,
        title = norm.title,
        source = norm.source.publisher,
        source_url = url,
        last_download = day_str,
        collected_at = timestamp,
        content_version = new_ver,
        article_count = #articles,
        content_hash = digest,
        status = "installed",
        downloaded_via = "koreader_wifi",
    }

    local ok_m, err_m = atomicWriteJson(norm_dir .. "/metadata.json", metadata_payload)
    if not ok_m then
        return false, err_m
    end

    storage:reload()
    return true, {
        article_count = #articles,
        content_version = new_ver,
        changed = changed,
    }
end

local function normalizeBaseRepoUrl(raw_url)
    local url = Storage.asText(raw_url):gsub("^%s+", ""):gsub("%s+$", ""):gsub("/+$", "")
    if url == "" then return "" end
    -- Converte URL comum do GitHub (github.com/user/repo) para raw.githubusercontent.com se necessário.
    local user, repo = url:match("^https?://github%.com/([^/]+)/([^/]+)$")
    if user and repo then
        repo = repo:gsub("%.git$", "")
        return string.format("https://raw.githubusercontent.com/%s/%s/main", user, repo)
    end
    return url
end

function Downloader.fetchStudyManifest(storage)
    local base_url = normalizeBaseRepoUrl(storage.study_repo_url)
    if base_url == "" then
        return false, "Nenhuma URL de repositório configurada."
    end
    local manifest_url = base_url .. "/study_manifest.json"
    local raw_body, content_type, fetch_err = fetchUrl(manifest_url)
    if not raw_body or #raw_body == 0 then
        return false, fetch_err or ("Não foi possível baixar " .. manifest_url)
    end
    local ok_dec, decoded = pcall(JSON.decode, raw_body)
    if not ok_dec or type(decoded) ~= "table" or type(decoded.packs) ~= "table" then
        return false, "study_manifest.json inválido: esperado objeto com array 'packs'."
    end
    return true, decoded, base_url
end

function Downloader.downloadStudyPack(storage, slug, pack_url, skip_reload)
    local clean_slug = Storage.asText(slug):gsub("[^%w_%-]", "")
    if clean_slug == "" then
        return false, "Identificador de pacote inválido."
    end
    local url = Storage.asText(pack_url)
    if url == "" then
        local base_url = normalizeBaseRepoUrl(storage.study_repo_url)
        if base_url == "" then
            return false, "Configure primeiro a URL do seu repositório GitHub em Ajustes."
        end
        url = base_url .. "/education/" .. clean_slug .. ".json"
    elseif not url:match("^https?://") then
        local base_url = normalizeBaseRepoUrl(storage.study_repo_url)
        if base_url == "" then
            return false, "URL relativa sem repositório base configurado."
        end
        url = base_url .. "/" .. url:gsub("^/+", "")
    end

    local raw_body, content_type, fetch_err = fetchUrl(url)
    if not raw_body or #raw_body == 0 then
        return false, fetch_err or "Resposta vazia ao baixar pacote de estudo."
    end

    local ok_dec, decoded = pcall(JSON.decode, raw_body)
    if not ok_dec or type(decoded) ~= "table" or type(decoded.articles) ~= "table" then
        return false, "JSON de estudo inválido: esperado objeto com tabela 'articles'."
    end

    local count = 0
    for k, v in pairs(decoded.articles) do
        if type(v) == "table" then
            count = count + 1
        end
    end
    if count == 0 then
        return false, "O pacote de estudo baixado não contém artigos preenchidos."
    end

    local edu_dir = storage.data_dir .. "/education"
    util.makePath(edu_dir)
    local ok_w, err_w = atomicWriteJson(edu_dir .. "/" .. clean_slug .. ".json", decoded)
    if not ok_w then
        return false, err_w
    end

    if not skip_reload then
        storage:reload()
    end
    return true, {
        slug = clean_slug,
        article_count = count,
        version = tonumber(decoded.version) or 1,
    }
end

function Downloader.downloadAllStudyPacks(storage, force)
    local ok_m, manifest_or_err = Downloader.fetchStudyManifest(storage)
    if not ok_m then
        return false, manifest_or_err
    end

    local updated, unchanged, failed = 0, 0, {}
    local packs = type(manifest_or_err.packs) == "table" and manifest_or_err.packs or {}
    for idx, pack in ipairs(packs) do
        if type(pack) == "table" then
            local slug = Storage.asText(pack.slug)
            local norm_id = Storage.asText(pack.norm_id)
            local pack_url = Storage.asText(pack.url)
            local remote_ver = tonumber(pack.version) or 1
            local remote_count = tonumber(pack.article_count) or 0
            local norm = storage:findNormById(norm_id)
            local local_pack = norm and type(norm._study_pack) == "table" and norm._study_pack or nil
            local local_ver = local_pack and (tonumber(local_pack.version) or 1) or 0
            local local_count = norm and (tonumber(norm._study_count) or 0) or 0

            if not force and local_pack and local_ver >= remote_ver and local_count >= remote_count then
                unchanged = unchanged + 1
            else
                local ok_p, res = Downloader.downloadStudyPack(storage, slug, pack_url, true)
                if ok_p then
                    updated = updated + 1
                else
                    table.insert(failed, Storage.asText(pack.title, slug) .. ": " .. Storage.asText(res))
                end
            end
        end
    end

    storage:reload()
    return true, {
        updated = updated,
        unchanged = unchanged,
        failed = failed,
        total = #packs,
    }
end

return Downloader
