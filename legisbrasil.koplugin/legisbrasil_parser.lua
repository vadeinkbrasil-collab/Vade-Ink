local Parser = {}

local CP1252_EXTENDED = {
    [0x80] = "\226\130\172", -- €
    [0x82] = "\226\128\154", -- ‚
    [0x83] = "\198\146",     -- ƒ
    [0x84] = "\226\128\158", -- „
    [0x85] = "\226\128\166", -- …
    [0x86] = "\226\128\160", -- †
    [0x87] = "\226\128\161", -- ‡
    [0x88] = "\203\134",     -- ˆ
    [0x89] = "\226\128\176", -- ‰
    [0x8A] = "\197\160",     -- Š
    [0x8B] = "\226\128\185", -- ‹
    [0x8C] = "\197\146",     -- Œ
    [0x8E] = "\197\189",     -- Ž
    [0x91] = "\226\128\152", -- ‘
    [0x92] = "\226\128\153", -- ’
    [0x93] = "\226\128\156", -- “
    [0x94] = "\226\128\157", -- ”
    [0x95] = "\226\128\162", -- •
    [0x96] = "\226\128\147", -- –
    [0x97] = "\226\128\148", -- —
    [0x98] = "\203\156",     -- ˜
    [0x99] = "\226\132\162", -- ™
    [0x9A] = "\197\161",     -- š
    [0x9B] = "\226\128\186", -- ›
    [0x9C] = "\197\147",     -- œ
    [0x9E] = "\197\190",     -- ž
    [0x9F] = "\197\184",     -- Ÿ
}

local NAMED_ENTITIES = {
    nbsp = " ",
    amp = "&",
    lt = "<",
    gt = ">",
    quot = '"',
    apos = "'",
    ordm = "º",
    ordf = "ª",
    sect = "§",
    ndash = "–",
    mdash = "—",
    laquo = "«",
    raquo = "»",
    copy = "©",
    reg = "®",
    deg = "°",
    Aacute = "Á", aacute = "á",
    Agrave = "À", agrave = "à",
    Atilde = "Ã", atilde = "ã",
    Acirc = "Â", acirc = "â",
    Eacute = "É", eacute = "é",
    Ecirc = "Ê", ecirc = "ê",
    Iacute = "Í", iacute = "í",
    Oacute = "Ó", oacute = "ó",
    Ocirc = "Ô", ocirc = "ô",
    Otilde = "Õ", otilde = "õ",
    Uacute = "Ú", uacute = "ú",
    Uuml = "Ü", uuml = "ü",
    Ccedil = "Ç", ccedil = "ç",
}

local function encodeUtf8(cp)
    if cp < 0 or cp > 0x10FFFF then return "" end
    if cp < 0x80 then
        return string.char(cp)
    elseif cp < 0x800 then
        return string.char(192 + math.floor(cp / 64), 128 + (cp % 64))
    elseif cp < 0x10000 then
        return string.char(
            224 + math.floor(cp / 4096),
            128 + (math.floor(cp / 64) % 64),
            128 + (cp % 64)
        )
    else
        return string.char(
            240 + math.floor(cp / 262144),
            128 + (math.floor(cp / 4096) % 64),
            128 + (math.floor(cp / 64) % 64),
            128 + (cp % 64)
        )
    end
end

function Parser.isValidUtf8(str)
    if type(str) ~= "string" then return false end
    local i, len = 1, #str
    while i <= len do
        local b = str:byte(i)
        if b < 0x80 then
            i = i + 1
        elseif b >= 0xC2 and b <= 0xDF then
            local b2 = str:byte(i + 1)
            if not b2 or b2 < 0x80 or b2 > 0xBF then return false end
            i = i + 2
        elseif b >= 0xE0 and b <= 0xEF then
            local b2, b3 = str:byte(i + 1, i + 2)
            if not b2 or not b3 or b2 < 0x80 or b2 > 0xBF or b3 < 0x80 or b3 > 0xBF then
                return false
            end
            i = i + 3
        elseif b >= 0xF0 and b <= 0xF4 then
            local b2, b3, b4 = str:byte(i + 1, i + 3)
            if not b2 or not b3 or not b4
                or b2 < 0x80 or b2 > 0xBF
                or b3 < 0x80 or b3 > 0xBF
                or b4 < 0x80 or b4 > 0xBF then
                return false
            end
            i = i + 4
        else
            return false
        end
    end
    return true
