# argon documentation

A clean, zero-dependency Luau interface library for Roblox featuring the `argon` dark aesthetic, supporting both desktop and mobile viewports:
- **Native Tab Categories (`Tab:AddCategory()`)** — organize multiple full sets of two-column sections inside a single tab with an automatic full-width `Category` dropdown at the top that switches between category views cleanly.
- **Smooth center-anchored UI scaling & 1:1 dragging** — smooth sine-interpolated `UIScale` anchored around the window's center (with frozen slider track geometry during drag so scrubbing `UI Scale` never jitters), 1:1 top-bar dragging, bottom-right resize grip (`Resizable = true`), automatic single-column collapse below `420px`, and a draggable floating toggle pill on touch devices (`MobileToggle = true`).
- **Configurable & extensible prebuilt settings generator (`:BuildDefaultSettings()`)** — selectively enable/disable individual controls (`ThemePreset`, `AccentColor`, `NotificationPosition`, `UIScale`, `InfoBannerToggle`, `InfoBannerScale`, `MenuKeybind`, `UnloadButton`, `IncludeInterface`, `IncludeConfig`, `ConfigImportExport`), place the UI-provided `Unload` button inside any custom section (`UnloadSection` or `Section:AddUnloadButton()`), configure the save folder (`Folder`, default `"argon"`) and game-specific scoping (`UniversalConfigs = false` by default), and append custom widgets directly onto the returned `Interface`, `Configuration`, `ImportExport`, and `UnloadSection` sections.
- **Draggable Info Banner (`argon:CreateInfoBanner()` / `argon:CreateInfoBar()`)** — defined beveled banner with 2px top accent bar, bold primary window name by default (`BoldName = true`, toggleable via `InfoBanner:SetBoldName(bool)`), larger default readability (`TextSize = 14`), smooth scale adjustment (`InfoBanner:SetScale(scale)` / `argon:SetInfoBannerScale(scale)` + built-in `Info Banner Scale` slider in settings), its own independent `Subtext`, customizable item ordering (`Order`), info-banner-specific `Name` override (defaulting to the primary window's name), live `FPS` counter (default `true`, with dynamic green/yellow/red coloring enabled by default via `ColorFPS = true`), live `Ping` readout (default `true`, with dynamic green/yellow/red coloring enabled by default via `ColorPing = true`), and a dynamic `Version` token (default `false`) that automatically tracks global `Version` / `getgenv().Version` / `_G.Version` overrides or falls back to `argon.Version`.
- **Modal message boxes, executor compatibility warnings, buttons, text inputs, theme presets, and JSON config persistence.**

---

## Quick Start

```luau
local argon = loadfile("argon.luau")() -- or require(path.to.argon) -- can also use loadstring()

local Window = argon:CreateWindow({
	Title                = "argon",
	Subtext              = "Counter Blox  ~  uid: 11706232031", -- general-purpose subtext (game name, UID, expiry, status, etc.)
	Size                 = UDim2.fromOffset(555, 620),          -- supports both UDim2.fromOffset and UDim2.new scale/offset
	MinSize              = Vector2.new(340, 320),
	ToggleKey            = Enum.KeyCode.RightShift,            -- toggles window even while the Roblox Esc pause menu is open (ignored only while typing in a TextBox)
	Theme                = "Argon",    -- "Argon" | "Crimson" | "Emerald" | "Ice" | custom table
	Folder               = "argon",    -- root folder for saved configs (default: "argon")
	UniversalConfigs     = false,      -- false (default) = game-specific configs (<Folder>/configs/<GameId>/), true = shared across all games
	Resizable            = true,       -- bottom-right corner drag resize (mouse & touch)
	MobileToggle         = nil,        -- nil = auto-show draggable pill on touch devices, true = always show
	AutoScale            = true,                               -- automatically scales UI down on small screens
	NotificationPosition = "TopRight",                         -- default screen anchor for notifications
	CheckExecutor        = true,                               -- (default: true) checks library & RequiredFunctions immediately on CreateWindow
	RequiredFunctions    = { "Drawing.new", "hookmetamethod" }, -- optional extra functions to verify on window creation
})

-- Update Title or Subtext dynamically at runtime:
Window:SetTitle("argon")
Window:SetSubtext("PlaceId: " .. tostring(game.PlaceId))
-- Or update both at once:
Window:SetMetadata("argon", "operation one - v1.34395")

local CombatTab   = Window:AddTab("Combat")
local VisualsTab  = Window:AddTab("Visuals")
local SkinsTab    = Window:AddTab("Skins")
local SettingsTab = Window:AddTab("settings")

VisualsTab:Select()

-- Delete a tab at any time (via the tab object or by name on the window):
SkinsTab:Delete()               -- or SkinsTab:Remove() / SkinsTab:Destroy()
Window:DeleteTab("Combat")      -- or Window:RemoveTab(CombatTab)
```

---

## Component API

### 1. Sections & Tab Categories
Each tab contains a two-column scrollable layout (`"Left"` and `"Right"`) that collapses cleanly to a single column if the window is resized narrow. `AddSection` accepts either `(title, side)` arguments or a table `{ Title = "...", Side = "Left" | "Right" }`:

```luau
local PlayersGroup  = VisualsTab:AddSection("Players", "Left")
local SettingsGroup = VisualsTab:AddSection({ Title = "Settings", Side = "Right" })
```

#### Tab Categories (`Tab:AddCategory()`)
You can split a single tab into multiple sub-pages (e.g. `"Aim"`, `"Weapons"`, `"Anti-aim"` inside `CombatTab`). When two or more categories are added to a tab (or when `alwaysShowBar = true` is passed as the 2nd argument to `AddCategory`), a full-width **Category** dropdown appears at the top of the tab. Selecting a category hides the previous category's sections and displays the new category's sections in place:

```luau
local AimCategory     = CombatTab:AddCategory("Aim")
local WeaponsCategory = CombatTab:AddCategory("Weapons")
local AntiAimCategory = CombatTab:AddCategory("Anti-aim")

-- Add sections to each category using the exact same :AddSection(title, side) API:
local AimbotSection      = AimCategory:AddSection("Aimbot", "Left")
local SilentAimSection   = AimCategory:AddSection("Silent aim", "Right")

local WeaponCtrlSection  = WeaponsCategory:AddSection("Weapon control", "Left")
local PenetrationSection = WeaponsCategory:AddSection("Penetration", "Right")

-- Switch or delete categories programmatically at any time:
WeaponsCategory:Select()            -- or CombatTab:SelectCategory("Weapons")
AntiAimCategory:Delete()            -- or CombatTab:DeleteCategory("Anti-aim")
```

### 2. Toggles (with Dual Color Pickers & Keybind Chaining)
Toggles render an 8x8 beveled checkbox and use the full width of the section by default, dynamically reserving right-side space only when one or two color pickers or a keybind pill are chained onto the row.

```luau
local BoxToggle = PlayersGroup:AddToggle({
	Name     = "Box",
	Flag     = "esp_box",
	Default  = true,
	Callback = function(enabled: boolean)
		print("Box ESP:", enabled)
	end,
})

BoxToggle:AddColorPicker({
	Flag     = "esp_box_primary",
	Default  = Color3.fromRGB(240, 240, 245),
	Title    = "Primary Color",
	Callback = function(color: Color3, alpha: number) end,
}):AddColorPicker({
	Flag     = "esp_box_secondary",
	Default  = Color3.fromRGB(148, 136, 198),
	Title    = "Outline Color",
	Callback = function(color: Color3, alpha: number) end,
})

BoxToggle:AddKeybind({
	Flag    = "esp_box_key",
	Default = Enum.KeyCode.V,
	Mode    = "Toggle", -- "Toggle" | "Hold" | "Always"
})
```

### 3. Sliders (`-` Track `+` with Edge-Safe Inline Value)
Sliders render `-` and `+` step buttons on either end of the track and anchor the numeric value directly to the active fill tip, automatically shifting alignment at `0%` and `100%` so the text never touches `-` or `+`. Track geometry is snapshotted on pointer-down so live UI scaling never causes feedback jitter while scrubbing.

```luau
local DistSlider = SettingsGroup:AddSlider({
	Name     = "Max distance",
	Flag     = "esp_max_distance",
	Min      = 100,
	Max      = 5000,
	Default  = 1600,
	Decimals = 0,       -- set to 1 or 2 for float sliders (e.g. Clock Time 3.4, Saturation 0.86)
	Suffix   = "",
	Callback = function(value: number)
		print("Max distance:", value)
	end,
})

DistSlider:SetValue(2000)
```

### 4. Dropdowns (Single & Multi-Select)
Multi-select dropdowns include mini checkboxes per option, a top action strip (`All`, `Clear`, `Done x`), and dismiss automatically when clicking/tapping anywhere outside the popup, pressing `Esc`, or scrolling the page.

```luau
-- Single-select dropdown
PlayersGroup:AddDropdown({
	Name     = "Chams style",
	Flag     = "esp_chams_style",
	Options  = { "ForceField", "Neon", "Flat", "Glass" },
	Default  = "ForceField",
	Callback = function(selected: string)
		print("Selected style:", selected)
	end,
})

-- Multi-select dropdown
SettingsGroup:AddDropdown({
	Name     = "Checks",
	Flag     = "esp_checks",
	Multi    = true,
	Options  = { "Team check", "Distance check", "Visible check", "Alive check" },
	Default  = { "Team check", "Distance check", "Visible check" },
	Callback = function(activeList: { string })
		print("Active checks:", table.concat(activeList, ", "))
	end,
})
```

### 5. Standalone Color Picker Rows
For rows that have no checkbox (such as `Ambient`, `Outdoor Ambient`, `Fog Color`, or `Tracers -> Color`):

```luau
WorldGroup:AddColorPicker({
	Name     = "Ambient",
	Flag     = "world_ambient",
	Default  = Color3.fromRGB(58, 58, 64),
	Callback = function(color: Color3, alpha: number)
		game:GetService("Lighting").Ambient = color
	end,
})
```

### 6. Buttons, Text Inputs, Labels, Dividers & Control Methods

```luau
local ResetBtn = PlayersGroup:AddButton({
	Name        = "Reset ESP",
	Confirm     = true,
	ConfirmText = "Click again to confirm",
	Callback    = function()
		print("Confirmed!")
	end,
})
ResetBtn:SetText("Reset All ESP")

-- Place the UI-provided Unload button directly inside any section:
PlayersGroup:AddUnloadButton({
	Name        = "Unload",
	Confirm     = true,
	ConfirmText = "Confirm Unload?",
	Callback    = function()
		argon:Unload()
	end,
})

local SubtextInput = PlayersGroup:AddInput({
	Name        = "Window Subtext",
	Flag        = "custom_subtext",
	Default     = "uid: 11706232031",
	Placeholder = "Enter subtext...",
	Callback    = function(text: string)
		Window:SetSubtext(text)
	end,
})

local StatusLabel = PlayersGroup:AddLabel("Static status row")
StatusLabel:SetText("Updated status row")

PlayersGroup:AddDivider()
```

#### Accessing Flags & Control Objects (`argon.Flags` & `argon.Items`)
Every control configured with a `Flag` stores its live value in `argon.Flags[flag]` and its controller in `argon.Items[flag]`:
- **Toggle**: `:SetValue(bool)`, `:GetValue() -> boolean`
- **Slider**: `:SetValue(number)`, `:GetValue() -> number`
- **Dropdown**: `:SetValue(string | { string })`, `:GetValue()`, `:SetOptions({ string })`
- **ColorPicker**: `:SetValue(Color3, alpha?)`, `:GetValue() -> (Color3, number)`
- **Keybind**: `:SetValue(Enum.KeyCode | Enum.UserInputType)`, `:GetValue()`
- **Input**: `:SetValue(string)`, `:GetValue() -> string`
- **Button / Label**: `:SetText(string)`

### 7. Notifications (Per-Call Position & Configurable Default)
Notifications support six screen anchors (case-insensitive):
- `"TopRight"` / `"topright"` / `"tr"` *(initial default)*
- `"TopLeft"` / `"topleft"` / `"tl"`
- `"BottomRight"` / `"bottomright"` / `"br"`
- `"BottomLeft"` / `"bottomleft"` / `"bl"`
- `"TopCenter"` / `"topcenter"` / `"tc"`
- `"BottomCenter"` / `"bottomcenter"` / `"bc"`

If `Position` is omitted in `argon:Notify(...)`, it uses `argon.NotificationPosition`. You can change that default at any time via `argon:SetNotificationPosition(...)`, `CreateWindow({ NotificationPosition = ... })`, or the built-in Settings tab dropdown.

```luau
-- 1. Change the global default notification position
argon:SetNotificationPosition("BottomLeft")

-- 2. Send a notification using the active default position ("BottomLeft")
argon:Notify({
	Title    = "argon",
	Content  = "Uses the current default position.",
	Duration = 4,
})

-- Shorthand string call (also uses default, or accepts an optional 2nd position argument)
argon:Notify("Quick message using default anchor")
argon:Notify("Quick message forced to TopLeft", "topleft")

-- 3. Override position for a specific notification call without changing the default
argon:Notify({
	Title    = "Alert",
	Content  = "Appears in TopLeft even though default is BottomLeft.",
	Duration = 4,
	Position = "topleft",
	Color    = argon.Theme.Warning,
})
```

### 8. Modal Message Boxes & Executor Compatibility Warnings

`argon:CreateWindow(...)` automatically checks its required executor functions (`gethui`, `cloneref`, `isfile`, `isfolder`, `makefolder`, `writefile`, `readfile`, `listfiles`, `delfile`) plus any extra functions in `argon.RequiredFunctions` or `RequiredFunctions = { ... }` by default (`CheckExecutor` defaults to `true`).

Instead of merely checking whether a global exists, `argon` runs **live functional probes** to verify that each function actually works at runtime (for example: round-trip directory and file creation/reading/listing/deletion for filesystem functions, instance creation & removal for `Drawing.new` / `isrenderobj` / `getrenderproperty` / `setrenderproperty`, real signal firing for `getconnections` / `firesignal`, real closure hooking for `hookfunction` / `newcclosure`, real upvalue & constant inspection for `debug.*`, real metatable reading/writing for `getrawmetatable` / `setrawmetatable` / `setreadonly`, and live table scanning for `getgc` / `filtergc`). You can also register custom functional probes via `argon:RegisterFunctionProbe(name, probeFn)`.

You can also trigger the executor warning dialog manually with `argon:ExecutorWarning(...)` (or `Window:ExecutorWarning(...)`) or test a list of functions dynamically with `argon:CheckExecutor(...)` (or `Window:CheckExecutor(...)`):

```luau
-- 1. Manually display an Executor Warning dialog for specific functions
argon:ExecutorWarning({
	Title        = "Executor Compatibility Warning",
	Feature      = "Silent Aim & ESP",
	Functions    = { "hookmetamethod", "getrawmetatable", "Drawing.new" },
	UnloadOption = true, -- adds a red "Unload" button next to "Continue"
	ContinueText = "Continue Anyway",
	OnContinue   = function()
		print("User continued despite missing functions")
	end,
})

-- Or pass a simple array of unsupported function names:
argon:ExecutorWarning({ "hookfunction", "getconnections" })

-- 2. Test a list of functions in the current executor environment and ONLY show the warning modal if any are missing:
local allSupported, missingList = argon:CheckExecutor({
	"hookmetamethod",
	"Drawing.new",
	"debug.getupvalue",
}, {
	Feature      = "Combat Hooks",
	UnloadOption = true,
})

-- 3. General-purpose Modal Message Box
argon:MessageBox({
	Title   = "Overwrite Config",
	Content = "Are you sure you want to overwrite the 'default' configuration?",
	Buttons = {
		{
			Text     = "Overwrite",
			Primary  = true,
			Callback = function()
				argon:SaveConfig("default")
			end,
		},
		{
			Text    = "Cancel",
			Primary = false,
		},
	},
})
```

### 9. Configurable & Extensible Settings Generator (`:BuildDefaultSettings()`)
`Tab:BuildDefaultSettings(options?)` accepts an optional configuration table so you can choose which sections and individual controls to include, customize their titles and column sides, choose where the UI-provided **Unload** button goes, configure the config folder and game-specific scoping, and append your own widgets to the returned `Interface`, `Configuration`, `ImportExport`, and `UnloadSection` sections.

#### Config Folder & Game-Specific Scoping (`Folder` & `UniversalConfigs`)
- **`Folder`** (default `"argon"`): sets the root directory where configs and preferences are stored. Can be set via `CreateWindow({ Folder = "myhub" })`, `BuildDefaultSettings({ Folder = "myhub" })`, or `argon:SetFolder("myhub")`.
- **`UniversalConfigs`** (default `false`): by default, configs are **game-specific** and stored under `<Folder>/configs/<GameId>/<name>.json` (with `<Folder>/configs/<GameId>/preferences.json`). Set `UniversalConfigs = true` on `CreateWindow`, `BuildDefaultSettings`, or via `argon:SetUniversalConfigs(true)` to share configs across all games under `<Folder>/configs/<name>.json`.

When `IncludeConfig` is enabled (default `true`), the `Configuration` section always includes:
- **Config name** input & **Saved configs** dropdown
- **Save config**, **Load config**, **Rename config**, and **Delete config** buttons
- **Config autosave** and **Config autoload** toggles

When `ConfigImportExport` is enabled (default `true`), an **Import and export** section is also created with **Paste config JSON**, **Import**, and **Export to clipboard** controls.

#### Choosing Where the Unload Button Goes (`UnloadSection` & `Section:AddUnloadButton()`)
By default (`UnloadButton = true`), the UI-provided **Unload** button is placed at the bottom of the `Interface` section. You can place it in any custom section instead:
1. Pass `UnloadSection = "My Hub"` (a section title string, optionally paired with `UnloadSide = "Right"`) or `UnloadSection = existingSectionObj` to `:BuildDefaultSettings(...)`. Any labels or buttons added to `BuiltSettings.UnloadSection` automatically appear above the **Unload** button.
2. Or call `customSection:AddUnloadButton({ Confirm = true, Callback = function() ... end })` directly on any section (with `UnloadButton = false` in `:BuildDefaultSettings`).

```luau
local BuiltSettings = SettingsTab:BuildDefaultSettings({
	Folder               = "argon",             -- config folder name (default: "argon")
	UniversalConfigs     = false,               -- false = game-specific configs by default, true = universal across games
	IncludeInterface     = true,                -- build the Interface section (default: true)
	IncludeConfig        = true,                -- build the Configuration section with Save/Load/Rename/Delete/Autosave/Autoload (default: true)
	ConfigImportExport   = true,                -- build the Import and export JSON section (default: true)
	InterfaceTitle       = "Interface",         -- custom header for Interface section
	InterfaceSide        = "Right",             -- "Left" | "Right"
	ConfigTitle          = "Configurations",    -- custom header for Configuration section
	ConfigSide           = "Left",              -- "Left" | "Right"
	ImportExportTitle    = "Import and export", -- custom header for Import/Export JSON section
	ImportExportSide     = "Left",              -- "Left" | "Right"
	ThemePreset          = true,                -- include Theme preset dropdown (default: true)
	AccentColor          = true,                -- include Accent color picker (default: true)
	NotificationPosition = true,                -- include Notification position dropdown (default: true)
	UIScale              = true,                -- include smooth UI Scale slider (default: true)
	InfoBannerToggle     = true,                -- include Info Banner visibility toggle (default: true)
	InfoBannerScale      = true,                -- include smooth Info Banner Scale slider (default: true)
	MenuKeybind          = true,                -- include Menu toggle keybind (default: true)
	UnloadButton         = true,                -- include UI-provided Unload button (default: true)
	UnloadSection        = "Noic Hub",          -- optional section title string or Section object to host the Unload button
	UnloadSide           = "Right",             -- column side when UnloadSection is a section title string
	UnloadText           = "Unload",            -- button label (default: "Unload")
	UnloadConfirm        = true,                -- require two-click confirmation on Unload (default: true)
	UnloadCallback       = function()           -- optional custom callback for Unload (defaults to argon:Unload())
		argon:Unload()
	end,
})

-- Add script-specific items to the custom UnloadSection (they automatically appear above the Unload button):
if BuiltSettings.UnloadSection then
	BuiltSettings.UnloadSection:AddLabel("Noic hub · BloxStrike")
	BuiltSettings.UnloadSection:AddButton({
		Name     = "Copy diagnostics",
		Callback = function() end,
	})
end

-- Append custom controls directly to the prebuilt Configuration, ImportExport, or Interface sections:
if BuiltSettings.Configuration then
	BuiltSettings.Configuration:AddDivider()
	BuiltSettings.Configuration:AddToggle({
		Name     = "Notification on config save",
		Flag     = "notify_on_save",
		Default  = true,
		Callback = function(state) end,
	})
end
```

You can also invoke configuration methods directly:
```luau
argon:SetFolder("argon")
argon:SetUniversalConfigs(false)
local configDir = argon:GetConfigDirectory() -- "<Folder>/configs/<GameId>" (or "<Folder>/configs" when UniversalConfigs = true)
local prefPath  = argon:GetPreferencesPath()
local savedList = argon:ListConfigs()
argon:SaveConfig("legit")
argon:LoadConfig("legit")
argon:RenameConfig("legit", "semi_rage")
argon:DeleteConfig("semi_rage")
argon:SavePreferences()
argon:LoadPreferences()
local json = argon:GetConfigJSON()
argon:LoadConfigJSON(json)
argon:ExportConfigToClipboard()
```

`:BuildDefaultSettings()` returns `{ Interface, Configuration, ImportExport, UnloadSection, Controls }`, where `Controls` provides direct references to `ThemePreset`, `AccentColor`, `NotificationPosition`, `UIScale`, `InfoBannerToggle`, `InfoBannerScale`, `MenuKeybind`, `UnloadButton`, `ConfigName`, `SavedConfigs`, `SaveButton`, `LoadButton`, `RenameButton`, `DeleteButton`, `AutoSave`, `AutoLoad`, `ConfigJSON`, `ImportJSONButton`, and `ExportJSONButton`.

### 10. Draggable Info Banner (`argon:CreateInfoBanner()` / `argon:CreateInfoBar()`)
Create a draggable, defined beveled info banner (`<b>argon</b> - developer - 224 fps - 42ms`) with a 2px top accent bar, bold primary name by default, and configurable scaling.

#### Default Options & Item Order
By default, items are ordered as **`{ "Name", "Subtext", "Version", "FPS", "Ping", "Time" }`**, placing `Subtext` second immediately after the primary window name (`Name`):
- **Primary Window Name (`"Name"`, 1st by default, default `true`, bold by default via `BoldName = true`)** — automatically displays and tracks the primary window's `Title` in bold (`<b>...</b>`). You can toggle bolding via `BoldName = false` or `InfoBanner:SetBoldName(false)` (or globally via `argon:SetInfoBannerBoldName(false)`), and you can override the name **only for the info banner** (leaving the window title unchanged) by passing `Name = "..."` or calling `InfoBanner:SetName("...")` (pass `nil` or `""` to revert to tracking the window's title).
- **Info Banner Subtext (`"Subtext"`, 2nd by default, default `true` when `Subtext` is provided)** — displays the info banner's own independent secondary text right after the primary name (e.g. `"BloxStrike"`, `"developer"`, `"uid: 11706232031"`, etc.).
- **FPS (`"FPS"`, default `true`, dynamic color `ColorFPS` default `true`)** — live smoothed frame-rate readout (`224 fps`) that automatically interpolates its color between green (`>= 60 fps`), amber (`~35 fps`), and red (`<= 18 fps`). Can be toggled via `ColorFPS = false` or `InfoBanner:SetColorFPS(false)`.
- **Ping (`"Ping"`, default `true`, dynamic color `ColorPing` default `true`)** — live network data ping readout (`42ms`) that automatically interpolates its color between green (`<= 55ms`), amber (`~120ms`), and red (`>= 200ms`). Can be toggled via `ColorPing = false` or `InfoBanner:SetColorPing(false)`.
- **Version (`"Version"`, default `false`)** — dynamically resolves the active version on every tick in this priority order:
  1. An explicit info-banner override set via `InfoBanner:SetVersion("2.0")` or `Version = "2.0"`.
  2. A global variable set by your script: `getgenv().Version`, `getgenv().ARGON_VERSION`, `_G.Version`, `_G.ARGON_VERSION`, or `shared.Version`.
  3. The UI library version `argon.Version` (default `"1.5.0"`).
  *(If your script overwrites `getgenv().Version = "3.1.0"`, `_G.Version = "3.1.0"`, or `argon.Version = "3.1.0"` at runtime, the info banner updates automatically!)*
