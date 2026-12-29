local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local LineWidget = require("ui/widget/linewidget")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")

local Screen = Device.screen

local Widgets = {}

-- Escala proporcional calibrada para a referência 1072 × 1448 (Kindle Paperwhite 4).
function Widgets.pxW(v)
    return math.max(1, math.floor(Screen:getWidth() * v / 1072 + 0.5))
end

function Widgets.pxH(v)
    return math.max(1, math.floor(Screen:getHeight() * v / 1448 + 0.5))
end

-- Botão com largura e altura exatas, texto centralizado (suporta múltiplas linhas)
-- e modo claro (borda preta) ou invertido (fundo preto, texto branco).
local CardButton = InputContainer:extend{
    name = "legisbrasil_card_button",
    inverted = false,
    bold = false,
    font_size = 18,
    enabled = true,
}

function CardButton:init()
    local bs = self.bordersize ~= nil and self.bordersize or Widgets.pxW(2)
    local rad = self.radius ~= nil and self.radius or Widgets.pxW(12)
    local pad_h = self.padding_h ~= nil and self.padding_h or Widgets.pxW(12)
    local w = self.width or Widgets.pxW(240)
    local h = self.height or Widgets.pxH(96)

    local face_name = self.bold and "tfont" or "cfont"
    local face = Font:getFace(face_name, self.font_size)

    local bg, fg, border_color
    if self.inverted then
        bg = self.enabled and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_GRAY
        fg = self.enabled and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_LIGHT_GRAY
        border_color = bg
    else
        bg = Blitbuffer.COLOR_WHITE
        fg = self.enabled and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_GRAY
        border_color = self.enabled and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_LIGHT_GRAY
    end

    local inner_w = math.max(20, w - bs * 2)
    local inner_h = math.max(20, h - bs * 2)
    local text_w = math.max(20, inner_w - pad_h * 2)

    local label = TextBoxWidget:new{
        text = self.text or "",
        face = face,
        width = text_w,
        alignment = self.alignment or "center",
        bold = self.bold,
        fgcolor = fg,
        bgcolor = bg,
    }

    local centered = CenterContainer:new{
        dimen = Geom:new{ w = inner_w, h = inner_h },
        label,
    }

    self[1] = FrameContainer:new{
        width = w,
        height = h,
        radius = rad,
        bordersize = bs,
        color = border_color,
        background = bg,
        padding = 0,
        margin = 0,
        centered,
    }

    self.dimen = Geom:new{ w = w, h = h }

    if Device:isTouchDevice() then
        self.ges_events = {
            Tap = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return self.dimen end,
                },
            },
        }
    end
end

function CardButton:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self[1].width or self.dimen.w, h = self[1].height or self.dimen.h }
    self[1]:paintTo(bb, x, y)
end

function CardButton:onTap()
    if self.enabled and self.callback then
        self.callback()
    end
    return true
end

function Widgets.makeCardButton(opts)
    return CardButton:new(opts)
end

function Widgets.makeInvertedButton(opts)
    opts.inverted = true
    opts.bold = opts.bold ~= false
    return CardButton:new(opts)
end

function Widgets.makeOutlineButton(opts)
    opts.inverted = false
    return CardButton:new(opts)
end

-- Divisor com altura fixa (ex.: 1024 × 44 ou 1024 × 54) e linha de 2px.
function Widgets.makeSectionBanner(text, width, height, font_size)
    local h = height or Widgets.pxH(44)
    local line_h = Widgets.pxW(2)
    local inner_h = math.max(18, h - line_h)
    local pad_h = Widgets.pxW(16)
    local text_w = math.max(40, width - pad_h * 2)

    local box = CenterContainer:new{
        dimen = Geom:new{ w = width, h = inner_h },
        TextBoxWidget:new{
            text = text or "",
            face = Font:getFace("tfont", font_size or 16),
            width = text_w,
            alignment = "center",
            fgcolor = Blitbuffer.COLOR_BLACK,
            bgcolor = Blitbuffer.COLOR_GRAY_E,
        },
    }

    local bar = VerticalGroup:new{ align = "center" }
    table.insert(bar, FrameContainer:new{
        width = width,
        height = inner_h,
        bordersize = 0,
        background = Blitbuffer.COLOR_GRAY_E,
        padding = 0,
        margin = 0,
        box,
    })
    table.insert(bar, LineWidget:new{
        dimen = Geom:new{ w = width, h = line_h },
        background = Blitbuffer.COLOR_BLACK,
    })
    return bar
