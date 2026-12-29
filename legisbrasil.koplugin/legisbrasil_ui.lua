local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local CheckButton = require("ui/widget/checkbutton")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local LineWidget = require("ui/widget/linewidget")
local Menu = require("ui/widget/menu")
local ScrollTextWidget = require("ui/widget/scrolltextwidget")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextViewer = require("ui/widget/textviewer")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Downloader = require("legisbrasil_downloader")
local Storage = require("legisbrasil_storage")
local Widgets = require("legisbrasil_widgets")

local asText = Storage.asText
local Screen = Device.screen
local pxW = Widgets.pxW
local pxH = Widgets.pxH

local NORM_BADGES = {
    ["br:cf:1988"] = "CF / 88",
    ["br:clt:1943"] = "CLT",
    ["br:cc:2002"] = "CÓD. CIVIL",
    ["br:cpc:2015"] = "CPC / 15",
    ["br:cp:1940"] = "CÓD. PENAL",
    ["br:cpp:1941"] = "CPP",
    ["br:cdc:1990"] = "CDC",
    ["br:ctb:1997"] = "CTB",
}

local GRID_ORDER = {
    "br:cf:1988", "br:clt:1943",
    "br:cc:2002", "br:cpc:2015",
    "br:cp:1940", "br:cpp:1941",
    "br:cdc:1990", "br:ctb:1997",
}

local function normShortName(norm)
    return asText(norm.short_title ~= nil and norm.short_title or norm.title, _("Legislação"))
end

local function normGridCode(norm)
    local id = asText(norm.id)
    return NORM_BADGES[id] or normShortName(norm):upper()
end

local function statusBadge(norm)
    if norm._origin == "bundled_demo" then
        return _("Amostra · ") .. tostring(norm._article_count) .. " " .. _("art.")
    elseif norm._status == "update_available" then
        return _("Atualização · ") .. tostring(norm._article_count) .. " " .. _("art.")
    elseif norm._status == "installed" then
        return _("Instalada · ") .. tostring(norm._article_count) .. " " .. _("art.")
    end
    return _("Não instalada")
end

local function originLabel(origin)
    if origin == "wifi_library" then
        return _("Baixada no Kindle (Wi-Fi)")
    elseif origin == "local_library" or origin == "usb_library" then
        return _("Biblioteca local")
    elseif origin == "bundled_demo" then
        return _("Amostra inicial")
    end
    return _("Não baixada")
end

local function statusTextPt(effective_status)
    local st = asText(effective_status, "unknown")
    if st == "in_force" then return _("Vigente") end
    if st == "partially_in_force" then return _("Parcialmente vigente") end
    if st == "revoked" then return _("Revogada") end
    if st == "expired" then return _("Expirada") end
    return _("Vigência não verificada")
end

-- TELA 1: INÍCIO & BIBLIOTECA (1072 × 1448)
local HomeScreen = Widgets.FullScreenBase:extend{
    name = "legisbrasil_home_screen",
}

