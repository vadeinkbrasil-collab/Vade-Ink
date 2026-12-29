local WidgetContainer = require("ui/widget/container/widgetcontainer")
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local _ = require("gettext")

local Storage = require("legisbrasil_storage")
local UI = require("legisbrasil_ui")

local LegisBrasil = WidgetContainer:extend{
    name = "legisbrasil",
}

function LegisBrasil:init()
    self.storage = Storage.new(self.path)
    self.ui_controller = UI.new(self.storage)
    if self.ui and self.ui.menu and self.ui.menu.registerToMainMenu then
        self.ui.menu:registerToMainMenu(self)
    end
end

function LegisBrasil:addToMainMenu(menu_items)
    menu_items.legisbrasil = {
        text = _("LegisBrasil"),
        sorting_hint = "tools",
        callback = function(touchmenu_instance)
            if touchmenu_instance and touchmenu_instance.closeMenu then
                touchmenu_instance:closeMenu()
            elseif self.ui and self.ui.menu and self.ui.menu.onCloseAllMenus then
                self.ui.menu:onCloseAllMenus()
            end
            local ok, err = pcall(function()
                if not self.storage then
                    self.storage = Storage.new(self.path)
                    self.ui_controller = UI.new(self.storage)
                else
                    self.storage:reload()
                end
                self.ui_controller:showHome()
            end)
            if not ok then
                UIManager:show(InfoMessage:new{
                    text = _("O LegisBrasil encontrou um erro ao abrir a tela inicial.") ..
                        "\n\n" .. Storage.asText(err),
                })
            end
        end,
    }
end

function LegisBrasil:onFlushSettings()
    if self.storage then
        self.storage:flush()
    end
end

return LegisBrasil