end

function Parser.ensureUtf8(raw, content_type)
    if type(raw) ~= "string" or raw == "" then return "" end
    local ct = type(content_type) == "string" and content_type:lower() or ""
    if ct:find("utf%-8", 1) and Parser.isValidUtf8(raw) then
        return raw
    end
    if Parser.isValidUtf8(raw) and not ct:find("1252", 1, true) and not ct:find("8859", 1, true) then
        return raw
    end

    local out = {}
    local idx = 1
    local len = #raw
    while idx <= len do
        local b = raw:byte(idx)
        if b < 0x80 then
            out[#out + 1] = string.char(b)
        elseif b <= 0x9F then
            out[#out + 1] = CP1252_EXTENDED[b] or encodeUtf8(b)
        else
            out[#out + 1] = string.char(192 + math.floor(b / 64), 128 + (b % 64))
        end
        idx = idx + 1
    end
    return table.concat(out)
end

function Parser.decodeEntities(text)
    if type(text) ~= "string" then return "" end
    text = text:gsub("&#x([%da-fA-F]+);", function(hex)
        local cp = tonumber(hex, 16)
        return cp and encodeUtf8(cp) or ""
    end)
    text = text:gsub("&#(%d+);", function(dec)
        local cp = tonumber(dec, 10)
        return cp and encodeUtf8(cp) or ""
    end)
    text = text:gsub("&([A-Za-z]+);", function(name)
        return NAMED_ENTITIES[name] or ("&" .. name .. ";")
    end)
    return text
end

local function toPlainLower(text)
    local s = type(text) == "string" and text or ""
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

local function isHeading(block)
    local plain = toPlainLower(block)
    return plain:match("^livro%s") ~= nil
        or plain:match("^titulo%s") ~= nil
        or plain:match("^capitulo%s") ~= nil
        or plain:match("^secao%s") ~= nil
        or plain:match("^subsecao%s") ~= nil
end

local function isAdctHeading(block)
    local trimmed = block:gsub("^%s+", ""):gsub("%s+$", "")
    return toPlainLower(trimmed) == "ato das disposicoes constitucionais transitorias"
end

local function matchArticleStart(block)
    local digits, rest = block:match("^Art%.?%s*(%d[%d%.]*)(.*)$")
    if not digits then return nil end
    digits = digits:gsub("%.+$", "")

    -- Remove marcador ordinal (º, °, o)
    rest = rest:gsub("^\194\186", "") -- UTF-8 º
    rest = rest:gsub("^\194\176", "") -- UTF-8 °
    rest = rest:gsub("^o([^%a])", "%1")
    rest = rest:gsub("^o$", "")

    rest = rest:gsub("^\226\128\147", "-") -- travessão en-dash UTF-8
    -- Letra opcional após hífen/travessão sem espaço (ex.: -A, -B), seguida de separador ASCII/fim
    local letter = nil
    local maybe_letter, remainder = rest:match("^%-([A-Z][A-Z]?)([%s%.%-:;,%(/].*)$")
    if not maybe_letter then
        maybe_letter = rest:match("^%-([A-Z][A-Z]?)$")
        remainder = ""
    end
    if maybe_letter then
        letter = maybe_letter
        rest = remainder or ""
    end

    -- Remove pontuação separadora após o número do artigo
    while true do
        local next_rest = rest
            :gsub("^\194\186", "")
            :gsub("^\194\176", "")
            :gsub("^\226\128\147", "")
            :gsub("^\226\128\148", "")
            :gsub("^[%.%s%-:]+", "")
        if next_rest == rest then break end
        rest = next_rest
    end
    return digits, letter, rest
end

function Parser.parsePlanaltoHtml(raw_html, content_type)
    local html = Parser.ensureUtf8(raw_html, content_type)
    if html == "" then return {} end

    -- Normaliza nomes de tags HTML para minúsculas
    html = html:gsub("</?[A-Za-z][A-Za-z0-9]*", string.lower)

    -- Quebras de linha do código-fonte HTML equivalem a espaço
    html = html:gsub("[\r\n]+", " ")

    -- Remove blocos ignorados (scripts, estilos, texto riscado/revogado)
    for idx, tag in ipairs({ "script", "style", "strike", "del" }) do
        html = html:gsub("<" .. tag .. "%s[^>]*>.-</" .. tag .. "%s*>", " ")
        html = html:gsub("<" .. tag .. ">.-</" .. tag .. "%s*>", " ")
    end
    html = html:gsub("<s%s[^>]*>.-</s%s*>", " ")
    html = html:gsub("<s>.-</s%s*>", " ")

    -- Converte <br> em quebra de linha real
    html = html:gsub("<br%s*/?>", "\n")
    html = html:gsub("<br[^>]*>", "\n")

    -- Marca blocos HTML com sentinela \1
    local BLOCK_SEP = "\1"
    for idx, tag in ipairs({ "p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "tr", "blockquote" }) do
        html = html:gsub("</?" .. tag .. "%s[^>]*>", BLOCK_SEP)
        html = html:gsub("</?" .. tag .. ">", BLOCK_SEP)
    end

    -- Remove tags restantes e decodifica entidades HTML
    html = html:gsub("<[^>]+>", "")
    html = Parser.decodeEntities(html)

    local blocks = {}
    for raw_block in html:gmatch("[^\1]+") do
        local lines = {}
        for line in (raw_block .. "\n"):gmatch("([^\n]*)\n") do
            local cleaned = line:gsub("\194\160", " "):gsub("[ \t\v\f]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
            if cleaned ~= "" then
                lines[#lines + 1] = cleaned
            end
        end
        if #lines > 0 then
            blocks[#blocks + 1] = table.concat(lines, "\n")
        end
    end

    local articles = {}
    local seen_numbers = {}
    local current_article = nil
    local current_section = ""
    local in_adct = false

    for idx, block in ipairs(blocks) do
        if isAdctHeading(block) then
            if #articles > 0 or current_article ~= nil then
                in_adct = true
                current_section = "Ato das Disposições Constitucionais Transitórias"
            end
        elseif isHeading(block) then
            current_section = block:gsub("\n", " ")
        else
            local raw_digits, letter, body = matchArticleStart(block)
            if raw_digits then
                if current_article ~= nil then
                    articles[#articles + 1] = current_article
                end

                local clean_digits = raw_digits:gsub("%.", "")
                local base_number = letter and (clean_digits .. "-" .. letter) or clean_digits
                local number = in_adct and (base_number .. "-ADCT") or base_number

                if base_number == "1" and not in_adct and #articles >= 1 and #articles <= 3 then
                    local all_digits = true
                    for p_idx, pre_art in ipairs(articles) do
                        if not tostring(pre_art.number):match("^%d+$") then
                            all_digits = false
                            break
                        end
                    end
                    if all_digits then
                        for p_idx, pre_art in ipairs(articles) do
                            local old_num = tostring(pre_art.number)
                            seen_numbers[old_num] = nil
                            local new_num = "DECRETO-" .. old_num
                            pre_art.number = new_num
                            pre_art.label = "Decreto — " .. tostring(pre_art.label)
                            seen_numbers[new_num] = true
                        end
                    end
                end

                if seen_numbers[number] then
                    local suffix_idx = 2
                    while seen_numbers[number .. "-" .. tostring(suffix_idx)] do
                        suffix_idx = suffix_idx + 1
                    end
                    number = number .. "-" .. tostring(suffix_idx)
                end
                seen_numbers[number] = true

                local num_val = tonumber(clean_digits)
                local ordinal = (num_val and num_val <= 9) and "º" or ""
                local letter_label = letter and ("-" .. letter) or ""
                local adct_prefix = in_adct and "ADCT — " or ""
                local label = adct_prefix .. "Art. " .. raw_digits .. ordinal .. letter_label

                current_article = {
                    number = number,
                    label = label,
                    section = current_section,
                    text = body,
                }
            elseif current_article ~= nil then
                local plain_block = toPlainLower(block)
                if not plain_block:match("^este texto nao substitui") then
                    if current_article.text ~= "" then
                        current_article.text = current_article.text .. "\n\n" .. block
                    else
                        current_article.text = block
                    end
                end
            end
        end
    end

    if current_article ~= nil then
        articles[#articles + 1] = current_article
    end

    for idx, art in ipairs(articles) do
        local trimmed = (art.text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed == "" then
            trimmed = art.label
        end
        art.text = trimmed
    end

    return articles
end

return Parser