function HomeScreen:buildLayout()
    local screen_w = Screen:getWidth()
    local screen_h = Screen:getHeight()
    local margin = pxW(24)
    local content_w = screen_w - (margin * 2)
    local gap = pxW(16)
    local gap_v = pxH(16)
    local half_w = math.floor((content_w - gap) / 2)
    local border_std = pxW(2)
    local header_h = pxH(110)

    local storage = self.storage
    local ui = self.ui_ctrl
    local installed_count, article_count, catalog_count = storage:getStats()

    local header = Widgets.makeHeaderBar{
        width = screen_w,
        height = header_h,
        align = "left",
        logo_file = storage.plugin_path .. "/assets/vadeink_logo.png",
        logo_width = pxW(300),
        logo_height = pxH(86),
        title = string.format(_("v%s"), Storage.VERSION),
        title_size = 18,
        subtitle = string.format(
            _("%d/%d Normas · %d Artigos"),
            installed_count,
            catalog_count,
            article_count
        ),
        subtitle_size = 15,
        close_callback = function()
            ui:requestExit(function()
                self:onClose()
            end)
        end,
    }

    -- Botão Consulta Rápida (1024 × 110, fundo preto, texto 22pt Bold)
    local quick_norm, quick_art_num = ui:getQuickAccessTarget()
    local quick_label
    if quick_norm then
        local code = normGridCode(quick_norm)
        if quick_art_num and quick_art_num ~= "" then
            quick_label = string.format(_("⚡ CONSULTA RÁPIDA: %s (Art. %s)"), code, quick_art_num)
        else
            quick_label = string.format(_("⚡ CONSULTA RÁPIDA: %s"), code)
        end
    else
        quick_label = _("⚡ BAIXAR PRIMEIRA LEI (WI-FI)")
    end

    local quick_btn = Widgets.makeInvertedButton{
        text = quick_label,
        width = content_w,
        height = pxH(110),
        font_size = 21,
        bold = true,
        callback = function()
            if quick_norm and quick_art_num and quick_art_num ~= "" then
                local art = storage:findArticle(quick_norm, quick_art_num)
                if art then
                    ui:openReader(quick_norm, art, _("< Início"))
                    return
                end
            end
            if quick_norm then
                ui:openNormOrDownload(quick_norm)
            else
                ui:openManageMenu()
            end
        end,
    }

    -- Linha: Buscar + Favoritos (504 × 96 cada, 16px de vão)
    local action_h = pxH(96)
    local search_btn = Widgets.makeOutlineButton{
        text = _("Buscar Texto"),
        width = half_w,
        height = action_h,
        bordersize = border_std,
        font_size = 18,
        bold = true,
        callback = function()
            ui:showSearch()
        end,
    }
    local fav_btn = Widgets.makeOutlineButton{
        text = string.format(_("★ Favoritos (%d)"), #storage.favorites),
        width = half_w,
        height = action_h,
        bordersize = border_std,
        font_size = 18,
        bold = true,
        callback = function()
            ui:openFavoritesMenu()
        end,
    }
    local quick_row = HorizontalGroup:new{
        align = "center",
        search_btn,
        HorizontalSpan:new{ width = gap },
        fav_btn,
    }

    -- Divisor "Minha Biblioteca" (1024 × 44, texto 16pt centralizado com linha 2px)
    local banner = Widgets.makeSectionBanner(
        _("MINHA BIBLIOTECA (TOQUE PARA ABRIR)"),
        content_w,
        pxH(44),
        16
    )

    -- Grade de Leis: 4 linhas × 2 colunas (504 × 160 cada, 16px de vão)
    local grid_w = half_w
    local grid_h = pxH(160)
    local grid_group = VerticalGroup:new{ align = "center" }
    local used_ids = {}

    for row_start = 1, #GRID_ORDER, 2 do
        local row = HorizontalGroup:new{ align = "center" }
        for offset = 0, 1 do
            local nid = GRID_ORDER[row_start + offset]
            used_ids[nid] = true
            local norm = storage:findNormById(nid)
            local label
            if norm then
                local code = normGridCode(norm)
                if norm._article_count > 0 then
                    if (norm._study_count or 0) > 0 then
                        label = string.format(_("%s\n%d art. · %d est."), code, norm._article_count, norm._study_count)
                    else
                        label = string.format(_("%s\n%d art."), code, norm._article_count)
                    end
                else
                    label = code .. "\n(" .. _("baixar") .. ")"
                end
            else
                label = nid
            end
            table.insert(row, Widgets.makeOutlineButton{
                text = label,
                width = grid_w,
                height = grid_h,
                bordersize = border_std,
                font_size = 18,
                bold = true,
                callback = function()
                    if norm then
                        ui:openNormOrDownload(norm)
                    end
                end,
            })
            if offset == 0 then
                table.insert(row, HorizontalSpan:new{ width = gap })
            end
        end
        table.insert(grid_group, row)
        if row_start + 2 <= #GRID_ORDER then
            table.insert(grid_group, VerticalSpan:new{ width = gap_v })
        end
    end

    -- Se houver normas extras além das 8 principais, mostra botão compacto abaixo da grade
    local extra_count = 0
    for idx, norm in ipairs(storage.catalog.norms or {}) do
        if not used_ids[asText(norm.id)] and norm._article_count > 0 then
            extra_count = extra_count + 1
        end
    end
    if extra_count > 0 then
        table.insert(grid_group, VerticalSpan:new{ width = gap_v })
        table.insert(grid_group, Widgets.makeOutlineButton{
            text = string.format(_("Outras normas instaladas (%d)"), extra_count),
            width = content_w,
            height = pxH(68),
            bordersize = border_std,
            font_size = 17,
            bold = true,
            callback = function()
                ui:openLibraryMenu()
            end,
        })
    end

    -- Rodapé: Wi-Fi + Ajustes (504 × 96 cada, margem inferior 24px)
    local footer_h = pxH(96)
    local footer_bottom_pad = pxH(24)
    local wifi_btn = Widgets.makeOutlineButton{
        text = _("↻ Atualizar Wi-Fi"),
        width = half_w,
        height = footer_h,
        bordersize = border_std,
        font_size = 18,
        bold = true,
        callback = function()
            ui:openManageMenu()
        end,
    }
    local settings_btn = Widgets.makeOutlineButton{
        text = _("⚙ Ajustes"),
        width = half_w,
        height = footer_h,
        bordersize = border_std,
        font_size = 18,
        bold = true,
        callback = function()
            ui:openSettingsMenu()
        end,
    }
    local footer_row = HorizontalGroup:new{
        align = "center",
        wifi_btn,
        HorizontalSpan:new{ width = gap },
        settings_btn,
    }

    local top_block = VerticalGroup:new{ align = "center" }
    table.insert(top_block, header)
    table.insert(top_block, VerticalSpan:new{ width = pxH(20) })
    table.insert(top_block, quick_btn)
    table.insert(top_block, VerticalSpan:new{ width = gap_v })
    table.insert(top_block, quick_row)
    table.insert(top_block, VerticalSpan:new{ width = pxH(20) })
    table.insert(top_block, banner)
    table.insert(top_block, VerticalSpan:new{ width = gap_v })
    table.insert(top_block, grid_group)

    local used_h = top_block:getSize().h + footer_h + footer_bottom_pad
    local middle_gap = math.max(pxH(24), screen_h - used_h)

    local root = VerticalGroup:new{ align = "center" }
    table.insert(root, top_block)
    table.insert(root, VerticalSpan:new{ width = middle_gap })
    table.insert(root, footer_row)
    table.insert(root, VerticalSpan:new{ width = footer_bottom_pad })

    self[1] = FrameContainer:new{
        width = screen_w,
        height = screen_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        root,
    }
end

-- TELA 2: TECLADO DE ARTIGOS (1072 × 1448)
local KeypadScreen = Widgets.FullScreenBase:extend{
    name = "legisbrasil_keypad_screen",
}

function KeypadScreen:appendDigit(digit)
    if #self.digits < 4 then
        self.digits = self.digits .. digit
        self:redraw()
    end
end

function KeypadScreen:backspace()
    if #self.digits > 0 then
        self.digits = self.digits:sub(1, -2)
        self:redraw()
    end
end

function KeypadScreen:clearDigits()
    if self.digits ~= "" then
        self.digits = ""
        self:redraw()
    end
end

function KeypadScreen:buildLayout()
    local screen_w = Screen:getWidth()
    local screen_h = Screen:getHeight()
    local margin = pxW(24)
    local content_w = screen_w - (margin * 2)
    local gap = pxW(16)
    local gap_v = pxH(16)
    local border_highlight = pxW(3)
    local border_std = pxW(2)
    local norm = self.norm
    local digits = self.digits or ""
    local ui = self.ui_ctrl

    local header = Widgets.makeHeaderBar{
        width = screen_w,
        height = pxH(110),
        left_text = _("< Voltar"),
        left_callback = function()
            self:onClose()
        end,
        title = normGridCode(norm) .. " · " .. normShortName(norm),
        title_size = 20,
        subtitle = tostring(norm._article_count or 0) .. " " .. _("artigos offline"),
        subtitle_size = 15,
        close_callback = function()
            ui:requestExit(function()
                self:onClose()
                ui:closeHome()
            end)
        end,
    }

    local exact, prefix = nil, {}
    if digits ~= "" then
        exact, prefix = self.storage:getArticleMatches(norm, digits)
    end

    -- Caixa do Visor travada em 1024 × 180, borda 3px
    local visor_w = content_w
    local visor_h = pxH(180)
    local visor_inner_w = visor_w - (border_highlight * 2)
    local visor_inner_h = visor_h - (border_highlight * 2)
    local visor_pad_l = pxW(20)
    local visor_pad_r = pxW(14)
    local cta_w = pxW(290)
    local cta_h = pxH(140)
    local left_w = math.max(200, visor_inner_w - visor_pad_l - visor_pad_r - gap - cta_w)

    local big_num = digits == "" and _("Art. _") or ("Art. " .. digits .. "_")
    local preview_str
    if digits == "" then
        preview_str = _("Digite o número do artigo no teclado abaixo.")
    elseif exact then
        preview_str = _("Prévia: ") .. Storage.shortText(exact.text, 42)
    elseif #prefix > 0 then
        preview_str = _("Mais próximo: ") .. Storage.shortText(asText(prefix[1].label) .. " — " .. asText(prefix[1].text), 40)
    else
        preview_str = _("Nenhum artigo iniciado por esse número neste acervo.")
    end

    local num_box = CenterContainer:new{
        dimen = Geom:new{ w = left_w, h = pxH(95) },
        TextBoxWidget:new{
            text = big_num,
            face = Font:getFace("tfont", 44),
            width = left_w,
            alignment = "left",
            fgcolor = Blitbuffer.COLOR_BLACK,
            bgcolor = Blitbuffer.COLOR_WHITE,
        },
    }
    local preview_box = CenterContainer:new{
        dimen = Geom:new{ w = left_w, h = pxH(55) },
        TextBoxWidget:new{
            text = preview_str,
            face = Font:getFace("cfont", 16),
            width = left_w,
            alignment = "left",
            fgcolor = Blitbuffer.COLOR_BLACK,
            bgcolor = Blitbuffer.COLOR_WHITE,
        },
    }
    local left_col = VerticalGroup:new{
        align = "left",
        num_box,
        preview_box,
    }

    local right_cta
    if exact then
        right_cta = Widgets.makeInvertedButton{
            text = _("ABRIR\nART. ") .. Storage.getArticleNumber(exact),
            width = cta_w,
            height = cta_h,
            font_size = 21,
            bold = true,
            callback = function()
                ui:openReader(norm, exact, _("< Teclado"))
            end,
        }
    else
        right_cta = HorizontalSpan:new{ width = cta_w }
    end

    local visor_row = HorizontalGroup:new{
        align = "center",
        HorizontalSpan:new{ width = visor_pad_l },
        left_col,
        HorizontalSpan:new{ width = gap },
        right_cta,
        HorizontalSpan:new{ width = visor_pad_r },
    }

    local display_card = FrameContainer:new{
        width = visor_w,
        height = visor_h,
        radius = pxW(12),
        bordersize = border_highlight,
        color = Blitbuffer.COLOR_BLACK,
        background = Blitbuffer.COLOR_WHITE,
        padding = 0,
        margin = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = visor_inner_w, h = visor_inner_h },
            visor_row,
        },
    }

    -- Barra de Sugestões travada em 1024 × 76:
    -- Antes da digitação exibe apenas atalhos de navegação da lei (Sumário / Estudo / Buscar), sem listar artigos.
    local sug_h = pxH(76)
    local sug_w = math.floor((content_w - (gap * 3)) / 4)
    local sug_row = HorizontalGroup:new{ align = "center" }
    local has_suggestions = false

    if digits ~= "" then
        local others = {}
        for idx, article in ipairs(prefix) do
            if article ~= exact then
                table.insert(others, article)
            end
        end

        if #others > 0 then
            has_suggestions = true
            local max_direct = (#others > 4) and 3 or #others
            for idx = 1, max_direct do
                local art_item = others[idx]
                local art_num = Storage.getArticleNumber(art_item)
                table.insert(sug_row, Widgets.makeOutlineButton{
                    text = "Art. " .. art_num,
                    width = sug_w,
                    height = sug_h,
                    bordersize = border_std,
                    font_size = 17,
                    bold = true,
                    callback = function()
                        ui:openReader(norm, art_item, _("< Teclado"))
                    end,
                })
                if idx < 4 then
                    table.insert(sug_row, HorizontalSpan:new{ width = gap })
                end
            end

            if #others > 4 then
                table.insert(sug_row, Widgets.makeOutlineButton{
                    text = string.format(_("+%d outros >"), #others - 3),
                    width = sug_w,
                    height = sug_h,
                    bordersize = border_std,
                    font_size = 16,
                    bold = true,
                    callback = function()
                        ui:openArticlePrefixList(norm, digits, others)
                    end,
                })
            end
        end
    else
        has_suggestions = true
        local nav_w = math.floor((content_w - pxW(34)) / 3)
        local nav_gap = math.floor((content_w - (nav_w * 3)) / 2)
        local study_count = tonumber(norm._study_count) or 0
        table.insert(sug_row, Widgets.makeOutlineButton{
            text = _("Sumário"),
            width = nav_w,
            height = sug_h,
            bordersize = border_std,
            font_size = 17,
            bold = true,
            callback = function()
                ui:openSectionsMenu(norm)
            end,
        })
        table.insert(sug_row, HorizontalSpan:new{ width = nav_gap })
        table.insert(sug_row, Widgets.makeOutlineButton{
            text = string.format(_("Estudo (%d)"), study_count),
            width = nav_w,
            height = sug_h,
            bordersize = border_std,
            font_size = 17,
            bold = true,
            enabled = study_count > 0,
            callback = function()
                ui:openStudyArticlesMenu(norm)
            end,
        })
        table.insert(sug_row, HorizontalSpan:new{ width = nav_gap })
        table.insert(sug_row, Widgets.makeOutlineButton{
            text = _("Buscar na lei"),
            width = nav_w,
            height = sug_h,
            bordersize = border_std,
            font_size = 17,
            bold = true,
            callback = function()
                ui:showSearch(norm)
            end,
        })
    end

    local suggestion_slot
    if has_suggestions then
        suggestion_slot = FrameContainer:new{
            width = content_w,
            height = sug_h,
            bordersize = 0,
            padding = 0,
            margin = 0,
            background = Blitbuffer.COLOR_WHITE,
            sug_row,
        }
    else
        suggestion_slot = VerticalSpan:new{ width = sug_h }
    end

    -- Teclado Numérico: 4 linhas × 3 colunas (330 × 195 cada, 17px vão horizontal, 16px vertical)
    local key_w = math.floor((content_w - pxW(34)) / 3)
    local key_gap_x = math.floor((content_w - (key_w * 3)) / 2)
    local key_h = pxH(195)

    local keypad_spec = {
        {
            { text = "1", size = 44, cb = function() self:appendDigit("1") end },
            { text = "2", size = 44, cb = function() self:appendDigit("2") end },
            { text = "3", size = 44, cb = function() self:appendDigit("3") end },
        },
        {
            { text = "4", size = 44, cb = function() self:appendDigit("4") end },
            { text = "5", size = 44, cb = function() self:appendDigit("5") end },
            { text = "6", size = 44, cb = function() self:appendDigit("6") end },
        },
        {
            { text = "7", size = 44, cb = function() self:appendDigit("7") end },
            { text = "8", size = 44, cb = function() self:appendDigit("8") end },
            { text = "9", size = 44, cb = function() self:appendDigit("9") end },
        },
        {
            { text = _("LIMPAR"), size = 20, cb = function() self:clearDigits() end },
            { text = "0", size = 44, cb = function() self:appendDigit("0") end },
            { text = _("⌫ APAGAR"), size = 20, cb = function() self:backspace() end },
        },
    }

    local keypad_group = VerticalGroup:new{ align = "center" }
    for r_idx, row_spec in ipairs(keypad_spec) do
        local row_group = HorizontalGroup:new{ align = "center" }
        for c_idx, key in ipairs(row_spec) do
            table.insert(row_group, Widgets.makeOutlineButton{
                text = key.text,
                width = key_w,
                height = key_h,
                bordersize = border_std,
                font_size = key.size,
                bold = true,
                callback = key.cb,
            })
            if c_idx < 3 then
                table.insert(row_group, HorizontalSpan:new{ width = key_gap_x })
            end
        end
        table.insert(keypad_group, row_group)
        if r_idx < 4 then
            table.insert(keypad_group, VerticalSpan:new{ width = gap_v })
        end
    end

    local top_part = VerticalGroup:new{ align = "center" }
    table.insert(top_part, header)
    table.insert(top_part, VerticalSpan:new{ width = gap_v })
    table.insert(top_part, display_card)
    table.insert(top_part, VerticalSpan:new{ width = gap_v })
    table.insert(top_part, suggestion_slot)

    local bottom_pad = pxH(24)
    local used_h = top_part:getSize().h + keypad_group:getSize().h + bottom_pad
    local middle_gap = math.max(gap_v, screen_h - used_h)

    local root = VerticalGroup:new{ align = "center" }
    table.insert(root, top_part)
    table.insert(root, VerticalSpan:new{ width = middle_gap })
    table.insert(root, keypad_group)
    table.insert(root, VerticalSpan:new{ width = bottom_pad })

    self[1] = FrameContainer:new{
        width = screen_w,
        height = screen_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        root,
    }
end

-- TELA 3: LEITOR & ESTUDO (1072 × 1448)
local ReaderScreen = Widgets.FullScreenBase:extend{
    name = "legisbrasil_reader_screen",
}

function ReaderScreen:buildLayout()
    local screen_w = Screen:getWidth()
    local screen_h = Screen:getHeight()
    local margin = pxW(24)
    local content_w = screen_w - (margin * 2)
    local border_std = pxW(2)
    local norm = self.norm
    local article = self.article
    local storage = self.storage
    local ui = self.ui_ctrl

    storage:addHistory(norm, article)

    local number = Storage.getArticleNumber(article)
    local is_fav = storage:isFavorite(norm.id, number)
    local has_edu = Storage.hasEducation(article)

    local found_article, art_idx = storage:findArticle(norm, number)
    local articles = type(norm.articles) == "table" and norm.articles or {}
    local prev_art = (art_idx and art_idx > 1) and articles[art_idx - 1] or nil
    local next_art = (art_idx and art_idx < #articles) and articles[art_idx + 1] or nil

    local header = Widgets.makeHeaderBar{
        width = screen_w,
        height = pxH(110),
        left_text = self.back_label or _("< Voltar"),
        left_callback = function()
            self:onClose()
        end,
        title = normGridCode(norm) .. " • Art. " .. number,
        title_size = 21,
        extra_right_text = is_fav and "★" or "☆",
        extra_right_callback = function()
            storage:toggleFavorite(norm, article)
            self:redraw()
        end,
        close_callback = function()
            ui:requestExit(function()
                self:onClose()
                ui:closeKeypadIfOpen()
                ui:closeHome()
            end)
        end,
    }

    local section = asText(article.section)
    local breadcrumb_text
    if section ~= "" then
        breadcrumb_text = Storage.shortText(section, 30) .. " • " .. statusTextPt(norm.effective_status)
    else
        breadcrumb_text = Storage.shortText(asText(norm.title, normShortName(norm)), 30) .. " • " .. statusTextPt(norm.effective_status)
    end
    local tool_h = pxH(54)
    local tool_gap = pxW(8)
    local font_btn_w = pxW(72)
    local note_btn_w = pxW(140)
    local banner_w = math.max(200, content_w - (font_btn_w * 2) - note_btn_w - (tool_gap * 3))
    local note_text = storage:getNote(norm.id, number)
    local has_note = note_text ~= ""

    local breadcrumb = HorizontalGroup:new{
        align = "center",
        Widgets.makeOutlineButton{
            text = "A-",
            width = font_btn_w,
            height = tool_h,
            bordersize = border_std,
            font_size = 15,
            bold = true,
            enabled = (storage.reader_font_size or 23) > 17,
            callback = function()
                storage:adjustReaderFontSize(-2)
                self:redraw()
            end,
        },
        HorizontalSpan:new{ width = tool_gap },
        Widgets.makeOutlineButton{
            text = "A+",
            width = font_btn_w,
            height = tool_h,
            bordersize = border_std,
            font_size = 15,
            bold = true,
            enabled = (storage.reader_font_size or 23) < 31,
            callback = function()
                storage:adjustReaderFontSize(2)
                self:redraw()
            end,
        },
        HorizontalSpan:new{ width = tool_gap },
        Widgets.makeSectionBanner(breadcrumb_text, banner_w, tool_h, 14),
        HorizontalSpan:new{ width = tool_gap },
        Widgets.makeCardButton{
            text = has_note and _("Nota ★") or _("Nota"),
            width = note_btn_w,
            height = tool_h,
            bordersize = border_std,
            font_size = 15,
            bold = true,
            inverted = has_note,
            callback = function()
                ui:promptArticleNote(norm, article, function()
                    self:redraw()
                end)
            end,
        },
    }

    local source = type(norm.source) == "table" and norm.source or {}
    local body_parts = {
        asText(article.label, "Art. " .. number),
        "",
        asText(article.text, _("Texto não disponível no acervo local.")),
    }
    if has_note then
        table.insert(body_parts, "")
        table.insert(body_parts, "———")
        table.insert(body_parts, _("MINHA ANOTAÇÃO:"))
        table.insert(body_parts, note_text)
    end
    table.insert(body_parts, "")
    table.insert(body_parts, "———")
    table.insert(body_parts, _("Fonte oficial: ") .. asText(source.publisher, _("Portal oficial")))
    if asText(source.url) ~= "" then
        table.insert(body_parts, asText(source.url))
    end
    if asText(norm.collected_at) ~= "" then
        table.insert(body_parts, _("Coletado em: ") .. asText(norm.collected_at))
    end

    -- Barra Fixa Inferior: 3 botões de 330 × 115 com 17px de vão
    local btn_w = math.floor((content_w - pxW(34)) / 3)
    local btn_gap = math.floor((content_w - (btn_w * 3)) / 2)
    local btn_h = pxH(115)

    local prev_btn = Widgets.makeOutlineButton{
        text = _("◀ ANTERIOR"),
        width = btn_w,
        height = btn_h,
        bordersize = border_std,
        font_size = 17,
        bold = true,
        enabled = prev_art ~= nil,
        callback = function()
            if prev_art then
                self.article = prev_art
                self:redraw()
            end
        end,
    }
    local edu_btn
    if has_edu then
        edu_btn = Widgets.makeInvertedButton{
            text = _("EXPLICAÇÃO\n& ESTUDO"),
            width = btn_w,
            height = btn_h,
            font_size = 16,
            bold = true,
            callback = function()
                ui:openStudy(norm, article, self)
            end,
        }
    else
        edu_btn = Widgets.makeOutlineButton{
            text = _("ESTUDO\n(INDISPONÍVEL NESTE ART.)"),
            width = btn_w,
            height = btn_h,
            bordersize = border_std,
            font_size = 14,
            bold = true,
            enabled = false,
            callback = function() end,
        }
    end
    local next_btn = Widgets.makeOutlineButton{
        text = _("PRÓXIMO ▶"),
        width = btn_w,
        height = btn_h,
        bordersize = border_std,
        font_size = 17,
        bold = true,
        enabled = next_art ~= nil,
        callback = function()
            if next_art then
                self.article = next_art
                self:redraw()
            end
        end,
    }

    local bottom_line = LineWidget:new{
        dimen = Geom:new{ w = screen_w, h = border_std },
        background = Blitbuffer.COLOR_LIGHT_GRAY,
    }
    local bottom_row = HorizontalGroup:new{
        align = "center",
        prev_btn,
        HorizontalSpan:new{ width = btn_gap },
        edu_btn,
        HorizontalSpan:new{ width = btn_gap },
        next_btn,
    }

    local pad_v = pxH(12)
    local gap_footer = pxH(14)
    local bottom_pad = pxH(24)
    local top_h = header:getSize().h + pxH(10) + breadcrumb:getSize().h + pad_v * 2
    local bot_h = bottom_line:getSize().h + gap_footer + btn_h + bottom_pad
    local scroll_h = math.max(200, screen_h - top_h - bot_h)

    local scroll_text = ScrollTextWidget:new{
        text = table.concat(body_parts, "\n"),
        face = Font:getFace("cfont", storage.reader_font_size or 23),
        width = content_w,
        height = scroll_h,
        dialog = self,
        alignment = "left",
    }

    local root = VerticalGroup:new{ align = "center" }
    table.insert(root, header)
    table.insert(root, VerticalSpan:new{ width = pxH(10) })
    table.insert(root, breadcrumb)
    table.insert(root, VerticalSpan:new{ width = pad_v })
    table.insert(root, scroll_text)
    table.insert(root, VerticalSpan:new{ width = pad_v })
    table.insert(root, bottom_line)
    table.insert(root, VerticalSpan:new{ width = gap_footer })
    table.insert(root, bottom_row)
    table.insert(root, VerticalSpan:new{ width = bottom_pad })

    self[1] = FrameContainer:new{
        width = screen_w,
        height = screen_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        root,
    }
end

-- TELA 4: MODO EXPLICAÇÃO & ESTUDO (1072 × 1448)
local StudyScreen = Widgets.FullScreenBase:extend{
    name = "legisbrasil_study_screen",
}

local function formatExplanationDetails(edu)
    local lines = {}
    if type(edu.points) == "table" and #edu.points > 0 then
        for idx, pt in ipairs(edu.points) do
            if type(pt) == "table" then
                local pt_title = asText(pt.title, _("TÓPICO"))
                local pt_text = asText(pt.text)
                if pt_text ~= "" then
                    table.insert(lines, "• " .. pt_title:upper())
                    table.insert(lines, pt_text)
                    table.insert(lines, "")
                end
            elseif type(pt) == "string" and pt ~= "" then
                table.insert(lines, "• " .. pt)
                table.insert(lines, "")
            end
        end
    else
        if asText(edu.general_rule) ~= "" then
            table.insert(lines, "• " .. _("REGRA GERAL"))
            table.insert(lines, asText(edu.general_rule))
            table.insert(lines, "")
        end
        if asText(edu.exceptions) ~= "" then
            table.insert(lines, "• " .. _("EXCEÇÕES / REQUISITOS"))
            table.insert(lines, asText(edu.exceptions))
            table.insert(lines, "")
        end
        if asText(edu.pitfalls) ~= "" then
            table.insert(lines, "• " .. _("PEGADINHA DE PROVA"))
            table.insert(lines, asText(edu.pitfalls))
            table.insert(lines, "")
        end
    end

    if #lines == 0 and asText(edu.explanation) ~= "" then
        table.insert(lines, asText(edu.explanation))
    end
    if #lines == 0 then
        table.insert(lines, _("Nenhuma explicação detalhada cadastrada para este artigo."))
    end
    return table.concat(lines, "\n")
end

local function formatExamplesText(edu)
    local examples = type(edu.examples) == "table" and edu.examples or {}
    if #examples == 0 then
        return _("Nenhum exemplo prático cadastrado para este artigo ainda.")
    end
    local lines = {}
    for idx, ex in ipairs(examples) do
        if type(ex) == "table" then
            local header = asText(ex.title, string.format(_("CASO PRÁTICO %d"), idx))
            table.insert(lines, "• " .. header:upper())
            if asText(ex.scenario) ~= "" then
                table.insert(lines, _("Cenário: ") .. asText(ex.scenario))
            end
            if asText(ex.application) ~= "" then
                table.insert(lines, _("Aplicação: ") .. asText(ex.application))
            end
            table.insert(lines, "")
        else
            table.insert(lines, string.format("• %s %d", _("EXEMPLO"), idx))
            table.insert(lines, asText(ex))
            table.insert(lines, "")
        end
    end
    return table.concat(lines, "\n")
end

function StudyScreen:buildLayout()
    local screen_w = Screen:getWidth()
    local screen_h = Screen:getHeight()
    local margin = pxW(24)
    local content_w = screen_w - (margin * 2)
    local gap = pxW(16)
    local gap_v = pxH(16)
    local border_std = pxW(2)
    local border_hi = pxW(3)
    local norm = self.norm
    local article = self.article
    local storage = self.storage
    local ui = self.ui_ctrl

    self.active_tab = self.active_tab or "explanation"
    self.quiz_index = self.quiz_index or 1
    if self.revealed == nil then self.revealed = false end

    local number = Storage.getArticleNumber(article)
    local is_fav = storage:isFavorite(norm.id, number)
    local edu = Storage.getEducation(article) or {}
    local study_font = math.max(16, (storage.reader_font_size or 23) - 2)
    local summary_font = math.max(15, study_font - 2)

    local found_art, art_idx = storage:findArticle(norm, number)
    local articles = type(norm.articles) == "table" and norm.articles or {}
    local study_articles = storage:getStudyArticles(norm)
    local study_idx = nil
    for s_idx, s_art in ipairs(study_articles) do
        if Storage.getArticleNumber(s_art) == number then
            study_idx = s_idx
            break
        end
    end

    local use_study_nav = (#study_articles > 0 and study_idx ~= nil)
    local prev_art, next_art
    if use_study_nav then
        prev_art = (study_idx > 1) and study_articles[study_idx - 1] or nil
        next_art = (study_idx < #study_articles) and study_articles[study_idx + 1] or nil
    else
        prev_art = (art_idx and art_idx > 1) and articles[art_idx - 1] or nil
        next_art = (art_idx and art_idx < #articles) and articles[art_idx + 1] or nil
    end

    local header_title = _("Estudo • ") .. normGridCode(norm) .. " Art. " .. number
    if use_study_nav then
        header_title = header_title .. string.format(" (%d/%d)", study_idx, #study_articles)
    end

    -- 1. Cabeçalho (1072 × 110)
    local header = Widgets.makeHeaderBar{
        width = screen_w,
        height = pxH(110),
        left_text = _("< Artigo"),
        left_callback = function()
            self:onClose()
        end,
        title = header_title,
        title_size = 20,
        extra_right_text = is_fav and "★" or "☆",
        extra_right_callback = function()
            storage:toggleFavorite(norm, article)
            self:redraw()
        end,
        close_callback = function()
            ui:requestExit(function()
                self:onClose()
                if self.reader_ref then
                    UIManager:close(self.reader_ref)
                end
                ui:closeKeypadIfOpen()
                ui:closeHome()
            end)
        end,
    }

    -- 2. Barra de 3 Abas (330 × 90 cada, 17px de vão)
    local tab_w = math.floor((content_w - pxW(34)) / 3)
    local tab_gap = math.floor((content_w - (tab_w * 3)) / 2)
    local tab_h = pxH(90)

    local function makeTabBtn(label, key)
        local is_active = self.active_tab == key
        return Widgets.makeCardButton{
            text = label,
            width = tab_w,
            height = tab_h,
            bordersize = border_std,
            font_size = 16,
            bold = true,
            inverted = is_active,
            callback = function()
                if self.active_tab ~= key then
                    self.active_tab = key
                    self:redraw()
                end
            end,
        }
    end

    local tabs_row = HorizontalGroup:new{
        align = "center",
        makeTabBtn(_("1. EXPLICAÇÃO"), "explanation"),
        HorizontalSpan:new{ width = tab_gap },
        makeTabBtn(_("2. EXEMPLO"), "example"),
        HorizontalSpan:new{ width = tab_gap },
        makeTabBtn(_("3. FIXAÇÃO"), "quiz"),
    }

    -- 5. Rodapé padrão (504 × 110 cada, 16px de vão)
    local footer_w = math.floor((content_w - gap) / 2)
    local footer_h = pxH(110)
    local bottom_pad = pxH(24)

    local body_area = VerticalGroup:new{ align = "center" }
    local footer_row

    local function switchArticle(target_art)
        if not target_art then return end
        self.article = target_art
        self.quiz_index = 1
        self.revealed = false
        if self.reader_ref then
            self.reader_ref.article = target_art
            self.reader_ref:buildLayout()
        end
        self:redraw()
    end

    local top_fixed_h = header:getSize().h + gap_v + tab_h + gap_v
    local bot_fixed_h = gap_v + footer_h + bottom_pad
    local avail_h = math.max(300, screen_h - top_fixed_h - bot_fixed_h)

    local function buildArticleNavFooter()
        local prev_lbl = use_study_nav and _("◀ Estudo Anterior") or _("◀ Artigo Anterior")
        local next_lbl = use_study_nav and _("Próximo Estudo ▶") or _("Próximo Artigo ▶")
        return HorizontalGroup:new{
            align = "center",
            Widgets.makeOutlineButton{
                text = prev_lbl,
                width = footer_w,
                height = footer_h,
                bordersize = border_std,
                font_size = 18,
                bold = true,
                enabled = prev_art ~= nil,
                callback = function() switchArticle(prev_art) end,
            },
            HorizontalSpan:new{ width = gap },
            Widgets.makeOutlineButton{
                text = next_lbl,
                width = footer_w,
                height = footer_h,
                bordersize = border_std,
                font_size = 18,
                bold = true,
                enabled = next_art ~= nil,
                callback = function() switchArticle(next_art) end,
            },
        }
    end

    if self.active_tab == "explanation" then
        local summary_text = asText(edu.summary)
        if summary_text == "" then
            summary_text = asText(edu.plain_language_summary)
        end
        if summary_text == "" then
            summary_text = Storage.shortText(asText(edu.explanation), 220)
        end
        if summary_text == "" then
            summary_text = _("Ainda não há resumo cadastrado para este artigo.")
        end

        local pad_box = pxW(20)
        local summary_widget = TextBoxWidget:new{
            text = _("EM RESUMO: ") .. summary_text,
            face = Font:getFace("cfont", summary_font),
            width = content_w - (pad_box * 2) - (border_std * 2),
            alignment = "left",
            fgcolor = Blitbuffer.COLOR_BLACK,
            bgcolor = Blitbuffer.COLOR_GRAY_E,
        }
        local summary_card = FrameContainer:new{
            width = content_w,
            radius = pxW(12),
            bordersize = border_std,
            color = Blitbuffer.COLOR_BLACK,
            background = Blitbuffer.COLOR_GRAY_E,
            padding = pad_box,
            margin = 0,
            summary_widget,
        }

        local details_h = math.max(180, avail_h - summary_card:getSize().h - gap_v)
        local details_scroll = ScrollTextWidget:new{
            text = formatExplanationDetails(edu),
            face = Font:getFace("cfont", study_font),
            width = content_w,
            height = details_h,
            dialog = self,
            alignment = "left",
        }

        table.insert(body_area, summary_card)
        table.insert(body_area, VerticalSpan:new{ width = gap_v })
        table.insert(body_area, details_scroll)

        footer_row = buildArticleNavFooter()
    elseif self.active_tab == "example" then
        local examples_scroll = ScrollTextWidget:new{
            text = formatExamplesText(edu),
            face = Font:getFace("cfont", study_font),
            width = content_w,
            height = avail_h,
            dialog = self,
            alignment = "left",
        }
        table.insert(body_area, examples_scroll)

        footer_row = buildArticleNavFooter()
    else
        -- Aba 3: FIXAÇÃO (Flashcard interativo E-Ink)
        local questions = type(edu.questions) == "table" and edu.questions or {}
        if #questions == 0 then
            table.insert(body_area, CenterContainer:new{
                dimen = Geom:new{ w = content_w, h = avail_h },
                TextBoxWidget:new{
                    text = _("Nenhuma questão de fixação cadastrada para este artigo ainda."),
                    face = Font:getFace("cfont", 21),
                    width = content_w,
                    alignment = "center",
                },
            })
        else
            if self.quiz_index > #questions then self.quiz_index = #questions end
            if self.quiz_index < 1 then self.quiz_index = 1 end
            local q = questions[self.quiz_index] or {}

            local q_banner = Widgets.makeSectionBanner(
                string.format(_("QUESTÃO %d DE %d • FIXAÇÃO"), self.quiz_index, #questions),
                content_w - (border_std * 2),
                pxH(52),
                15
            )
            local q_pad = pxW(24)
            local q_text = TextBoxWidget:new{
                text = asText(q.question, _("Pergunta indisponível.")),
                face = Font:getFace("cfont", 21),
                width = content_w - (q_pad * 2) - (border_std * 2),
                alignment = "left",
            }
            local q_card_inner = VerticalGroup:new{
                align = "center",
                q_banner,
                FrameContainer:new{
                    width = content_w - (border_std * 2),
                    bordersize = 0,
                    background = Blitbuffer.COLOR_WHITE,
                    padding = q_pad,
                    margin = 0,
                    q_text,
                },
            }
            local q_card = FrameContainer:new{
                width = content_w,
                radius = pxW(12),
                bordersize = border_std,
                color = Blitbuffer.COLOR_BLACK,
                background = Blitbuffer.COLOR_WHITE,
                padding = 0,
                margin = 0,
                q_card_inner,
            }

            table.insert(body_area, q_card)

            local remaining_h = math.max(180, avail_h - q_card:getSize().h)

            if not self.revealed then
                local reveal_h = pxH(120)
                local hidden_h = pxH(90)
                local reveal_btn = Widgets.makeInvertedButton{
                    text = _("REVELAR RESPOSTA"),
                    width = content_w,
                    height = reveal_h,
                    font_size = 22,
                    bold = true,
                    callback = function()
                        self.revealed = true
                        self:redraw()
                    end,
                }
                local hidden_hint = FrameContainer:new{
                    width = content_w,
                    height = hidden_h,
                    radius = pxW(12),
                    bordersize = border_std,
                    color = Blitbuffer.COLOR_LIGHT_GRAY,
                    background = Blitbuffer.COLOR_GRAY_E,
                    padding = 0,
                    margin = 0,
                    CenterContainer:new{
                        dimen = Geom:new{ w = content_w - border_std * 2, h = hidden_h - border_std * 2 },
                        TextBoxWidget:new{
                            text = _("Resposta oculta. Toque acima para verificar seu raciocínio."),
                            face = Font:getFace("cfont", 17),
                            width = content_w - pxW(40),
                            alignment = "center",
                            fgcolor = Blitbuffer.COLOR_GRAY,
                            bgcolor = Blitbuffer.COLOR_GRAY_E,
                        },
                    },
                }

                local push_down = math.max(gap_v, remaining_h - reveal_h - hidden_h - gap_v)
                table.insert(body_area, VerticalSpan:new{ width = push_down })
                table.insert(body_area, reveal_btn)
                table.insert(body_area, VerticalSpan:new{ width = gap_v })
                table.insert(body_area, hidden_hint)
            else
                local hide_h = pxH(76)
                local ans_card_h = math.max(140, remaining_h - hide_h - gap_v * 2)
                local ans_pad = pxW(20)
                local ans_scroll = ScrollTextWidget:new{
                    text = _("RESPOSTA FUNDAMENTADA:\n\n") .. asText(q.answer, _("Sem gabarito cadastrado.")),
                    face = Font:getFace("cfont", 20),
                    width = content_w - (ans_pad * 2) - (border_hi * 2),
                    height = math.max(90, ans_card_h - (ans_pad * 2) - (border_hi * 2)),
                    dialog = self,
                    alignment = "left",
                }
                local ans_card = FrameContainer:new{
                    width = content_w,
                    height = ans_card_h,
                    radius = pxW(12),
                    bordersize = border_hi,
                    color = Blitbuffer.COLOR_BLACK,
                    background = Blitbuffer.COLOR_GRAY_E,
                    padding = ans_pad,
                    margin = 0,
                    ans_scroll,
                }
                local hide_btn = Widgets.makeOutlineButton{
                    text = _("OCULTAR RESPOSTA"),
                    width = content_w,
                    height = hide_h,
                    bordersize = border_std,
                    font_size = 18,
                    bold = true,
                    callback = function()
                        self.revealed = false
                        self:redraw()
                    end,
                }

                table.insert(body_area, VerticalSpan:new{ width = gap_v })
                table.insert(body_area, ans_card)
                table.insert(body_area, VerticalSpan:new{ width = gap_v })
                table.insert(body_area, hide_btn)
            end
        end

        local has_prev_q = self.quiz_index > 1
        local has_next_q = self.quiz_index < #questions
        if #questions == 0 then
            footer_row = buildArticleNavFooter()
        else
            footer_row = HorizontalGroup:new{
                align = "center",
                Widgets.makeOutlineButton{
                    text = _("◀ Questão Anterior"),
                    width = footer_w,
                    height = footer_h,
                    bordersize = border_std,
                    font_size = 18,
                    bold = true,
                    enabled = has_prev_q,
                    callback = function()
                        if has_prev_q then
                            self.quiz_index = self.quiz_index - 1
                            self.revealed = false
                            self:redraw()
                        end
                    end,
                },
                HorizontalSpan:new{ width = gap },
                Widgets.makeOutlineButton{
                    text = _("Próxima Questão ▶"),
                    width = footer_w,
                    height = footer_h,
                    bordersize = border_std,
                    font_size = 18,
                    bold = true,
                    enabled = has_next_q,
                    callback = function()
                        if has_next_q then
                            self.quiz_index = self.quiz_index + 1
                            self.revealed = false
                            self:redraw()
                        end
                    end,
                },
            }
        end
    end

    local used_h = header:getSize().h + gap_v + tab_h + gap_v + body_area:getSize().h + footer_h + bottom_pad
    local flex_gap = math.max(gap_v, screen_h - used_h)

    local root = VerticalGroup:new{ align = "center" }
    table.insert(root, header)
    table.insert(root, VerticalSpan:new{ width = gap_v })
    table.insert(root, tabs_row)
    table.insert(root, VerticalSpan:new{ width = gap_v })
    table.insert(root, body_area)
    table.insert(root, VerticalSpan:new{ width = flex_gap })
    table.insert(root, footer_row)
    table.insert(root, VerticalSpan:new{ width = bottom_pad })

    self[1] = FrameContainer:new{
        width = screen_w,
        height = screen_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        root,
    }
end

-- CONTROLADOR DE NAVEGAÇÃO
local UI = {}
UI.__index = UI

function UI.new(storage)
    local self = setmetatable({}, UI)
    self.storage = storage
    self.home_screen = nil
    self.keypad_screen = nil
    return self
end

function UI.showError(err)
    UIManager:show(InfoMessage:new{
        text = _("O LegisBrasil encontrou um erro nesta operação, mas o KOReader foi preservado.") ..
            "\n\n" .. asText(err),
    })
end

function UI:safeCall(fn)
    local ok, err = pcall(fn)
    if not ok then
        UI.showError(err)
    end
end

function UI:closeHome()
    if self.home_screen then
        UIManager:close(self.home_screen)
        self.home_screen = nil
        UIManager:setDirty("all", "ui")
    end
end

function UI:closeKeypadIfOpen()
    if self.keypad_screen then
        UIManager:close(self.keypad_screen)
        self.keypad_screen = nil
        UIManager:setDirty("all", "ui")
    end
end

function UI:requestExit(on_confirmed)
    if not self.storage.confirm_exit then
        on_confirmed()
        return
    end
    local confirmbox, check_dont_ask
    confirmbox = ConfirmBox:new{
        text = _("Deseja realmente sair do VadeInk (LegisBrasil)?"),
        ok_text = _("Sair"),
        cancel_text = _("Ficar"),
        ok_callback = function()
            if check_dont_ask and check_dont_ask.checked then
                self.storage:setConfirmExit(false)
            end
            on_confirmed()
        end,
    }
    check_dont_ask = CheckButton:new{
        text = _("Não perguntar novamente"),
        checked = false,
        parent = confirmbox,
    }
    confirmbox:addWidget(check_dont_ask)
    UIManager:show(confirmbox)
end

function UI:getQuickAccessTarget()
    local history = self.storage.history or {}
    if #history > 0 then
        local recent_norm = self.storage:findNormById(history[1].norm_id)
        if recent_norm and recent_norm._article_count > 0 then
            return recent_norm, asText(history[1].number)
        end
    end
    local installed = self.storage:getInstalledNorms()
    return installed[1], ""
end

function UI:showHome()
    self:closeKeypadIfOpen()
    self:closeHome()
    self.home_screen = HomeScreen:new{
        storage = self.storage,
        ui_ctrl = self,
        on_close = function()
            self.home_screen = nil
        end,
    }
    UIManager:show(self.home_screen)
end

function UI:refreshHome()
    if self.home_screen then
        self.home_screen:redraw()
    end
end

function UI:openNormOrDownload(norm)
    if norm._article_count > 0 then
        self:openKeypad(norm, "")
        return
    end
    UIManager:show(ConfirmBox:new{
        text = string.format(
            _("%s ainda não foi baixada para leitura offline.\n\nDeseja baixar agora da fonte oficial via Wi-Fi?"),
            normShortName(norm)
        ),
        ok_text = _("Baixar agora"),
        cancel_text = _("Cancelar"),
        ok_callback = function()
            local target_id = norm.id
            self:downloadNormInteractive(norm, function()
                local refreshed = self.storage:findNormById(target_id)
                self:refreshHome()
                if refreshed and refreshed._article_count > 0 then
                    self:openKeypad(refreshed, "")
                end
            end)
        end,
    })
end

function UI:openKeypad(norm, digits)
    self:closeKeypadIfOpen()
    self.keypad_screen = KeypadScreen:new{
        storage = self.storage,
        ui_ctrl = self,
        norm = norm,
        digits = asText(digits):gsub("%D", ""),
        on_close = function()
            self.keypad_screen = nil
            self:refreshHome()
        end,
    }
    UIManager:show(self.keypad_screen)
end

function UI:openReader(norm, article, back_label)
    local reader = ReaderScreen:new{
        storage = self.storage,
        ui_ctrl = self,
        norm = norm,
        article = article,
        back_label = back_label or _("< Voltar"),
        on_close = function()
            self:refreshHome()
        end,
    }
    UIManager:show(reader)
end

function UI:openStudy(norm, article, reader_ref)
    local study = StudyScreen:new{
        storage = self.storage,
        ui_ctrl = self,
        norm = norm,
        article = article,
        reader_ref = reader_ref,
        active_tab = "explanation",
        quiz_index = 1,
        revealed = false,
        on_close = function()
            if reader_ref then
                reader_ref:redraw()
            end
            self:refreshHome()
        end,
    }
    UIManager:show(study)
end

function UI:openFullMenu(opts)
    local menu = Menu:new{
        title = opts.title,
        subtitle = opts.subtitle,
        item_table = opts.items,
        width = Screen:getWidth(),
        height = Screen:getHeight(),
        is_popout = false,
        is_borderless = true,
        covers_fullscreen = true,
        title_bar_fm_style = true,
    }
    local orig_close_all = menu.onCloseAllMenus
    menu.onCloseAllMenus = function(m)
        local ret = orig_close_all(m)
        self:refreshHome()
        UIManager:setDirty("all", "ui")
        return ret
    end
    menu.onReturn = function(m)
        return m:onClose()
    end
    local orig_close = menu.onClose
    menu.onClose = function(m)
        local was_sub = #m.item_table_stack > 0
        local ret = orig_close(m)
        if was_sub and m.title == _("Baixar & gerenciar legislação") and opts.rebuild_manage then
            m:switchItemTable(
                _("Baixar & gerenciar legislação"),
                opts.rebuild_manage(m),
                -1,
                nil,
                _("Toque em uma norma para baixar ou atualizar")
            )
        end
        return ret
    end
    UIManager:show(menu)
    return menu
end

function UI:openArticlePrefixList(norm, digits, articles)
    local items = {}
    local menu_ref
    for idx, article in ipairs(articles) do
        local num = Storage.getArticleNumber(article)
        table.insert(items, {
            text = asText(article.label, "Art. " .. num) .. " — " .. Storage.shortText(article.text, 55),
            mandatory = "Art. " .. num,
            callback = function()
                self:openReader(norm, article, _("< Lista"))
            end,
        })
    end
    table.insert(items, {
        text = _("← Voltar ao teclado"),
        callback = function()
            if menu_ref then menu_ref:onCloseAllMenus() end
        end,
    })
    menu_ref = self:openFullMenu{
        title = normGridCode(norm) .. " — " .. _("Iniciados por ") .. digits,
        subtitle = string.format(_("%d artigo(s) encontrado(s)"), #articles),
        items = items,
    }
end

function UI:openLibraryMenu()
    local items = {}
    local menu_ref
    for idx, norm in ipairs(self.storage:getInstalledNorms()) do
        table.insert(items, {
            text = normShortName(norm),
            mandatory = tostring(norm._article_count) .. " " .. _("art."),
            callback = function()
                if menu_ref then menu_ref:onCloseAllMenus() end
                self:openKeypad(norm, "")
            end,
        })
    end
    table.insert(items, {
        text = _("← Voltar"),
        callback = function()
            if menu_ref then menu_ref:onCloseAllMenus() end
        end,
    })
    menu_ref = self:openFullMenu{
        title = _("Todas as normas instaladas"),
        subtitle = _("Toque para abrir o teclado de artigos"),
        items = items,
    }
end

function UI:openSectionsMenu(norm)
    local sections = self.storage:getNormSections(norm)
    local items = {}
    local menu_ref

    if #sections == 0 then
        table.insert(items, {
            text = _("Nenhum capítulo ou título indexado para esta norma."),
            mandatory = _("Sem sumário"),
            callback = function() end,
        })
    else
        for idx, sec in ipairs(sections) do
            local first_art = sec.first_article
            local first_num = Storage.getArticleNumber(first_art)
            table.insert(items, {
                text = Storage.shortText(sec.title, 72),
                mandatory = string.format(_("Art. %s (%d art.)"), first_num, sec.count or 1),
                callback = function()
                    if menu_ref then menu_ref:onCloseAllMenus() end
                    self:openReader(norm, first_art, _("< Sumário"))
                end,
            })
        end
    end

    table.insert(items, {
        text = _("← Voltar"),
        callback = function()
            if menu_ref then menu_ref:onCloseAllMenus() end
        end,
    })

    menu_ref = self:openFullMenu{
        title = normGridCode(norm) .. " · " .. _("Sumário"),
        subtitle = string.format(_("%d seções / títulos em %s"), #sections, normShortName(norm)),
        items = items,
    }
end

function UI:openStudyArticlesMenu(norm)
    local list = self.storage:getStudyArticles(norm)
    local items = {}
    local menu_ref

    if #list == 0 then
        table.insert(items, {
            text = _("Nenhum artigo com pacote de estudo instalado para esta lei."),
            mandatory = _("0 art."),
            callback = function() end,
        })
    else
        for idx, article in ipairs(list) do
            local num = Storage.getArticleNumber(article)
            local edu = Storage.getEducation(article) or {}
            local q_count = type(edu.questions) == "table" and #edu.questions or 0
            local snippet = Storage.asText(edu.summary)
            if snippet == "" then snippet = Storage.asText(article.text) end
            table.insert(items, {
                text = asText(article.label, "Art. " .. num) .. " — " .. Storage.shortText(snippet, 56),
                mandatory = string.format(_("%d questão(ões)"), q_count),
                callback = function()
                    if menu_ref then menu_ref:onCloseAllMenus() end
                    self:openStudy(norm, article, nil)
                end,
            })
        end
    end

    table.insert(items, {
        text = _("← Voltar"),
        callback = function()
            if menu_ref then menu_ref:onCloseAllMenus() end
        end,
    })

    menu_ref = self:openFullMenu{
        title = normGridCode(norm) .. " · " .. _("Artigos com Estudo"),
        subtitle = string.format(_("%d artigo(s) com resumo, exemplo e fixação"), #list),
        items = items,
    }
end

function UI:promptArticleNote(norm, article, on_saved)
    local number = Storage.getArticleNumber(article)
    local current = self.storage:getNote(norm.id, number)
    local input_dialog
    input_dialog = InputDialog:new{
        title = string.format(_("Nota pessoal • %s Art. %s"), normGridCode(norm), number),
        input = current,
        input_hint = _("Escreva seu lembrete (deixe vazio para apagar)..."),
        buttons = {
            {
                {
                    text = _("Cancelar"),
                    callback = function()
                        UIManager:close(input_dialog)
                    end,
                },
                {
                    text = _("Salvar"),
                    callback = function()
                        local val = asText(input_dialog:getInputText())
                        UIManager:close(input_dialog)
                        self.storage:setNote(norm.id, number, val)
                        if on_saved then self:safeCall(on_saved) end
                    end,
                },
            },
        },
    }
    UIManager:show(input_dialog)
end

function UI:showSearch(norm_filter)
    local input_dialog
    local scope_title = norm_filter
        and string.format(_("Buscar em %s"), normGridCode(norm_filter))
        or _("Buscar texto ou assunto")
    input_dialog = InputDialog:new{
        title = scope_title,
        input = "",
        input_hint = _("Palavra, assunto, lei ou número de artigo..."),
        buttons = {
            {
                {
                    text = _("Cancelar"),
                    callback = function()
                        UIManager:close(input_dialog)
                    end,
                },
                {
                    text = _("Buscar"),
                    callback = function()
                        local query = asText(input_dialog:getInputText())
                        UIManager:close(input_dialog)
                        self:safeCall(function()
                            self:openSearchResults(query, norm_filter)
                        end)
                    end,
                },
            },
        },
    }
    UIManager:show(input_dialog)
end

function UI:openSearchResults(query, norm_filter)
    local filter_id = norm_filter and norm_filter.id or nil
    local matches = self.storage:search(query, 60, filter_id)
    local items = {}
    local menu_ref

    if #matches == 0 then
        table.insert(items, {
            text = _("Nenhum resultado encontrado no acervo local."),
            mandatory = _("Sem resultados"),
            callback = function() end,
        })
    else
        for idx, hit in ipairs(matches) do
            table.insert(items, {
                text = asText(hit.article.label, "Art. " .. hit.number) .. " — " .. Storage.shortText(hit.article.text, 56),
                mandatory = hit.norm_title,
                callback = function()
                    self:openReader(hit.norm, hit.article, _("< Busca"))
                end,
            })
        end
    end
    table.insert(items, {
        text = _("← Voltar"),
        callback = function()
            if menu_ref then menu_ref:onCloseAllMenus() end
        end,
    })

    local subtitle = norm_filter
        and string.format(_("%d resultado(s) em %s"), #matches, normShortName(norm_filter))
        or string.format(_("%d resultado(s) no acervo local"), #matches)

    menu_ref = self:openFullMenu{
        title = string.format(_("Busca: \"%s\""), asText(query)),
        subtitle = subtitle,
        items = items,
    }
end

function UI:openFavoritesMenu()
    local items = {}
    local menu_ref

    for idx, fav in ipairs(self.storage.favorites) do
        table.insert(items, {
            text = "★ " .. asText(fav.label),
            mandatory = asText(fav.norm_title),
            callback = function()
                local norm = self.storage:findNormById(fav.norm_id)
                local article = norm and self.storage:findArticle(norm, fav.number) or nil
                if norm and article then
                    self:openReader(norm, article, _("< Favoritos"))
                else
                    UIManager:show(InfoMessage:new{
                        text = _("Esta norma não está mais instalada no dispositivo."),
                    })
                end
            end,
        })
    end

    for idx, item in ipairs(self.storage.history) do
        table.insert(items, {
            text = asText(item.label),
            mandatory = asText(item.norm_title) .. (asText(item.opened_at) ~= "" and (" · " .. asText(item.opened_at)) or ""),
            callback = function()
                local norm = self.storage:findNormById(item.norm_id)
                local article = norm and self.storage:findArticle(norm, item.number) or nil
                if norm and article then
                    self:openReader(norm, article, _("< Histórico"))
                else
                    UIManager:show(InfoMessage:new{
                        text = _("Esta norma não está mais instalada no dispositivo."),
                    })
                end
            end,
        })
    end

    if #items == 0 then
        table.insert(items, {
            text = _("Nenhum favorito ou histórico registrado ainda."),
            mandatory = _("Vazio"),
            callback = function() end,
        })
    end

    table.insert(items, {
        text = _("← Voltar ao início"),
        callback = function()
            if menu_ref then menu_ref:onCloseAllMenus() end
        end,
    })

    menu_ref = self:openFullMenu{
        title = _("Favoritos & histórico"),
        subtitle = string.format(_("%d favorito(s) · %d recente(s)"), #self.storage.favorites, #self.storage.history),
        items = items,
    }
end

function UI:openManageMenu()
    local menu_ref
    local function buildDetailItems(norm_id)
        local norm = self.storage:findNormById(norm_id)
        if not norm then
            return { { text = _("← Voltar"), callback = function() if menu_ref then menu_ref:onClose() end end } }
        end
        local source = type(norm.source) == "table" and norm.source or {}
        local meta = type(norm._metadata) == "table" and norm._metadata or {}
        local tracked = self.storage:isTracked(norm.id)
        local is_downloaded = norm._origin == "wifi_library"
            or norm._origin == "local_library"
            or norm._origin == "usb_library"

        local detail = {
            {
                text = is_downloaded and _("Atualizar esta norma via Wi-Fi") or _("Baixar esta norma no Kindle (Wi-Fi)"),
                mandatory = _("Fonte oficial"),
                callback = function()
                    self:downloadNormInteractive(norm, function()
                        if menu_ref then
                            menu_ref:switchItemTable(
                                normShortName(norm),
                                buildDetailItems(norm_id),
                                -1,
                                nil,
                                statusBadge(self.storage:findNormById(norm_id) or norm)
                            )
                        end
                    end)
                end,
            },
        }
        if norm._article_count > 0 then
            table.insert(detail, {
                text = _("Abrir teclado de artigos"),
                mandatory = tostring(norm._article_count) .. " " .. _("art."),
                callback = function()
                    if menu_ref then menu_ref:onCloseAllMenus() end
                    self:openKeypad(norm, "")
                end,
            })
        end
        table.insert(detail, {
            text = _("Acompanhar atualizações"),
            mandatory = tracked and _("Sim") or _("Não"),
            callback = function()
                self.storage:toggleTracked(norm.id)
                if menu_ref then
                    menu_ref:switchItemTable(normShortName(norm), buildDetailItems(norm_id), -1)
                end
            end,
        })
        table.insert(detail, {
            text = _("Origem: ") .. originLabel(norm._origin),
            mandatory = asText(meta.last_download, asText(source.publisher)),
            callback = function()
                UIManager:show(InfoMessage:new{
                    text = asText(norm.title) .. "\n\n" ..
                        _("Fonte: ") .. asText(source.publisher) .. "\n" ..
                        _("URL: ") .. asText(source.url),
                })
            end,
        })
        if is_downloaded then
            table.insert(detail, {
                text = _("Remover cópia local do aparelho"),
                mandatory = _("Liberar espaço"),
                callback = function()
                    UIManager:show(ConfirmBox:new{
                        text = _("Remover os arquivos baixados de ") .. normShortName(norm) .. "?",
                        ok_callback = function()
                            self.storage:removeUsbNorm(norm)
                            if menu_ref then
                                menu_ref:switchItemTable(normShortName(norm), buildDetailItems(norm_id), -1)
                            end
                        end,
                    })
                end,
            })
        end
        table.insert(detail, {
            text = _("Opção secundária via PC / USB"),
            mandatory = _("iniciar.bat"),
            callback = function()
                UIManager:show(InfoMessage:new{
                    text = _(
                        "Opção secundária pelo Windows:\n\n" ..
                        "Execute iniciar.bat na pasta do LegisBrasil e copie kindle/LegisBrasil/ para:\n"
                    ) .. self.storage.data_dir,
                })
            end,
        })
        table.insert(detail, {
            text = _("← Voltar"),
            callback = function()
                if menu_ref then menu_ref:onClose() end
            end,
        })
        return detail
    end

    local function buildManageItems(m)
        local list = {
            {
                text = _("Baixar pacotes de estudo (GitHub JSON)"),
                mandatory = self.storage.study_repo_url ~= "" and _("Configurado") or _("Configurar"),
                callback = function()
                    if menu_ref then menu_ref:onCloseAllMenus() end
                    self:openStudyPacksMenu()
                end,
            },
            {
                text = _("↻ Baixar / atualizar normas acompanhadas"),
                mandatory = _("Wi-Fi"),
                callback = function()
                    self:downloadTrackedNorms(function()
                        if menu_ref then
                            menu_ref:switchItemTable(_("Baixar & gerenciar legislação"), buildManageItems(menu_ref), -1)
                        end
                    end)
                end,
            },
        }
        for idx, norm in ipairs(self.storage.catalog.norms or {}) do
            local nid = norm.id
            local ntitle = normShortName(norm)
            local badge = statusBadge(norm)
            table.insert(list, {
                text = ntitle,
                mandatory = badge,
                callback = function()
                    if menu_ref then
                        local cur = menu_ref.item_table or {}
                        cur.title = menu_ref.title
                        table.insert(menu_ref.item_table_stack, cur)
                        menu_ref:switchItemTable(ntitle, buildDetailItems(nid), 1, nil, badge)
                    end
                end,
            })
        end
        table.insert(list, {
            text = _("← Voltar ao início"),
            callback = function()
                if menu_ref then menu_ref:onCloseAllMenus() end
            end,
        })
        return list
    end

    menu_ref = self:openFullMenu{
        title = _("Baixar & gerenciar legislação"),
        subtitle = _("Toque em uma norma para baixar ou atualizar"),
        items = buildManageItems(nil),
        rebuild_manage = buildManageItems,
    }
end

function UI:openSettingsMenu()
    local menu_ref
    local function buildItems()
        local auto_status = self.storage.auto_update and _("Ativada") or _("Desativada")
        local tracked_count = 0
        for key, val in pairs(self.storage.tracked_norms) do
            if val == true then tracked_count = tracked_count + 1 end
        end
        return {
            {
                text = _("Confirmar antes de sair (botão ✕)"),
                mandatory = self.storage.confirm_exit and _("Sim") or _("Não"),
                callback = function()
                    self.storage:setConfirmExit(not self.storage.confirm_exit)
                    if menu_ref then
                        menu_ref:switchItemTable(_("Ajustes"), buildItems(), -1)
                    end
                end,
            },
            {
                text = _("Tamanho da fonte (Leitor e Estudo)"),
                mandatory = tostring(self.storage.reader_font_size or 23) .. " pt",
                callback = function()
                    local cur = tonumber(self.storage.reader_font_size) or 23
                    local nxt = cur + 2
                    if nxt > 31 then nxt = 17 end
                    self.storage:adjustReaderFontSize(nxt - cur)
                    if menu_ref then
                        menu_ref:switchItemTable(_("Ajustes"), buildItems(), -1)
                    end
                end,
            },
            {
                text = _("Atualização automática (opcional)"),
                mandatory = auto_status,
                callback = function()
                    self.storage:setAutoUpdate(not self.storage.auto_update)
                    if menu_ref then
                        menu_ref:switchItemTable(_("Ajustes"), buildItems(), -1)
                    end
                end,
            },
            {
                text = _("Sincronizar normas acompanhadas agora"),
                mandatory = tostring(tracked_count) .. " " .. _("marcada(s)"),
                callback = function()
                    self:downloadTrackedNorms(function()
                        if menu_ref then
                            menu_ref:switchItemTable(_("Ajustes"), buildItems(), -1)
                        end
                    end)
                end,
            },
            {
                text = _("Repositório de estudos (GitHub JSON)"),
                mandatory = self.storage.study_repo_url ~= "" and _("Definido") or _("Não definido"),
                callback = function()
                    self:promptStudyRepoUrl(function()
                        if menu_ref then
                            menu_ref:switchItemTable(_("Ajustes"), buildItems(), -1)
                        end
                    end)
                end,
            },
            {
                text = _("Recarregar biblioteca local"),
                mandatory = _("Disco"),
                callback = function()
                    self.storage:reload()
                    self:refreshHome()
                    UIManager:show(InfoMessage:new{
                        text = _("Biblioteca local recarregada."),
                    })
                end,
            },
            {
                text = _("Limpar histórico de leitura"),
                mandatory = tostring(#self.storage.history) .. " " .. _("itens"),
                callback = function()
                    UIManager:show(ConfirmBox:new{
                        text = _("Limpar todo o histórico de leitura recente?"),
                        ok_callback = function()
                            self.storage:clearHistory()
                            if menu_ref then
                                menu_ref:switchItemTable(_("Ajustes"), buildItems(), -1)
                            end
                        end,
                    })
                end,
            },
            {
                text = _("Pasta de dados no Kindle"),
                mandatory = "legisbrasil/",
                callback = function()
                    UIManager:show(InfoMessage:new{
                        text = _("Pasta de dados do LegisBrasil:\n\n") .. self.storage.data_dir,
                    })
                end,
            },
            {
                text = _("Sobre o LegisBrasil"),
                mandatory = "v" .. Storage.VERSION,
                callback = function()
                    self:showAbout()
                end,
            },
            {
                text = _("← Voltar ao início"),
                callback = function()
                    if menu_ref then menu_ref:onCloseAllMenus() end
                end,
            },
        }
    end

    menu_ref = self:openFullMenu{
        title = _("Ajustes"),
        subtitle = string.format(_("LegisBrasil · v%s"), Storage.VERSION),
        items = buildItems(),
    }
end

function UI:downloadNormInteractive(norm, on_done)
    local ok_net, NetworkMgr = pcall(require, "ui/network/manager")
    local function runDownload()
        local status_msg = InfoMessage:new{
            text = string.format(
                _("Baixando %s da fonte oficial...\n\nAguarde alguns instantes."),
                normShortName(norm)
            ),
        }
        UIManager:show(status_msg)
        UIManager:scheduleIn(0.1, function()
            local ok_call, ok_dl, result = pcall(Downloader.downloadNormSync, self.storage, norm)
            UIManager:close(status_msg)
            if not ok_call then
                UI.showError(ok_dl)
                if on_done then self:safeCall(on_done) end
                return
            end
            if not ok_dl then
                UIManager:show(InfoMessage:new{
                    text = _("Não foi possível baixar agora:\n\n") .. asText(result),
                })
                if on_done then self:safeCall(on_done) end
                return
            end
            UIManager:show(InfoMessage:new{
                text = string.format(
                    _("%s baixada com sucesso!\n\n%d artigos disponíveis offline (versão %d)."),
                    normShortName(norm),
                    result.article_count or 0,
                    result.content_version or 1
                ),
            })
            if on_done then
                self:safeCall(on_done)
            end
        end)
    end

    if ok_net and NetworkMgr and NetworkMgr.runWhenConnected then
        NetworkMgr:runWhenConnected(runDownload)
    else
        runDownload()
    end
end

function UI:downloadTrackedNorms(on_done)
    local targets = {}
    for idx, norm in ipairs(self.storage.catalog.norms or {}) do
        if self.storage:isTracked(norm.id) then
            table.insert(targets, norm)
        end
    end
    if #targets == 0 then
        UIManager:show(InfoMessage:new{
            text = _("Nenhuma norma marcada para acompanhamento.\nMarque ao menos uma norma em Atualizar Wi-Fi."),
        })
        if on_done then self:safeCall(on_done) end
        return
    end

    local ok_net, NetworkMgr = pcall(require, "ui/network/manager")
    local function runBatch()
        local status_msg = InfoMessage:new{
            text = string.format(
                _("Sincronizando %d norma(s) acompanhada(s)...\n\nAguarde."),
                #targets
            ),
        }
        UIManager:show(status_msg)
        UIManager:scheduleIn(0.1, function()
            local updated, unchanged, failed = 0, 0, {}
            for idx, norm in ipairs(targets) do
                local ok_call, ok_dl, result = pcall(Downloader.downloadNormSync, self.storage, norm)
                if ok_call and ok_dl then
                    if result.changed then
                        updated = updated + 1
                    else
                        unchanged = unchanged + 1
                    end
                else
                    local reason = ok_call and asText(result) or asText(ok_dl)
                    table.insert(failed, normShortName(norm) .. ": " .. reason)
                end
            end
            UIManager:close(status_msg)
            local summary = string.format(
                _("Sincronização concluída.\n\nBaixadas/atualizadas: %d\nSem alteração: %d\nFalhas: %d"),
                updated,
                unchanged,
                #failed
            )
            if #failed > 0 then
                summary = summary .. "\n\n" .. table.concat(failed, "\n")
            end
            UIManager:show(InfoMessage:new{ text = summary })
            if on_done then
                self:safeCall(on_done)
            end
        end)
    end

    if ok_net and NetworkMgr and NetworkMgr.runWhenConnected then
        NetworkMgr:runWhenConnected(runBatch)
    else
        runBatch()
    end
end

function UI:promptStudyRepoUrl(on_saved)
    local input_dialog
    input_dialog = InputDialog:new{
        title = _("Repositório GitHub de Estudos (JSON)"),
        input = self.storage.study_repo_url or "",
        input_hint = _("Ex.: https://github.com/usuario/legisbrasil-estudos"),
        buttons = {
            {
                {
                    text = _("Cancelar"),
                    callback = function()
                        UIManager:close(input_dialog)
                    end,
                },
                {
                    text = _("Salvar"),
                    callback = function()
                        local val = asText(input_dialog:getInputText())
                        UIManager:close(input_dialog)
                        self.storage:setStudyRepoUrl(val)
                        if on_saved then self:safeCall(on_saved) end
                    end,
                },
            },
        },
    }
    UIManager:show(input_dialog)
end

function UI:openStudyPacksMenu()
    if self.storage.study_repo_url == "" then
        UIManager:show(ConfirmBox:new{
            text = _(
                "Para baixar pacotes de estudo sem servidor nem banco de dados:\n\n" ..
                "Crie um repositório público no GitHub com study_manifest.json e education/<slug>.json.\n\n" ..
                "Deseja informar a URL do seu repositório agora?"
            ),
            ok_text = _("Informar URL"),
            cancel_text = _("Depois"),
            ok_callback = function()
                self:promptStudyRepoUrl(function()
                    self:openStudyPacksMenu()
                end)
            end,
        })
        return
    end

    local ok_net, NetworkMgr = pcall(require, "ui/network/manager")
    local function fetchManifest()
        local wait_msg = InfoMessage:new{
            text = _("Consultando study_manifest.json no GitHub..."),
        }
        UIManager:show(wait_msg)
        UIManager:scheduleIn(0.1, function()
            local ok_call, ok_dl, manifest = pcall(Downloader.fetchStudyManifest, self.storage)
            UIManager:close(wait_msg)
            if not ok_call then
                UI.showError(ok_dl)
                return
            end
            if not ok_dl then
                UIManager:show(InfoMessage:new{
                    text = _("Não foi possível carregar o manifesto de estudos:\n\n") .. asText(manifest),
                })
                return
            end

            local menu_ref
            local items = {
                {
                    text = _("↻ Baixar / atualizar todos os pacotes"),
                    mandatory = string.format(_("%d pacote(s)"), #(manifest.packs or {})),
                    callback = function()
                        local all_msg = InfoMessage:new{
                            text = _("Sincronizando todos os pacotes de estudo do GitHub...\n\nAguarde."),
                        }
                        UIManager:show(all_msg)
                        UIManager:scheduleIn(0.1, function()
                            local ok_all, ok_res, res = pcall(Downloader.downloadAllStudyPacks, self.storage, false)
                            UIManager:close(all_msg)
                            if ok_all and ok_res then
                                local msg = string.format(
                                    _("Pacotes sincronizados!\n\nAtualizados/instalados: %d\nJá atualizados: %d\nFalhas: %d"),
                                    res.updated or 0,
                                    res.unchanged or 0,
                                    #(res.failed or {})
                                )
                                if #(res.failed or {}) > 0 then
                                    msg = msg .. "\n\n" .. table.concat(res.failed, "\n")
                                end
                                UIManager:show(InfoMessage:new{ text = msg })
                                if menu_ref then menu_ref:onCloseAllMenus() end
                                self:refreshHome()
                            else
                                UIManager:show(InfoMessage:new{
                                    text = _("Erro ao sincronizar pacotes:\n\n") .. asText(ok_all and res or ok_res),
                                })
                            end
                        end)
                    end,
                },
                {
                    text = _("Alterar URL do repositório GitHub"),
                    mandatory = _("URL"),
                    callback = function()
                        if menu_ref then menu_ref:onCloseAllMenus() end
                        self:promptStudyRepoUrl(function()
                            self:openStudyPacksMenu()
                        end)
                    end,
                },
            }

            for idx, pack in ipairs(manifest.packs or {}) do
                if type(pack) == "table" then
                    local slug = asText(pack.slug)
                    local title = asText(pack.title, slug)
                    local pack_url = asText(pack.url)
                    local remote_ver = tonumber(pack.version) or 1
                    local remote_count = tonumber(pack.article_count) or 0
                    local norm = self.storage:findNormById(asText(pack.norm_id))
                    local local_pack = norm and type(norm._study_pack) == "table" and norm._study_pack or nil
                    local local_ver = local_pack and (tonumber(local_pack.version) or 1) or 0
                    local local_count = norm and (norm._study_count or 0) or 0
                    local badge
                    if local_pack then
                        if remote_ver > local_ver or remote_count > local_count then
                            badge = string.format(_("Atualizar v%d → v%d (%d art.)"), local_ver, remote_ver, remote_count)
                        else
                            badge = string.format(_("Instalado (%d art. · v%d)"), local_count, local_ver)
                        end
                    else
                        badge = string.format(_("Disponível (%d art.)"), remote_count)
                    end
                    table.insert(items, {
                        text = title,
                        mandatory = badge,
                        callback = function()
                            local dl_msg = InfoMessage:new{
                                text = string.format(_("Baixando estudo de %s..."), title),
                            }
                            UIManager:show(dl_msg)
                            UIManager:scheduleIn(0.1, function()
                                local ok_p, ok_res, res = pcall(Downloader.downloadStudyPack, self.storage, slug, pack_url)
                                UIManager:close(dl_msg)
                                if ok_p and ok_res then
                                    UIManager:show(InfoMessage:new{
                                        text = string.format(
                                            _("Pacote de estudo instalado!\n\n%d artigo(s) com explicação/estudo (v%d)."),
                                            res.article_count or 0,
                                            res.version or 1
                                        ),
                                    })
                                    if menu_ref then menu_ref:onCloseAllMenus() end
                                    self:refreshHome()
                                else
                                    UIManager:show(InfoMessage:new{
                                        text = _("Erro ao baixar pacote:\n\n") .. asText(ok_p and res or ok_res),
                                    })
                                end
                            end)
                        end,
                    })
                end
            end

            table.insert(items, {
                text = _("← Voltar"),
                callback = function()
                    if menu_ref then menu_ref:onCloseAllMenus() end
                end,
            })

            menu_ref = self:openFullMenu{
                title = _("Pacotes de Estudo (GitHub)"),
                subtitle = self.storage.study_repo_url,
                items = items,
            }
        end)
    end

    if ok_net and NetworkMgr and NetworkMgr.runWhenConnected then
        NetworkMgr:runWhenConnected(fetchManifest)
    else
        fetchManifest()
    end
end

function UI:showAbout()
    UIManager:show(TextViewer:new{
        title = _("Sobre o LegisBrasil"),
        text = string.format(
            _(
                "LegisBrasil v%s\n\n" ..
                "Biblioteca jurídica brasileira offline e online para KOReader.\n\n" ..
                "Recursos desta versão:\n" ..
                "• Interface E-Ink Blueprint em tela cheia (Início & Grade, Teclado de Artigos, Leitor e Modo Estudo com 3 abas).\n" ..
                "• Flashcards interativos com resposta oculta e navegação entre questões.\n" ..
                "• Pacotes de estudo em JSON hospedados no GitHub (sem servidor nem banco).\n" ..
                "• Consulta rápida, busca textual, favoritos e histórico persistente.\n" ..
                "• Download e atualização direta pelo Kindle (Wi-Fi) no Portal do Planalto.\n\n" ..
                "Pasta de dados no dispositivo:\n%s\n\n" ..
                "A redação vigente deve ser conferida sempre na fonte oficial."
            ),
            Storage.VERSION,
            self.storage.data_dir
        ),
        width = Screen:getWidth(),
        height = Screen:getHeight(),
    })
end

return UI