- **Scale / Size (`Scale`, default `1.0`)** — configurable at creation (`Scale = 1.2`), via `InfoBanner:SetScale(1.2)` (or `:SetSize(1.2)`), globally via `argon:SetInfoBannerScale(1.2)`, or interactively via the **Info Banner Scale** slider in `:BuildDefaultSettings()`.
- **Optional Extra Tokens** — `"Time"` (default `false`, e.g. `19:50:12`), plus any custom tokens added via `Items` or `InfoBanner:SetItem(key, valueOrFn)`.

```luau
-- Only Subtext is needed when using the defaults (ShowName = true, BoldName = true, ShowFPS = true, ColorFPS = true, ShowPing = true, ColorPing = true, ShowVersion = false):
local InfoBanner = argon:CreateInfoBanner({
	Subtext   = "developer",
	BoldName  = true, -- default: true (renders primary window name in bold)
	ColorPing = true, -- default: true (colors ping green/amber/red based on latency)
	ColorFPS  = true, -- default: true (colors FPS green/amber/red based on frame rate)
	Scale     = 1.0,  -- optional initial scale (0.6 to 2.0)
})

-- Grab the active Info Banner object from anywhere in your script:
local activeBanner = argon:GetInfoBanner()   -- or Window:GetInfoBanner() / argon.InfoBanner

-- Toggle dynamic Ping / FPS coloring or bold primary name at runtime:
InfoBanner:SetColorPing(true)       -- or argon:SetInfoBannerColorPing(true)
InfoBanner:SetColorFPS(true)        -- or argon:SetInfoBannerColorFPS(true)
InfoBanner:SetBoldName(false)       -- or argon:SetInfoBannerBoldName(false)

-- Change the Info Banner size/scale programmatically (smoothly tweens unless instant = true):
InfoBanner:SetScale(1.25)           -- or InfoBanner:SetSize(1.25)
argon:SetInfoBannerScale(1.25)      -- updates all active info banners

-- Change the display name ONLY on the info banner (does not change the Window title):
InfoBanner:SetName("argon.vip")
-- Revert back to tracking the Primary Window Name:
InfoBanner:SetName(nil)

-- Update the info banner's own subtext:
InfoBanner:SetSubtext("developer - uid: 11706232031")

-- Enable or disable individual items:
InfoBanner:SetEnabled("Version", true)
InfoBanner:SetEnabled("FPS", true)
InfoBanner:SetEnabled("Ping", true)
InfoBanner:SetEnabled("Time", true)

-- Dynamically update the version via global variable or argon.Version:
_G.Version = "2.4.0"        -- or getgenv().Version = "2.4.0" or argon.Version = "2.4.0"

-- Reorder items in any sequence at runtime:
InfoBanner:SetOrder({ "Name", "Version", "FPS", "Ping", "Subtext" })

-- Add a custom dynamic token and include it in the order:
InfoBanner:SetItem("Place", function()
	return "place: " .. tostring(game.PlaceId)
end)
InfoBanner:SetOrder({ "Name", "Subtext", "Version", "FPS", "Ping", "Place" })

-- Show / hide / refresh / destroy:
InfoBanner:SetVisible(true)         -- or argon:SetInfoBannerVisible(true)
InfoBanner:Toggle()
InfoBanner:Refresh()
InfoBanner:Destroy()
```