end

-- Cabeçalho fixo (1072 × 110) com áreas de toque >= 110×110 para voltar, favorito e fechar.
function Widgets.makeHeaderBar(opts)
    local width = opts.width or Screen:getWidth()
    local total_h = opts.height or Widgets.pxH(110)
    local line_h = Widgets.pxW(2)
    local body_h = math.max(40, total_h - line_h)
    local touch_w = Widgets.pxW(110)

    local has_left = opts.left_text and opts.left_callback
    local left_slot = nil
    local left_w = 0
    if has_left then
        left_w = math.max(touch_w, Widgets.pxW(148))
        left_slot = CardButton:new{
            text = opts.left_text,
            width = left_w,
            height = body_h,
            bordersize = 0,
            radius = 0,
            padding_h = Widgets.pxW(8),
            font_size = 16,
            bold = false,
            callback = opts.left_callback,
        }
    end

    local right_slots = HorizontalGroup:new{ align = "center" }
    local right_w = 0
    if opts.extra_right_text and opts.extra_right_callback then
        local extra_btn = CardButton:new{
            text = opts.extra_right_text,
            width = touch_w,
            height = body_h,
            bordersize = 0,
            radius = 0,
            padding_h = 0,
            font_size = 24,
            bold = true,
            callback = opts.extra_right_callback,
        }
        table.insert(right_slots, extra_btn)
        right_w = right_w + touch_w
    end
    if opts.close_callback then
        local close_btn = CardButton:new{
            text = "✕",
            width = touch_w,
            height = body_h,
            bordersize = 0,
            radius = 0,
            padding_h = 0,
            font_size = 22,
            bold = true,
            callback = opts.close_callback,
        }
        table.insert(right_slots, close_btn)
        right_w = right_w + touch_w
    end
    if right_w == 0 then
        right_slots = HorizontalSpan:new{ width = touch_w }
        right_w = touch_w
    end

    local has_logo = false
    if type(opts.logo_file) == "string" and opts.logo_file ~= "" then
        local f = io.open(opts.logo_file, "rb")
        if f then
            f:close()
            has_logo = true
        end
    end

    local align_left = (not has_left) and opts.align == "left"
    local row
    if has_logo and align_left then
        local left_pad = Widgets.pxW(24)
        local logo_w = opts.logo_width or Widgets.pxW(300)
        local logo_h = opts.logo_height or Widgets.pxH(86)
        local ok_img, logo_widget = pcall(function()
            return ImageWidget:new{
                file = opts.logo_file,
                width = logo_w,
                height = logo_h,
                scale_factor = 0,
            }
        end)
        if ok_img and logo_widget then
            local info_w = math.max(120, width - left_pad - logo_w - right_w - Widgets.pxW(24))
            local info_group = VerticalGroup:new{ align = "right" }
            if opts.title and opts.title ~= "" then
                table.insert(info_group, TextBoxWidget:new{
                    text = opts.title,
                    face = Font:getFace("tfont", opts.title_size or 18),
                    width = info_w,
                    alignment = "right",
                })
            end
            if opts.subtitle and opts.subtitle ~= "" then
                table.insert(info_group, TextBoxWidget:new{
                    text = opts.subtitle,
                    face = Font:getFace("cfont", opts.subtitle_size or 15),
                    width = info_w,
                    alignment = "right",
                })
            end
            row = HorizontalGroup:new{
                align = "center",
                HorizontalSpan:new{ width = left_pad },
                CenterContainer:new{
                    dimen = Geom:new{ w = logo_w, h = body_h },
                    logo_widget,
                },
                HorizontalSpan:new{ width = Widgets.pxW(12) },
                CenterContainer:new{
                    dimen = Geom:new{ w = info_w, h = body_h },
                    info_group,
                },
                HorizontalSpan:new{ width = Widgets.pxW(12) },
                right_slots,
            }
        else
            has_logo = false
        end
    elseif not has_logo and align_left then
        local left_pad = Widgets.pxW(24)
        local title_w = math.max(120, width - left_pad - right_w - Widgets.pxW(12))
        local title_group = VerticalGroup:new{ align = "left" }
        table.insert(title_group, TextBoxWidget:new{
            text = opts.title or "",
            face = Font:getFace("tfont", opts.title_size or 24),
            width = title_w,
            alignment = "left",
        })
        if opts.subtitle and opts.subtitle ~= "" then
            table.insert(title_group, TextBoxWidget:new{
                text = opts.subtitle,
                face = Font:getFace("cfont", opts.subtitle_size or 16),
                width = title_w,
                alignment = "left",
            })
        end
        local title_box = CenterContainer:new{
            dimen = Geom:new{ w = title_w, h = body_h },
            title_group,
        }
        row = HorizontalGroup:new{
            align = "center",
            HorizontalSpan:new{ width = left_pad },
            title_box,
            HorizontalSpan:new{ width = Widgets.pxW(12) },
            right_slots,
        }
    else
        local side_w = math.max(left_w, right_w)
        local title_w = math.max(120, width - side_w * 2 - Widgets.pxW(16))
        if left_w < side_w then
            left_slot = HorizontalGroup:new{
                align = "center",
                left_slot or HorizontalSpan:new{ width = 1 },
                HorizontalSpan:new{ width = side_w - math.max(1, left_w) },
            }
        end
        if right_w < side_w then
            right_slots = HorizontalGroup:new{
                align = "center",
                HorizontalSpan:new{ width = side_w - right_w },
                right_slots,
            }
        end
        local title_group = VerticalGroup:new{ align = "center" }
        table.insert(title_group, TextBoxWidget:new{
            text = opts.title or "",
            face = Font:getFace("tfont", opts.title_size or 20),
            width = title_w,
            alignment = "center",
        })
        if opts.subtitle and opts.subtitle ~= "" then
            table.insert(title_group, TextBoxWidget:new{
                text = opts.subtitle,
                face = Font:getFace("cfont", opts.subtitle_size or 15),
                width = title_w,
                alignment = "center",
            })
        end
        local center_title = CenterContainer:new{
            dimen = Geom:new{ w = title_w, h = body_h },
            title_group,
        }
        row = HorizontalGroup:new{
            align = "center",
            left_slot,
            HorizontalSpan:new{ width = Widgets.pxW(8) },
            center_title,
            HorizontalSpan:new{ width = Widgets.pxW(8) },
            right_slots,
        }
    end

    local bar = VerticalGroup:new{ align = "center" }
    table.insert(bar, FrameContainer:new{
        width = width,
        height = body_h,
        bordersize = 0,
        background = Blitbuffer.COLOR_WHITE,
        padding = 0,
        margin = 0,
        row,
    })
    table.insert(bar, LineWidget:new{
        dimen = Geom:new{ w = width, h = line_h },
        background = Blitbuffer.COLOR_BLACK,
    })
    return bar
end

-- Base para telas em tela cheia com pintura imediata no E-Ink e bloqueio de toques vazados.
Widgets.FullScreenBase = InputContainer:extend{
    covers_fullscreen = true,
    name = "legisbrasil_fullscreen_base",
}

function Widgets.FullScreenBase:init()
    self.dimen = Screen:getSize()
    if Device:isTouchDevice() then
        self.ges_events = {
            Tap = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return self.dimen end,
                },
            },
        }
    end
    if self.buildLayout then
        self:buildLayout()
    end
end

function Widgets.FullScreenBase:onShow()
    UIManager:setDirty(self, function()
        return "flashui", self.dimen
    end)
end

function Widgets.FullScreenBase:onTap()
    return true
end

function Widgets.FullScreenBase:redraw()
    if self.buildLayout then
        self:buildLayout()
    end
    UIManager:setDirty(self, function()
        return "ui", self.dimen
    end)
end

function Widgets.FullScreenBase:onClose()
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    if self.on_close then
        self.on_close()
    end
    return true
end

return Widgets
