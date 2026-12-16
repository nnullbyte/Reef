-- Reef for Hyprland (Lua config, Hyprland 0.57+).
--
-- Load it from your config, e.g. at the end of hyprland.lua or a user file:
--     dofile(os.getenv("HOME") .. "/Documents/Reef/hypr/reef.lua")   -- a checkout
--     dofile("/usr/share/reef/hypr/reef.lua")                          -- the reef-git package
-- Or use the whole config in hypr/config (./install.sh --hypr-config), which loads this file.
-- (`./install.sh --hypr` adds the checkout's line for you.)
--
-- Don't load it while another shell (Caelestia) is running: it starts Reef and takes
-- the same keys. Design values come from tokens.lua, generated from design/tokens.json.

local here = debug.getinfo(1, "S").source:match("^@(.*/)") or "./"
local t = dofile(here .. "tokens.lua")

-- Windows share the cays' rhythm (DESIGN.md §4): gaps_in = space-2, gaps_out = space-4,
-- rounding = radius-lg.
hl.config({
    general = {
        gaps_in  = t.gaps_in,
        gaps_out = t.gaps_out,
    },
    decoration = {
        rounding = t.rounding,
    },
})

-- Reef animates its own surfaces; Hyprland's layer animations would play on top
-- (a slide as the overview or switcher appears, the last frame sliding away as it goes).
hl.layer_rule({ name = "reef", match = { namespace = "^reef-.*" }, no_anim = true })

-- Settings (screens/Settings) floats, centered. Reef sizes it itself (the designed size
-- times the zoom, and again when the zoom changes), so the rule sets no size.
hl.window_rule({
    name   = "reef-settings",
    match  = { class = "^(org\\.quickshell|quickshell)$", title = "^Settings$" },
    float  = true,
    center = true,
})

-- Start the shell. `-n` keeps a second copy from starting on config reload. MALLOC_CONF tunes
-- Quickshell's allocator (jemalloc): few arenas, prompt purging, about 100 MB less resident.
hl.on("hyprland.start", function()
    hl.exec_cmd("env MALLOC_CONF=narenas:1,tcache_max:1024,background_thread:true,dirty_decay_ms:200,muzzy_decay_ms:0 qs -c reef -n -d")
    -- Clipboard history for the Island's Clipboard tab (cliphist + wl-clipboard).
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)

-- Default keybinds (SURFACES.md → Keybinds). Super plus a letter reaches every part of the
-- shell; each fires a Reef global shortcut (reef/modules/Commands.qml). Where Reef and
-- Caelestia's layout meet, Reef's elements won the plain Super keys (Coral is Super+C,
-- the overview Super+O, home Super+H). In Reef's Hyprland config, user/variables.lua can
-- move or free any of them by action:
--     shellKeys = { coral = "SUPER + Y", editMode = false }
-- A list gives one action several keys. `reef doctor` checks for clashes.
local keys = {
    -- Search: a tap of either Super key on its own (see the end of this file), and no key.
    -- shellKeys = { search = "SUPER + F1" } gives it a key instead; false turns the tap off.
    search        = { {} },
    -- Holding either Super key shows the workspaces in the bar until it's let go (Reef
    -- gets the press and the release of this global; a hold doesn't open search).
    superHold     = { { "SUPER + SUPER_L", "SUPER + SUPER_R" } },
    -- Home (the first empty workspace), the overview, edit mode.
    home          = { "SUPER + H" },
    overview      = { { "SUPER + O", "SUPER + Tab" } },
    editMode      = { "SUPER + SHIFT + E" },
    -- The Island and its tabs.
    island        = { "SUPER + I" },
    islandSwap    = { "SUPER + SHIFT + I" },
    clipboard     = { { "SUPER + V", "SUPER + ALT + V" } },
    shelf         = { "SUPER + SHIFT + V" },
    tools         = { "SUPER + T" },
    emoji         = { "SUPER + period" },
    colorPicker   = { "SUPER + SHIFT + P" },
    -- Coral: voice (the chat until voice is set up), and the app.
    coral         = { "SUPER + C" },
    coralApp      = { "SUPER + SHIFT + C" },
    -- Dictation: hold to talk (or tap, then tap again), typed where you are; Shift cancels.
    dictate       = { "SUPER + K" },
    dictateCancel = { "SUPER + SHIFT + K" },
    -- Stop Coral at once while it uses the computer (screens/ComputerUse).
    coralStop     = { "SUPER + SHIFT + Escape" },
    -- The control center, its tiles to customize, Do not disturb.
    controlCenter = { { "SUPER + N", "SUPER + A" } },
    controlCenterEdit = { "CTRL + SUPER + N" },
    dnd           = { "SUPER + SHIFT + N" },
    -- Dive, the game overlay (window grouping is on Super+Alt+G).
    dive          = { "SUPER + G" },
    -- Settings, and its Keyboard & shortcuts page.
    settings      = { "SUPER + comma" },
    shortcuts     = { "SUPER + slash" },
    -- The next keyboard layout (Settings → Keyboard & shortcuts lists them).
    keyboardNext  = { "SUPER + space" },
    -- Hold Alt and press Tab to step through windows; letting go of Alt switches.
    switcher      = { "ALT + Tab", { repeating = true } },
    switcherBack  = { "ALT + SHIFT + Tab", { repeating = true } },
    focusBar      = { "SUPER + B" },
    lock          = { "SUPER + L" },
    sleep         = { "SUPER + SHIFT + L", { locked = true } },
    power         = { { "CTRL + ALT + Delete", "SUPER + Escape" } },
    clearNotifications = { "CTRL + ALT + C", { locked = true } },
    -- Screenshots: the screen, a window, or a region (saved and copied).
    screenshotScreen = { "Print", { locked = true } },
    screenshotWindow = { "ALT + Print" },
    screenshot    = { { "SUPER + SHIFT + S", "SUPER + SHIFT + ALT + S" } },
    -- Recording (again to stop): the screen, with sound, or a region.
    record        = { { "SUPER + R", "CTRL + ALT + R" } },
    recordSound   = { "SUPER + ALT + R" },
    recordRegion  = { "SUPER + SHIFT + ALT + R" },
    -- Volume, brightness and media: Reef changes the level and shows the OSD.
    volumeUp      = { "XF86AudioRaiseVolume", { locked = true, repeating = true } },
    volumeDown    = { "XF86AudioLowerVolume", { locked = true, repeating = true } },
    volumeMute    = { { "XF86AudioMute", "SUPER + SHIFT + M" }, { locked = true } },
    micMute       = { "XF86AudioMicMute", { locked = true } },
    brightnessUp  = { "XF86MonBrightnessUp", { locked = true, repeating = true } },
    brightnessDown = { "XF86MonBrightnessDown", { locked = true, repeating = true } },
    mediaToggle   = { { "XF86AudioPlay", "XF86AudioPause", "CTRL + SUPER + space" }, { locked = true } },
    mediaNext     = { { "XF86AudioNext", "CTRL + SUPER + equal" }, { locked = true } },
    mediaPrevious = { { "XF86AudioPrev", "CTRL + SUPER + minus" }, { locked = true } },
    mediaStop     = { { "XF86AudioStop", "CTRL + SUPER + BackSpace" }, { locked = true } },
}

local vars = package.loaded["reef.vars"]
local over = type(vars) == "table" and type(vars.shellKeys) == "table" and vars.shellKeys or {}

-- In a fixed order, so the same config always binds the same way.
local names = {}
for action in pairs(keys) do names[#names + 1] = action end
table.sort(names)
for _, action in ipairs(names) do
    local b = keys[action]
    local k = b[1]
    if over[action] ~= nil then k = over[action] end
    if type(k) ~= "table" then k = { k } end
    for _, key in ipairs(k) do
        if type(key) == "string" and key:match("%S") then
            hl.bind(key, hl.dsp.global("reef:" .. action), b[2])
        end
    end
end

-- Tapping either Super key on its own opens search. Hyprland reports every key (xkb
-- keycodes: 133 is the left Super, 134 the right); a Super press followed by its release
-- with no other key in between is a tap. (A release bind on SUPER_L never fired next to
-- superHold's press bind on the same key.) Holding Super is superHold's: Reef skips search
-- after a hold, so a long press or a Super-drag doesn't open it.
local super_keys = { [133] = true, [134] = true }
if over.search == nil then
    local alone = false
    hl.on("input.keyboard.key", function(code, _, state)
        if super_keys[code] then
            if state == 1 then
                alone = true
            elseif alone then
                alone = false
                hl.dispatch(hl.dsp.global("reef:search"))
            end
        elseif state == 1 then
            alone = false
        end
    end)
end