---

### 11. Window & Library Methods Reference

| Method | Description |
| :--- | :--- |
| `Window:SetTitle(title)` | Updates the primary window title and refreshes any active Info Banners tracking the window name. |
| `Window:SetSubtext(subtext)` | Updates the window header's secondary subtext. |
| `Window:SetMetadata(title, subtext)` | Updates both the window title and window subtext at once. |
| `Window:SetVisible(visible)` | Shows or hides the window and closes any active popups when hiding. |
| `Window:Toggle()` | Toggles window visibility. |
| `Window:AddTab(name)` | Creates and returns a new `Tab` object. |
| `Window:SelectTab(tabOrName)` | Switches to the specified tab by reference or name. |
| `Window:DeleteTab(tabOrName)` | Removes the tab and its page (aliases: `Window:RemoveTab()`, `Tab:Delete()`, `Tab:Remove()`, `Tab:Destroy()`). |
| `argon:GetInfoBanner(index?)` | Returns the active `InfoBanner` controller (or the banner at `index`; aliases: `Window:GetInfoBanner()`, `argon:GetInfoBar()`, `argon.InfoBanner`). |
| `argon:RegisterFunctionProbe(name, fn)` | Registers a custom runtime verification probe for `argon:CheckExecutor()`. |
| `argon:SetTheme(presetOrTable)` | Applies a built-in theme preset (`"Argon"`, `"Crimson"`, `"Emerald"`, `"Ice"`) or a partial `Color3` override table. |
| `argon:SetScale(scale, instant?)` | Smoothly scales the window and popups around the window center (`0.55` to `1.5`). |
| `argon:SetInfoBannerScale(scale, instant?)` | Smoothly scales all active Info Banners (`0.6` to `2.0`). |
| `argon:SetInfoBannerVisible(visible)` | Shows or hides all active Info Banners. |
| `argon:SetInfoBannerBoldName(bold)` | Enables or disables bold primary window names across active Info Banners. |
| `argon:SetInfoBannerColorPing(enabled)` | Enables or disables dynamic latency coloring on Ping across active Info Banners. |
| `argon:SetInfoBannerColorFPS(enabled)` | Enables or disables dynamic frame-rate coloring on FPS across active Info Banners. |
| `argon:SetFolder(folderName)` | Sets the root directory used for saving configs and preferences (default `"argon"`). |
| `argon:SetUniversalConfigs(enabled)` | When `false` (default), scopes configs per game under `<Folder>/configs/<GameId>/`; when `true`, shares configs under `<Folder>/configs/`. |
| `argon:Unload()` | Disconnects all library connections, closes popups, and destroys the UI host. |
