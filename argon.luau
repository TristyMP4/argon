if shared.argon then
	pcall(function()
		shared.argon:Unload()
	end)
end

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")
local TweenService     = game:GetService("TweenService")
local HttpService      = game:GetService("HttpService")
local TextService      = game:GetService("TextService")
local CoreGui          = game:GetService("CoreGui")
local Workspace        = game:GetService("Workspace")
local Stats            = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer

local cloneref   = (getfenv() :: any).cloneref
local gethui     = (getfenv() :: any).gethui
local getgenv    = (getfenv() :: any).getgenv
local isfile     = (getfenv() :: any).isfile
local isfolder   = (getfenv() :: any).isfolder
local makefolder = (getfenv() :: any).makefolder
local writefile  = (getfenv() :: any).writefile
local readfile   = (getfenv() :: any).readfile
local listfiles  = (getfenv() :: any).listfiles
local delfile    = (getfenv() :: any).delfile
local setclipboard = (getfenv() :: any).setclipboard

local LibraryExecutorFunctions = {
	"gethui",
	"cloneref",
	"isfile",
	"isfolder",
	"makefolder",
	"writefile",
	"readfile",
	"listfiles",
	"delfile",
}

local FileSystemFunctions = {
	"isfile",
	"isfolder",
	"makefolder",
	"writefile",
	"readfile",
	"listfiles",
	"delfile",
}

local function ResolveRawGlobal(path: string): any
	local roots = {}
	if type(getgenv) == "function" then
		local ok, genv = pcall(getgenv)
		if ok and type(genv) == "table" then
			table.insert(roots, genv)
		end
	end
	table.insert(roots, getfenv())
	table.insert(roots, _G)

	for _, root in ipairs(roots) do
		local cur: any = root
		local found = true
		for segment in path:gmatch("[^%.]+") do
			if type(cur) == "table" and cur[segment] ~= nil then
				cur = cur[segment]
			else
				found = false
				break
			end
		end
		if found and cur ~= nil then
			return cur
		end
	end
	return nil
end

local ProbeCache: { [string]: boolean } = {}
local PROBE_DIR  = "__argon_exec_probe"
local PROBE_FILE = "__argon_exec_probe/probe.tmp"

local function CleanupProbeArtifacts()
	local delfileFn = ResolveRawGlobal("delfile")
	local isfileFn = ResolveRawGlobal("isfile")
	if type(delfileFn) == "function" and type(isfileFn) == "function" then
		pcall(function()
			if isfileFn(PROBE_FILE) then
				delfileFn(PROBE_FILE)
			end
		end)
	end
	local delfolderFn = ResolveRawGlobal("delfolder")
	local isfolderFn = ResolveRawGlobal("isfolder")
	if type(delfolderFn) == "function" and type(isfolderFn) == "function" then
		pcall(function()
			if isfolderFn(PROBE_DIR) then
				delfolderFn(PROBE_DIR)
			end
		end)
	end
end

local function EnsureProbeFolder(): boolean
	local isfolderFn = ResolveRawGlobal("isfolder")
	local makefolderFn = ResolveRawGlobal("makefolder")
	if type(isfolderFn) ~= "function" or type(makefolderFn) ~= "function" then
		return false
	end
	if not isfolderFn(PROBE_DIR) then
		makefolderFn(PROBE_DIR)
	end
	return isfolderFn(PROBE_DIR) == true
end

local FunctionalProbes: { [string]: (fn: any) -> () } = {
	gethui = function(fn)
		local res = fn()
		assert(typeof(res) == "Instance", "gethui did not return an Instance")
	end,
	cloneref = function(fn)
		local res = fn(game)
		assert(typeof(res) == "Instance" and res.ClassName == "DataModel", "cloneref failed")
	end,
	compareinstances = function(fn)
		local cref = ResolveRawGlobal("cloneref")
		local target = type(cref) == "function" and cref(game) or game
		assert(fn(game, target) == true, "compareinstances failed")
	end,
	isfolder = function(fn)
		local res = fn("__argon_nonexistent_dir_99999")
		assert(type(res) == "boolean", "isfolder did not return a boolean")
	end,
	makefolder = function(fn)
		local isfolderFn = ResolveRawGlobal("isfolder")
		assert(type(isfolderFn) == "function", "isfolder required to verify makefolder")
		if not isfolderFn(PROBE_DIR) then
			fn(PROBE_DIR)
		end
		assert(isfolderFn(PROBE_DIR) == true, "makefolder did not create directory")
		CleanupProbeArtifacts()
	end,
	delfolder = function(fn)
		local isfolderFn = ResolveRawGlobal("isfolder")
		local makefolderFn = ResolveRawGlobal("makefolder")
		assert(type(isfolderFn) == "function" and type(makefolderFn) == "function", "isfolder/makefolder required")
		local tempDir = PROBE_DIR .. "_del"
		if not isfolderFn(tempDir) then
			makefolderFn(tempDir)
		end
		assert(isfolderFn(tempDir) == true, "failed to stage folder for delfolder")
		fn(tempDir)
		assert(isfolderFn(tempDir) == false, "delfolder did not remove folder")
	end,
	isfile = function(fn)
		local res = fn("__argon_nonexistent_file_99999.tmp")
		assert(type(res) == "boolean", "isfile did not return a boolean")
	end,
	writefile = function(fn)
		assert(EnsureProbeFolder(), "probe folder unavailable")
		local isfileFn = ResolveRawGlobal("isfile")
		local readfileFn = ResolveRawGlobal("readfile")
		fn(PROBE_FILE, "argon_probe_ok")
		if type(isfileFn) == "function" then
			assert(isfileFn(PROBE_FILE) == true, "writefile did not create file")
		end
		if type(readfileFn) == "function" then
			assert(readfileFn(PROBE_FILE) == "argon_probe_ok", "writefile content mismatch")
		end
		CleanupProbeArtifacts()
	end,
	readfile = function(fn)
		assert(EnsureProbeFolder(), "probe folder unavailable")
		local writefileFn = ResolveRawGlobal("writefile")
		assert(type(writefileFn) == "function", "writefile required to verify readfile")
		writefileFn(PROBE_FILE, "argon_read_ok")
		local content = fn(PROBE_FILE)
		CleanupProbeArtifacts()
		assert(content == "argon_read_ok", "readfile returned unexpected content")
	end,
	appendfile = function(fn)
		assert(EnsureProbeFolder(), "probe folder unavailable")
		local writefileFn = ResolveRawGlobal("writefile")
		local readfileFn = ResolveRawGlobal("readfile")
		assert(type(writefileFn) == "function" and type(readfileFn) == "function", "writefile/readfile required")
		writefileFn(PROBE_FILE, "argon_")
		fn(PROBE_FILE, "append")
		local content = readfileFn(PROBE_FILE)
		CleanupProbeArtifacts()
		assert(content == "argon_append", "appendfile content mismatch")
	end,
	listfiles = function(fn)
		assert(EnsureProbeFolder(), "probe folder unavailable")
		local writefileFn = ResolveRawGlobal("writefile")
		if type(writefileFn) == "function" then
			writefileFn(PROBE_FILE, "1")
		end
		local list = fn(PROBE_DIR)
		CleanupProbeArtifacts()
		assert(type(list) == "table", "listfiles did not return a table")
	end,
	delfile = function(fn)
		assert(EnsureProbeFolder(), "probe folder unavailable")
		local writefileFn = ResolveRawGlobal("writefile")
		local isfileFn = ResolveRawGlobal("isfile")
		assert(type(writefileFn) == "function" and type(isfileFn) == "function", "writefile/isfile required")
		writefileFn(PROBE_FILE, "del")
		assert(isfileFn(PROBE_FILE) == true, "failed staging file for delfile")
		fn(PROBE_FILE)
		local stillExists = isfileFn(PROBE_FILE)
		CleanupProbeArtifacts()
		assert(stillExists == false, "delfile did not delete file")
	end,
	["Drawing.new"] = function(fn)
		local obj = fn("Line")
		assert(obj ~= nil, "Drawing.new returned nil")
		obj.Visible = false
		if type(obj.Remove) == "function" then
			obj:Remove()
		elseif type(obj.Destroy) == "function" then
			obj:Destroy()
		end
	end,
	Drawing = function(tbl)
		assert(type(tbl) == "table" and type(tbl.new) == "function", "Drawing.new missing")
		FunctionalProbes["Drawing.new"](tbl.new)
	end,
	isrenderobj = function(fn)
		local drawNew = ResolveRawGlobal("Drawing.new")
		assert(type(drawNew) == "function", "Drawing.new required")
		local obj = drawNew("Line")
		obj.Visible = false
		local ok = fn(obj) == true
		if type(obj.Remove) == "function" then
			obj:Remove()
		end
		assert(ok and fn({}) == false, "isrenderobj failed")
	end,
	getrenderproperty = function(fn)
		local drawNew = ResolveRawGlobal("Drawing.new")
		assert(type(drawNew) == "function", "Drawing.new required")
		local obj = drawNew("Line")
		obj.Visible = false
		local val = fn(obj, "Visible")
		if type(obj.Remove) == "function" then
			obj:Remove()
		end
		assert(val == false, "getrenderproperty failed")
	end,
	setrenderproperty = function(fn)
		local drawNew = ResolveRawGlobal("Drawing.new")
		assert(type(drawNew) == "function", "Drawing.new required")
		local obj = drawNew("Line")
		fn(obj, "Visible", false)
		local vis = obj.Visible
		if type(obj.Remove) == "function" then
			obj:Remove()
		end
		assert(vis == false, "setrenderproperty failed")
	end,
	cleardrawcache = function(fn)
		assert(type(fn) == "function", "cleardrawcache not a function")
	end,
	getgenv = function(fn)
		assert(type(fn()) == "table", "getgenv did not return a table")
	end,
	getrenv = function(fn)
		assert(type(fn()) == "table", "getrenv did not return a table")
	end,
	newcclosure = function(fn)
		local wrapped = fn(function(a: number)
			return a + 7
		end)
		assert(type(wrapped) == "function" and wrapped(3) == 10, "newcclosure execution failed")
	end,
	iscclosure = function(fn)
		assert(fn(print) == true and fn(function() end) == false, "iscclosure check failed")
	end,
	islclosure = function(fn)
		assert(fn(function() end) == true and fn(print) == false, "islclosure check failed")
	end,
	checkcaller = function(fn)
		assert(type(fn()) == "boolean", "checkcaller did not return boolean")
	end,
	identifyexecutor = function(fn)
		local name = fn()
		assert(type(name) == "string" and #name > 0, "identifyexecutor failed")
	end,
	getexecutorname = function(fn)
		local name = fn()
		assert(type(name) == "string" and #name > 0, "getexecutorname failed")
	end,
	loadstring = function(fn)
		local chunk = fn("return 6 * 7")
		assert(type(chunk) == "function" and chunk() == 42, "loadstring failed")
	end,
	getrawmetatable = function(fn)
		local t = setmetatable({}, { __metatable = "locked", __index = { ok = 1 } })
		local mt = fn(t)
		assert(type(mt) == "table" and rawget(mt, "__metatable") == "locked", "getrawmetatable failed")
	end,
	setrawmetatable = function(fn)
		local t = setmetatable({}, { __metatable = "locked" })
		fn(t, { __index = { probe = 99 } })
		assert((t :: any).probe == 99, "setrawmetatable failed")
	end,
	setreadonly = function(fn)
		local t = table.freeze({ a = 1 })
		fn(t, false)
		;(t :: any).a = 2
		fn(t, true)
		assert(t.a == 2, "setreadonly failed")
	end,
	isreadonly = function(fn)
		local t = table.freeze({})
		assert(fn(t) == true and fn({}) == false, "isreadonly failed")
	end,
	hookfunction = function(fn)
		local function target(x: number)
			return x + 1
		end
		local function replacement(x: number)
			return x + 10
		end
		local old = fn(target, replacement)
		local res = target(5)
		if type(old) == "function" then
			pcall(fn, target, old)
		end
		assert(type(old) == "function" and res == 15, "hookfunction failed")
	end,
	replaceclosure = function(fn)
		FunctionalProbes.hookfunction(fn)
	end,
	hookmetamethod = function(fn)
		assert(type(fn) == "function", "hookmetamethod is not a function")
		local getrawmt = ResolveRawGlobal("getrawmetatable")
		if type(getrawmt) == "function" then
			local mt = getrawmt(game)
			assert(type(mt) == "table" and type(rawget(mt, "__namecall")) == "function", "raw game metatable unavailable")
		end
	end,
	getnamecallmethod = function(fn)
		local ok, res = pcall(fn)
		assert(ok and (res == nil or type(res) == "string"), "getnamecallmethod failed")
	end,
	getconnections = function(fn)
		local be = Instance.new("BindableEvent")
		local conn = be.Event:Connect(function() end)
		local list = fn(be.Event)
		conn:Disconnect()
		be:Destroy()
		assert(type(list) == "table" and #list >= 1, "getconnections failed")
	end,
	firesignal = function(fn)
		local be = Instance.new("BindableEvent")
		local fired = false
		local conn = be.Event:Connect(function(v)
			fired = (v == 42)
		end)
		fn(be.Event, 42)
		conn:Disconnect()
		be:Destroy()
		assert(fired == true, "firesignal did not trigger signal")
	end,
	getgc = function(fn)
		local res = fn()
		assert(type(res) == "table" and #res > 0, "getgc returned empty or non-table")
	end,
	filtergc = function(fn)
		local res = fn("function", {})
		assert(type(res) == "table", "filtergc did not return a table")
	end,
	getinstances = function(fn)
		local res = fn()
		assert(type(res) == "table" and #res > 0, "getinstances failed")
	end,
	getnilinstances = function(fn)
		local res = fn()
		assert(type(res) == "table", "getnilinstances failed")
	end,
	getloadedmodules = function(fn)
		local res = fn()
		assert(type(res) == "table", "getloadedmodules failed")
	end,
	getscripts = function(fn)
		local res = fn()
		assert(type(res) == "table", "getscripts failed")
	end,
	getrunningscripts = function(fn)
		local res = fn()
		assert(type(res) == "table", "getrunningscripts failed")
	end,
	["debug.getupvalue"] = function(fn)
		local up = "argon_up"
		local function sample()
			return up
		end
		assert(fn(sample, 1) == "argon_up", "debug.getupvalue failed")
	end,
	["debug.getupvalues"] = function(fn)
		local up = "argon_up"
		local function sample()
			return up
		end
		local list = fn(sample)
		assert(type(list) == "table" and list[1] == "argon_up", "debug.getupvalues failed")
	end,
	["debug.setupvalue"] = function(fn)
		local up = "old"
		local function sample()
			return up
		end
		fn(sample, 1, "new")
		assert(sample() == "new", "debug.setupvalue failed")
	end,
	["debug.getconstant"] = function(fn)
		local function sample()
			return "argon_const_probe"
		end
		local c = fn(sample, 1)
		assert(c ~= nil, "debug.getconstant failed")
	end,
	["debug.getconstants"] = function(fn)
		local function sample()
			return "argon_const_probe"
		end
		local list = fn(sample)
		assert(type(list) == "table" and #list > 0, "debug.getconstants failed")
	end,
	["debug.getinfo"] = function(fn)
		local info = fn(function() end)
		assert(type(info) == "table", "debug.getinfo failed")
	end,
	["debug.getproto"] = function(fn)
		local function outer()
			local function inner()
				return 1
			end
			return inner
		end
		assert(fn(outer, 1) ~= nil, "debug.getproto failed")
	end,
	["debug.getprotos"] = function(fn)
		local function outer()
			local function inner()
				return 1
			end
			return inner
		end
		local list = fn(outer)
		assert(type(list) == "table" and #list >= 1, "debug.getprotos failed")
	end,
	["debug.getstack"] = function(fn)
		local function sample(a)
			return fn(1)
		end
		assert(sample(123) ~= nil, "debug.getstack failed")
	end,
	["crypt.base64encode"] = function(fn)
		assert(fn("argon") == "YXJnb24=", "crypt.base64encode failed")
	end,
	["crypt.base64decode"] = function(fn)
		assert(fn("YXJnb24=") == "argon", "crypt.base64decode failed")
	end,
	base64_encode = function(fn)
		assert(fn("argon") == "YXJnb24=", "base64_encode failed")
	end,
	base64_decode = function(fn)
		assert(fn("YXJnb24=") == "argon", "base64_decode failed")
	end,
}

local function ResolveExecutorFunction(path: string, forceReprobe: boolean?): boolean
	if not forceReprobe and ProbeCache[path] ~= nil then
		return ProbeCache[path]
	end

	local target = ResolveRawGlobal(path)
	if type(target) ~= "function" and type(target) ~= "table" then
		ProbeCache[path] = false
		return false
	end

	local probe = FunctionalProbes[path]
	if probe then
		local ok = pcall(probe, target)
		ProbeCache[path] = ok == true
		return ok == true
	end

	if type(target) == "table" then
		local hasMembers = next(target) ~= nil
		ProbeCache[path] = hasMembers
		return hasMembers
	end

	local getinfoFn = ResolveRawGlobal("debug.getinfo") or (type(debug) == "table" and (debug :: any).getinfo)
	if type(getinfoFn) == "function" then
		local okInfo, info = pcall(getinfoFn, target)
		if not okInfo or type(info) ~= "table" then
			ProbeCache[path] = false
			return false
		end
	end

	ProbeCache[path] = true
	return true
end

local function GetMissingFunctions(fnList: { string }, forceReprobe: boolean?): { string }
	local missing = {}
	for _, fnName in ipairs(fnList) do
		if not ResolveExecutorFunction(fnName, forceReprobe) then
			table.insert(missing, fnName)
		end
	end
	return missing
end

local HasFileSystem = (
	ResolveExecutorFunction("isfolder")
	and ResolveExecutorFunction("makefolder")
	and ResolveExecutorFunction("writefile")
	and ResolveExecutorFunction("isfile")
	and ResolveExecutorFunction("readfile")
)

local function ResolveHostParent(): Instance
	local ok, target = pcall(function()
		if type(gethui) == "function" then
			return gethui()
		end
		return type(cloneref) == "function" and cloneref(CoreGui) or CoreGui
	end)
	if ok and target then
		return target
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local function IsPointerDown(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function IsPointerMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch
end

export type ThemeTable = {
	Accent: Color3,
	AccentDark: Color3,
	WindowBg: Color3,
	HeaderBg: Color3,
	GroupBg: Color3,
	ElementBg: Color3,
	ElementHover: Color3,
	BorderOuter: Color3,
	BorderInner: Color3,
	BorderGroup: Color3,
	TextPrimary: Color3,
	TextSecondary: Color3,
	TextMuted: Color3,
	Danger: Color3,
	Success: Color3,
	Warning: Color3,
}

export type NotificationAnchor =
	"TopRight"
	| "TopLeft"
	| "BottomRight"
	| "BottomLeft"
	| "TopCenter"
	| "BottomCenter"

export type SettingsSectionConfig = {
	IncludeInterface: boolean?,
	IncludeConfig: boolean?,
	ConfigImportExport: boolean?,
	ImportExport: boolean?,
	Folder: string?,
	ConfigFolder: string?,
	UniversalConfigs: boolean?,
	InterfaceTitle: string?,
	InterfaceSide: string?,
	ConfigTitle: string?,
	ConfigSide: string?,
	ImportExportTitle: string?,
	ImportExportSide: string?,
	ThemePreset: boolean?,
	AccentColor: boolean?,
	NotificationPosition: boolean?,
	UIScale: boolean?,
	InfoBannerToggle: boolean?,
	InfoBannerScale: boolean?,
	MenuKeybind: boolean?,
	UnloadButton: boolean?,
	UnloadSection: any?,
	UnloadSide: string?,
	UnloadText: string?,
	UnloadConfirm: boolean?,
	UnloadConfirmText: string?,
	UnloadCallback: (() -> ())?,
}

local DefaultTheme: ThemeTable = {
	Accent        = Color3.fromRGB(148, 136, 198),
	AccentDark    = Color3.fromRGB(98, 88, 142),
	WindowBg      = Color3.fromRGB(11, 11, 13),
	HeaderBg      = Color3.fromRGB(15, 15, 18),
	GroupBg       = Color3.fromRGB(16, 16, 20),
	ElementBg     = Color3.fromRGB(22, 22, 27),
	ElementHover  = Color3.fromRGB(30, 30, 37),
	BorderOuter   = Color3.fromRGB(4, 4, 5),
	BorderInner   = Color3.fromRGB(36, 36, 44),
	BorderGroup   = Color3.fromRGB(34, 34, 42),
	TextPrimary   = Color3.fromRGB(215, 215, 224),
	TextSecondary = Color3.fromRGB(150, 150, 162),
	TextMuted     = Color3.fromRGB(102, 102, 114),
	Danger        = Color3.fromRGB(212, 82, 82),
	Success       = Color3.fromRGB(108, 196, 130),
	Warning       = Color3.fromRGB(218, 174, 88),
}

local ThemePresets: { [string]: ThemeTable } = {
	Argon = DefaultTheme,
	Crimson = {
		Accent        = Color3.fromRGB(204, 78, 92),
		AccentDark    = Color3.fromRGB(132, 42, 54),
		WindowBg      = Color3.fromRGB(11, 10, 12),
		HeaderBg      = Color3.fromRGB(16, 14, 17),
		GroupBg       = Color3.fromRGB(17, 15, 19),
		ElementBg     = Color3.fromRGB(24, 21, 26),
		ElementHover  = Color3.fromRGB(34, 29, 36),
		BorderOuter   = Color3.fromRGB(4, 4, 5),
		BorderInner   = Color3.fromRGB(40, 34, 42),
		BorderGroup   = Color3.fromRGB(38, 32, 40),
		TextPrimary   = Color3.fromRGB(224, 216, 220),
		TextSecondary = Color3.fromRGB(158, 148, 154),
		TextMuted     = Color3.fromRGB(108, 98, 104),
		Danger        = Color3.fromRGB(220, 75, 75),
		Success       = Color3.fromRGB(108, 196, 130),
		Warning       = Color3.fromRGB(218, 174, 88),
	},
	Emerald = {
		Accent        = Color3.fromRGB(104, 184, 146),
		AccentDark    = Color3.fromRGB(58, 118, 88),
		WindowBg      = Color3.fromRGB(10, 12, 11),
		HeaderBg      = Color3.fromRGB(14, 17, 16),
		GroupBg       = Color3.fromRGB(15, 19, 18),
		ElementBg     = Color3.fromRGB(21, 26, 24),
		ElementHover  = Color3.fromRGB(28, 36, 33),
		BorderOuter   = Color3.fromRGB(4, 5, 4),
		BorderInner   = Color3.fromRGB(34, 42, 38),
		BorderGroup   = Color3.fromRGB(32, 40, 36),
		TextPrimary   = Color3.fromRGB(216, 226, 220),
		TextSecondary = Color3.fromRGB(148, 160, 154),
		TextMuted     = Color3.fromRGB(98, 110, 104),
		Danger        = Color3.fromRGB(212, 82, 82),
		Success       = Color3.fromRGB(104, 184, 146),
		Warning       = Color3.fromRGB(218, 174, 88),
	},
	Ice = {
		Accent        = Color3.fromRGB(122, 176, 218),
		AccentDark    = Color3.fromRGB(72, 114, 152),
		WindowBg      = Color3.fromRGB(10, 11, 14),
		HeaderBg      = Color3.fromRGB(14, 16, 20),
		GroupBg       = Color3.fromRGB(15, 18, 22),
		ElementBg     = Color3.fromRGB(21, 25, 31),
		ElementHover  = Color3.fromRGB(29, 34, 42),
		BorderOuter   = Color3.fromRGB(4, 4, 6),
		BorderInner   = Color3.fromRGB(35, 40, 50),
		BorderGroup   = Color3.fromRGB(33, 38, 48),
		TextPrimary   = Color3.fromRGB(218, 224, 232),
		TextSecondary = Color3.fromRGB(148, 156, 168),
		TextMuted     = Color3.fromRGB(98, 106, 118),
		Danger        = Color3.fromRGB(212, 82, 82),
		Success       = Color3.fromRGB(108, 196, 130),
		Warning       = Color3.fromRGB(218, 174, 88),
	},
}

local function CloneTheme(src: ThemeTable): ThemeTable
	local copy = {} :: any
	for k, v in pairs(src) do
		copy[k] = v
	end
	return copy
end

local argon = {
	Version              = "1.5.0",
	PrimaryWindowTitle   = "argon",
	InfoBars             = {} :: { any },
	InfoBanner           = nil :: any,
	InfoBar              = nil :: any,
	Theme                = CloneTheme(DefaultTheme),
	Presets              = ThemePresets,
	Flags                = {} :: { [string]: any },
	Items                = {} :: { [string]: any },
	Connections          = {} :: { RBXScriptConnection },
	ThemeHooks           = {} :: { () -> () },
	ScaleHooks           = {} :: { (newScale: number, oldScale: number, instant: boolean?) -> () },
	OpenPopups           = {} :: { () -> () },
	IsBindingKey         = false,
	Unloaded             = false,
	Folder               = "argon",
	UniversalConfigs     = false,
	Font                 = Enum.Font.Code,
	Scale                = 1,
	InfoBannerScale      = 1,
	InfoBannerVisible    = true,
	InfoBannerBoldName   = true,
	InfoBannerColorPing  = true,
	InfoBannerColorFPS   = true,
	AutoScale            = true,
	NotificationPosition = "TopRight" :: NotificationAnchor,
	CheckExecutor        = true,
	RequiredFunctions    = {} :: { string },
	AutoSave             = false,
	AutoLoad             = false,
	ActiveConfig         = "default",
	UnloadCallback       = nil :: (() -> ())?,
	_lastAutoSavedJSON   = "",
}

local function TrackConnection(conn: RBXScriptConnection): RBXScriptConnection
	table.insert(argon.Connections, conn)
	return conn
end

local function OnThemeChanged(fn: () -> ())
	table.insert(argon.ThemeHooks, fn)
end

local function Tween(instance: Instance, duration: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local info = TweenInfo.new(duration, style or Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	local tw = TweenService:Create(instance, info, props)
	tw:Play()
	return tw
end

local function Create(className: string, props: { [string]: any }, children: { Instance }?): any
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	if children then
		for _, child in ipairs(children) do
			child.Parent = inst
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

local function ApplyCrispBorder(parent: GuiObject, themeKey: string, outerBlack: boolean?): UIStroke
	if outerBlack then
		Create("Frame", {
			Name = "OuterBlackBorder",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(-1, -1),
			Size = UDim2.new(1, 2, 1, 2),
			ZIndex = parent.ZIndex,
			Parent = parent,
		}, {
			Create("UIStroke", {
				Color = argon.Theme.BorderOuter,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		})
	end

	local stroke = Create("UIStroke", {
		Color = (argon.Theme :: any)[themeKey] or argon.Theme.BorderInner,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})

	OnThemeChanged(function()
		if stroke.Parent then
			stroke.Color = (argon.Theme :: any)[themeKey] or argon.Theme.BorderInner
		end
	end)

	return stroke
end

local function ApplyVerticalBevel(parent: GuiObject, topColor: Color3, bottomColor: Color3): UIGradient
	return Create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, topColor),
			ColorSequenceKeypoint.new(1, bottomColor),
		}),
		Parent = parent,
	})
end

local function DarkenColor(c: Color3, factor: number): Color3
	return Color3.new(
		math.clamp(c.R * factor, 0, 1),
		math.clamp(c.G * factor, 0, 1),
		math.clamp(c.B * factor, 0, 1)
	)
end

local function MeasureText(text: string, size: number, font: Enum.Font): Vector2
	return TextService:GetTextSize(text, size, font, Vector2.new(2000, 2000))
end

local function FormatKeyName(input: Enum.KeyCode | Enum.UserInputType | nil): string
	if not input then
		return "None"
	end
	if input.EnumType == Enum.KeyCode then
		local name = input.Name
		local shortMap = {
			RightShift   = "RShift",
			LeftShift    = "LShift",
			RightControl = "RCtrl",
			LeftControl  = "LCtrl",
			RightAlt     = "RAlt",
			LeftAlt      = "LAlt",
			Backspace    = "Back",
			Insert       = "Ins",
			Delete       = "Del",
			PageUp       = "PgUp",
			PageDown     = "PgDn",
		}
		return shortMap[name] or name
	elseif input.EnumType == Enum.UserInputType then
		local mouseMap = {
			MouseButton1 = "MB1",
			MouseButton2 = "MB2",
			MouseButton3 = "MB3",
		}
		return mouseMap[input.Name] or input.Name
	end
	return tostring(input)
end

local function ColorToHex(c: Color3): string
	return string.format(
		"#%02X%02X%02X",
		math.round(c.R * 255),
		math.round(c.G * 255),
		math.round(c.B * 255)
	)
end

local function HexToColor(hex: string): Color3?
	local cleaned = hex:gsub("#", ""):gsub("%s+", "")
	if #cleaned ~= 6 then
		return nil
	end
	local r = tonumber(cleaned:sub(1, 2), 16)
	local g = tonumber(cleaned:sub(3, 4), 16)
	local b = tonumber(cleaned:sub(5, 6), 16)
	if not (r and g and b) then
		return nil
	end
	return Color3.fromRGB(r, g, b)
end

local ScreenGui = Create("ScreenGui", {
	Name = "argon_Host",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	IgnoreGuiInset = true,
	DisplayOrder = 999999,
	Parent = ResolveHostParent(),
})

local function GetRawViewport(): Vector2
	local raw = ScreenGui.AbsoluteSize
	if raw.X <= 10 or raw.Y <= 10 then
		local cam = Workspace.CurrentCamera
		raw = cam and cam.ViewportSize or Vector2.new(1280, 720)
	end
	return raw
end

local function ScreenRect(guiObj: GuiObject): (Vector2, Vector2)
	local p = guiObj.AbsolutePosition - ScreenGui.AbsolutePosition
	local sz = guiObj.AbsoluteSize
	return p, sz
end

local PopupOverlay = Create("Frame", {
	Name = "PopupLayer",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 500,
	Parent = ScreenGui,
})

local PopupScale = Create("UIScale", {
	Scale = 1,
	Parent = PopupOverlay,
})

local PopupDismissBackdrop = Create("TextButton", {
	Name = "PopupDismissBackdrop",
	AutoButtonColor = false,
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(2, 2),
	Position = UDim2.fromScale(-0.5, -0.5),
	Text = "",
	Visible = false,
	ZIndex = 501,
	Parent = PopupOverlay,
})

local function CloseAllPopups(exceptFn: (() -> ())?)
	for _, closeFn in ipairs(argon.OpenPopups) do
		if closeFn ~= exceptFn then
			pcall(closeFn)
		end
	end
	table.clear(argon.OpenPopups)
	if exceptFn then
		table.insert(argon.OpenPopups, exceptFn)
		PopupDismissBackdrop.Visible = true
	else
		PopupDismissBackdrop.Visible = false
	end
end

TrackConnection(PopupDismissBackdrop.MouseButton1Click:Connect(function()
	CloseAllPopups()
end))

TrackConnection(PopupDismissBackdrop.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton2 then
		CloseAllPopups()
	end
end))

TrackConnection(UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Escape and #argon.OpenPopups > 0 then
		CloseAllPopups()
	end
end))

type NotificationStackSpec = {
	Container: Frame,
	SlideOffset: UDim2,
}

local NotificationStacks: { [string]: NotificationStackSpec } = {}

local function BuildNotificationStack(
	key: string,
	anchor: Vector2,
	pos: UDim2,
	hAlign: Enum.HorizontalAlignment,
	vAlign: Enum.VerticalAlignment,
	slideOffset: UDim2
)
	local frame = Create("Frame", {
		Name = "NotificationStack_" .. key,
		BackgroundTransparency = 1,
		AnchorPoint = anchor,
		Position = pos,
		Size = UDim2.fromOffset(270, 560),
		ZIndex = 800,
		Parent = ScreenGui,
	}, {
		Create("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = hAlign,
			VerticalAlignment = vAlign,
		}),
	})
	NotificationStacks[key] = {
		Container = frame,
		SlideOffset = slideOffset,
	}
end

BuildNotificationStack(
	"TopRight",
	Vector2.new(1, 0),
	UDim2.new(1, -14, 0, 14),
	Enum.HorizontalAlignment.Right,
	Enum.VerticalAlignment.Top,
	UDim2.fromOffset(290, 0)
)

BuildNotificationStack(
	"TopLeft",
	Vector2.new(0, 0),
	UDim2.new(0, 14, 0, 14),
	Enum.HorizontalAlignment.Left,
	Enum.VerticalAlignment.Top,
	UDim2.fromOffset(-290, 0)
)

BuildNotificationStack(
	"BottomRight",
	Vector2.new(1, 1),
	UDim2.new(1, -14, 1, -14),
	Enum.HorizontalAlignment.Right,
	Enum.VerticalAlignment.Bottom,
	UDim2.fromOffset(290, 0)
)

BuildNotificationStack(
	"BottomLeft",
	Vector2.new(0, 1),
	UDim2.new(0, 14, 1, -14),
	Enum.HorizontalAlignment.Left,
	Enum.VerticalAlignment.Bottom,
	UDim2.fromOffset(-290, 0)
)

BuildNotificationStack(
	"TopCenter",
	Vector2.new(0.5, 0),
	UDim2.new(0.5, 0, 0, 14),
	Enum.HorizontalAlignment.Center,
	Enum.VerticalAlignment.Top,
	UDim2.fromOffset(0, -80)
)

BuildNotificationStack(
	"BottomCenter",
	Vector2.new(0.5, 1),
	UDim2.new(0.5, 0, 1, -14),
	Enum.HorizontalAlignment.Center,
	Enum.VerticalAlignment.Bottom,
	UDim2.fromOffset(0, 80)
)

local PositionAliases: { [string]: NotificationAnchor } = {
	topright     = "TopRight",
	tr           = "TopRight",
	right        = "TopRight",
	topleft      = "TopLeft",
	tl           = "TopLeft",
	left         = "TopLeft",
	bottomright  = "BottomRight",
	br           = "BottomRight",
	bottomleft   = "BottomLeft",
	bl           = "BottomLeft",
	topcenter    = "TopCenter",
	tc           = "TopCenter",
	top          = "TopCenter",
	bottomcenter = "BottomCenter",
	bc           = "BottomCenter",
	bottom       = "BottomCenter",
}

local function NormalizeNotificationPosition(rawPos: string?): NotificationAnchor
	if type(rawPos) ~= "string" or rawPos == "" then
		return argon.NotificationPosition
	end
	local key = rawPos:lower():gsub("[%s_%-]", "")
	return PositionAliases[key] or argon.NotificationPosition
end

function argon:SetNotificationPosition(position: NotificationAnchor | string)
	local resolved = NormalizeNotificationPosition(position)
	self.NotificationPosition = resolved
	if self.Items.__argon_notify_pos and self.Flags.__argon_notify_pos ~= resolved then
		self.Flags.__argon_notify_pos = resolved
	end
end

local ModalBackdrop = Create("TextButton", {
	Name = "ModalLayer",
	BackgroundColor3 = Color3.fromRGB(0, 0, 0),
	BackgroundTransparency = 1,
	AutoButtonColor = false,
	Text = "",
	Size = UDim2.fromScale(1, 1),
	Visible = false,
	ZIndex = 900,
	Parent = ScreenGui,
})

function argon:SetScale(scale: number, instant: boolean?)
	local oldScale = self.Scale
	local clamped = math.clamp(scale, 0.55, 1.5)
	self.Scale = clamped
	if instant then
		PopupScale.Scale = clamped
	else
		Tween(PopupScale, 0.14, { Scale = clamped }, Enum.EasingStyle.Sine)
	end
	for _, fn in ipairs(self.ScaleHooks) do
		pcall(fn, clamped, oldScale, instant)
	end
end

function argon:SetInfoBannerScale(scale: number, instant: boolean?)
	local clamped = math.clamp(scale, 0.6, 2.0)
	self.InfoBannerScale = clamped
	for _, bar in ipairs(self.InfoBars) do
		if bar and bar.SetScale then
			pcall(function()
				bar:SetScale(clamped, instant)
			end)
		end
	end
end

argon.SetInfoBarScale = argon.SetInfoBannerScale

function argon:SetInfoBannerVisible(state: boolean)
	local vis = state == true
	self.InfoBannerVisible = vis
	for _, bar in ipairs(self.InfoBars) do
		if bar and bar.SetVisible then
			pcall(function()
				bar:SetVisible(vis)
			end)
		end
	end
end

argon.SetInfoBarVisible = argon.SetInfoBannerVisible

function argon:SetInfoBannerBoldName(state: boolean)
	local bold = state == true
	self.InfoBannerBoldName = bold
	for _, bar in ipairs(self.InfoBars) do
		if bar and bar.SetBoldName then
			pcall(function()
				bar:SetBoldName(bold)
			end)
		end
	end
end

argon.SetInfoBarBoldName = argon.SetInfoBannerBoldName

function argon:SetInfoBannerColorPing(state: boolean)
	local enabled = state == true
	self.InfoBannerColorPing = enabled
	for _, bar in ipairs(self.InfoBars) do
		if bar and bar.SetColorPing then
			pcall(function()
				bar:SetColorPing(enabled)
			end)
		end
	end
end

argon.SetInfoBarColorPing = argon.SetInfoBannerColorPing

function argon:SetInfoBannerColorFPS(state: boolean)
	local enabled = state == true
	self.InfoBannerColorFPS = enabled
	for _, bar in ipairs(self.InfoBars) do
		if bar and bar.SetColorFPS then
			pcall(function()
				bar:SetColorFPS(enabled)
			end)
		end
	end
end

argon.SetInfoBarColorFPS = argon.SetInfoBannerColorFPS

function argon:SetFolder(folderName: string)
	if type(folderName) == "string" and folderName ~= "" then
		self.Folder = folderName
	end
end

argon.SetConfigFolder = argon.SetFolder

function argon:SetUniversalConfigs(state: boolean)
	self.UniversalConfigs = state == true
end

local function GetGameConfigScope(): string
	local okGid, gid = pcall(function()
		return tonumber(game.GameId) or 0
	end)
	if okGid and gid > 0 then
		return tostring(gid)
	end
	local okPid, pid = pcall(function()
		return tonumber(game.PlaceId) or 0
	end)
	if okPid and pid > 0 then
		return "place_" .. tostring(pid)
	end
	return "universal"
end

function argon:GetConfigDirectory(): string
	local baseFolder = (type(self.Folder) == "string" and self.Folder ~= "") and self.Folder or "argon"
	if self.UniversalConfigs then
		return baseFolder .. "/configs"
	end
	return baseFolder .. "/configs/" .. GetGameConfigScope()
end

function argon:GetPreferencesPath(): string
	local baseFolder = (type(self.Folder) == "string" and self.Folder ~= "") and self.Folder or "argon"
	if self.UniversalConfigs then
		return baseFolder .. "/preferences.json"
	end
	return baseFolder .. "/configs/" .. GetGameConfigScope() .. "/preferences.json"
end

local function EnsureFolderHierarchy(dirPath: string)
	local current = ""
	for segment in dirPath:gmatch("[^/\\]+") do
		current = (current == "") and segment or (current .. "/" .. segment)
		if not isfolder(current) then
			makefolder(current)
		end
	end
end

function argon:SetTheme(themeOverrides: { [string]: Color3 } | string)
	local source: any = themeOverrides
	if type(themeOverrides) == "string" then
		source = ThemePresets[themeOverrides] or DefaultTheme
	end
	if type(source) == "table" then
		for k, v in pairs(source) do
			if typeof(v) == "Color3" then
				(self.Theme :: any)[k] = v
			end
		end
	end
	for _, hook in ipairs(self.ThemeHooks) do
		pcall(hook)
	end
end

local ExcludedConfigFlags: { [string]: boolean } = {
	__argon_profile_name = true,
	__argon_saved_profiles = true,
	__argon_config_name = true,
	__argon_saved_configs = true,
	__argon_config_autosave = true,
	__argon_config_autoload = true,
	__argon_import_json = true,
}

function argon:GetConfigJSON(): string
	local payload = {}
	for flag, item in pairs(self.Items) do
		if not ExcludedConfigFlags[flag] then
			local val = item:GetValue()
			if typeof(val) == "Color3" then
				payload[flag] = { __type = "Color3", hex = ColorToHex(val), alpha = item.Alpha or 0 }
			elseif typeof(val) == "EnumItem" then
				payload[flag] = { __type = "EnumItem", enumType = tostring(val.EnumType), name = val.Name }
			else
				payload[flag] = val
			end
		end
	end
	return HttpService:JSONEncode(payload)
end

function argon:LoadConfigJSON(jsonStr: string): (boolean, string?)
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(jsonStr)
	end)
	if not ok or type(decoded) ~= "table" then
		return false, "Invalid JSON payload"
	end

	for flag, raw in pairs(decoded) do
		local item = self.Items[flag]
		if item and type(item.SetValue) == "function" then
			if type(raw) == "table" and raw.__type == "Color3" then
				local c = HexToColor(raw.hex or "#FFFFFF")
				if c then
					item:SetValue(c, raw.alpha or 0)
				end
			elseif
				type(raw) == "table"
				and type(raw[1]) == "number"
				and type(raw[2]) == "number"
				and type(raw[3]) == "number"
			then
				item:SetValue(Color3.new(raw[1], raw[2], raw[3]), 0)
			elseif type(raw) == "table" and raw.__type == "EnumItem" then
				local enumCategory = (Enum :: any)[raw.enumType:gsub("^Enum%.", "")]
				if enumCategory and enumCategory[raw.name] then
					item:SetValue(enumCategory[raw.name])
				end
			else
				item:SetValue(raw)
			end
		end
	end
	return true, nil
end

function argon:SaveConfig(name: string): (boolean, string?)
	if not HasFileSystem then
		local missing = GetMissingFunctions(FileSystemFunctions)
		self:ExecutorWarning({
			Title = "Unsupported Executor",
			Feature = "Config Saving",
			Functions = #missing > 0 and missing or FileSystemFunctions,
		})
		return false, "Executor filesystem unavailable"
	end
	local clean = name:gsub("[^%w_%-]", "")
	if clean == "" or clean:lower() == "preferences" then
		return false, "Invalid config name"
	end
	local dir = self:GetConfigDirectory()
	local ok, err = pcall(function()
		EnsureFolderHierarchy(dir)
		writefile(dir .. "/" .. clean .. ".json", self:GetConfigJSON())
	end)
	if not ok then
		self:ExecutorWarning({
			Title = "Executor Function Failure",
			Feature = "Config Saving",
			Functions = { "isfolder", "makefolder", "writefile" },
			Content = "Filesystem call failed at runtime: " .. tostring(err),
		})
		return false, tostring(err)
	end
	return true, nil
end

function argon:LoadConfig(name: string): (boolean, string?)
	if not HasFileSystem then
		local missing = GetMissingFunctions(FileSystemFunctions)
		self:ExecutorWarning({
			Title = "Unsupported Executor",
			Feature = "Config Loading",
			Functions = #missing > 0 and missing or FileSystemFunctions,
		})
		return false, "Executor filesystem unavailable"
	end
	local clean = name:gsub("[^%w_%-]", "")
	local path = self:GetConfigDirectory() .. "/" .. clean .. ".json"
	local okCheck, exists = pcall(isfile, path)
	if not okCheck then
		self:ExecutorWarning({
			Title = "Executor Function Failure",
			Feature = "Config Loading",
			Functions = { "isfile", "readfile" },
			Content = "Filesystem check failed at runtime: " .. tostring(exists),
		})
		return false, tostring(exists)
	end
	if not exists then
		return false, "Config not found: " .. clean
	end
	local okRead, raw = pcall(readfile, path)
	if not okRead then
		self:ExecutorWarning({
			Title = "Executor Function Failure",
			Feature = "Config Loading",
			Functions = { "readfile" },
			Content = "Failed reading config file: " .. tostring(raw),
		})
		return false, tostring(raw)
	end
	local loadedOk, loadErr = self:LoadConfigJSON(raw)
	if loadedOk then
		self.ActiveConfig = clean
		self._lastAutoSavedJSON = self:GetConfigJSON()
	end
	return loadedOk, loadErr
end

function argon:DeleteConfig(name: string): (boolean, string?)
	if not HasFileSystem or type(delfile) ~= "function" then
		self:ExecutorWarning({
			Title = "Unsupported Executor",
			Feature = "Config Deletion",
			Functions = { "isfile", "delfile" },
		})
		return false, "Executor file deletion unavailable"
	end
	local clean = type(name) == "string" and name:gsub("[^%w_%-]", "") or ""
	if clean == "" or clean:lower() == "preferences" then
		return false, "Select a valid config to delete"
	end
	local path = self:GetConfigDirectory() .. "/" .. clean .. ".json"
	local okCheck, exists = pcall(isfile, path)
	if not okCheck or not exists then
		return false, "Config not found: " .. clean
	end
	local okDel, err = pcall(delfile, path)
	if not okDel then
		self:ExecutorWarning({
			Title = "Executor Function Failure",
			Feature = "Config Deletion",
			Functions = { "delfile" },
			Content = "Failed deleting config: " .. tostring(err),
		})
		return false, tostring(err)
	end
	return true, nil
end

function argon:RenameConfig(oldName: string, newName: string): (boolean, string?)
	if not HasFileSystem or type(delfile) ~= "function" then
		self:ExecutorWarning({
			Title = "Unsupported Executor",
			Feature = "Config Renaming",
			Functions = { "isfile", "readfile", "writefile", "delfile" },
		})
		return false, "Executor filesystem unavailable"
	end
	local cleanOld = type(oldName) == "string" and oldName:gsub("[^%w_%-]", "") or ""
	local cleanNew = type(newName) == "string" and newName:gsub("[^%w_%-]", "") or ""
	if cleanOld == "" or cleanOld:lower() == "preferences" then
		return false, "Select a saved config to rename"
	end
	if cleanNew == "" or cleanNew:lower() == "preferences" then
		return false, "Enter a new config name"
	end
	if cleanOld == cleanNew then
		return true, nil
	end
	local dir = self:GetConfigDirectory()
	local oldPath = dir .. "/" .. cleanOld .. ".json"
	local newPath = dir .. "/" .. cleanNew .. ".json"
	local okOld, existsOld = pcall(isfile, oldPath)
	if not okOld or not existsOld then
		return false, "Config not found: " .. cleanOld
	end
	local okNew, existsNew = pcall(isfile, newPath)
	if okNew and existsNew and cleanOld:lower() ~= cleanNew:lower() then
		return false, "Config '" .. cleanNew .. "' already exists"
	end
	local okRename, err = pcall(function()
		local content = readfile(oldPath)
		writefile(newPath, content)
		delfile(oldPath)
	end)
	if not okRename then
		return false, tostring(err)
	end
	if self.ActiveConfig == cleanOld then
		self.ActiveConfig = cleanNew
		self:SavePreferences()
	end
	return true, nil
end

function argon:SavePreferences(): boolean
	if not HasFileSystem then
		return false
	end
	local ok = pcall(function()
		local prefPath = self:GetPreferencesPath()
		local dir = prefPath:match("^(.*)[/\\][^/\\]+$")
		if dir and dir ~= "" then
			EnsureFolderHierarchy(dir)
		end
		local payload = HttpService:JSONEncode({
			AutoSave = self.AutoSave == true,
			AutoLoad = self.AutoLoad == true,
			ActiveConfig = self.ActiveConfig or "default",
		})
		writefile(prefPath, payload)
	end)
	return ok
end

function argon:LoadPreferences(): { AutoSave: boolean, AutoLoad: boolean, ActiveConfig: string }?
	if not HasFileSystem then
		return nil
	end
	local prefPath = self:GetPreferencesPath()
	local okExists, exists = pcall(isfile, prefPath)
	if not okExists or not exists then
		return nil
	end
	local okRead, decoded = pcall(function()
		return HttpService:JSONDecode(readfile(prefPath))
	end)
	if not okRead or type(decoded) ~= "table" then
		return nil
	end
	self.AutoSave = decoded.AutoSave == true
	self.AutoLoad = decoded.AutoLoad == true
	if type(decoded.ActiveConfig) == "string" and decoded.ActiveConfig ~= "" then
		self.ActiveConfig = decoded.ActiveConfig
	end
	return decoded
end

function argon:ExportConfigToClipboard(): (boolean, string)
	local json = self:GetConfigJSON()
	if type(setclipboard) == "function" then
		local ok, err = pcall(setclipboard, json)
		if ok then
			return true, json
		else
			return false, tostring(err)
		end
	end
	return false, json
end

function argon:ListConfigs(): { string }
	if not HasFileSystem or type(listfiles) ~= "function" then
		return { "default" }
	end
	local dir = self:GetConfigDirectory()
	if not isfolder(dir) then
		return { "default" }
	end
	local out = {}
	for _, file in ipairs(listfiles(dir)) do
		local base = file:match("([^/\\]+)%.json$")
		if base and base:lower() ~= "preferences" then
			table.insert(out, base)
		end
	end
	table.sort(out)
	if #out == 0 then
		table.insert(out, "default")
	end
	return out
end

export type NotifyConfig = {
	Title: string?,
	Content: string?,
	Duration: number?,
	Color: Color3?,
	Position: (NotificationAnchor | string)?,
}

function argon:Notify(cfg: NotifyConfig | string, positionArg: (NotificationAnchor | string)?)
	local opts: NotifyConfig = type(cfg) == "string"
			and { Title = "argon", Content = cfg, Position = positionArg }
		or (cfg :: NotifyConfig)

	local title = opts.Title or "argon"
	local content = opts.Content or ""
	local duration = opts.Duration or 4
	local accentColor = opts.Color or self.Theme.Accent
	local resolvedPos = NormalizeNotificationPosition(opts.Position or positionArg)
	local stackSpec = NotificationStacks[resolvedPos] or NotificationStacks.TopRight

	local textBounds = TextService:GetTextSize(content, 12, self.Font, Vector2.new(242, 400))
	local targetHeight = math.max(46, textBounds.Y + 28)

	local wrapper = Create("Frame", {
		Name = "ToastWrapper",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(265, 0),
		ClipsDescendants = false,
		Parent = stackSpec.Container,
	})

	local card = Create("Frame", {
		Name = "ToastCard",
		BackgroundColor3 = self.Theme.WindowBg,
		Position = stackSpec.SlideOffset,
		Size = UDim2.fromOffset(265, targetHeight),
		ZIndex = 805,
		Parent = wrapper,
	})
	ApplyCrispBorder(card, "BorderGroup", true)

	local topAccent = Create("Frame", {
		Name = "AccentLine",
		BackgroundColor3 = accentColor,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		ZIndex = 806,
		Parent = card,
	})

	local progressBg = Create("Frame", {
		Name = "ProgressTrack",
		BackgroundColor3 = self.Theme.ElementBg,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -2),
		Size = UDim2.new(1, 0, 0, 2),
		ZIndex = 806,
		Parent = card,
	})

	local progressFill = Create("Frame", {
		Name = "ProgressFill",
		BackgroundColor3 = accentColor,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, 0),
		ZIndex = 807,
		Parent = progressBg,
	})

	local titleLabel = Create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 5),
		Size = UDim2.new(1, -16, 0, 14),
		Font = self.Font,
		Text = title,
		TextColor3 = self.Theme.TextPrimary,
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 806,
		Parent = card,
	})

	local bodyLabel = Create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 21),
		Size = UDim2.new(1, -16, 0, textBounds.Y + 2),
		Font = self.Font,
		Text = content,
		TextColor3 = self.Theme.TextSecondary,
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 806,
		Parent = card,
	})

	OnThemeChanged(function()
		if not card.Parent then
			return
		end
		card.BackgroundColor3 = self.Theme.WindowBg
		titleLabel.TextColor3 = self.Theme.TextPrimary
		bodyLabel.TextColor3 = self.Theme.TextSecondary
		if not opts.Color then
			topAccent.BackgroundColor3 = self.Theme.Accent
			progressFill.BackgroundColor3 = self.Theme.Accent
		end
	end)

	Tween(wrapper, 0.16, { Size = UDim2.fromOffset(265, targetHeight) })
	Tween(card, 0.18, { Position = UDim2.fromOffset(0, 0) })
	Tween(progressFill, duration, { Size = UDim2.new(0, 0, 1, 0) })

	local dismissed = false
	local function Dismiss()
		if dismissed then
			return
		end
		dismissed = true
		Tween(card, 0.16, { Position = stackSpec.SlideOffset })
		task.delay(0.16, function()
			Tween(wrapper, 0.12, { Size = UDim2.fromOffset(265, 0) })
			task.delay(0.13, function()
				if wrapper.Parent then
					wrapper:Destroy()
				end
			end)
		end)
	end

	TrackConnection(card.InputBegan:Connect(function(input)
		if IsPointerDown(input) then
			Dismiss()
		end
	end))

	task.delay(duration, Dismiss)
end

export type MessageBoxButton = {
	Text: string,
	Primary: boolean?,
	Danger: boolean?,
	Callback: (() -> ())?,
}

export type MessageBoxConfig = {
	Title: string?,
	Content: string?,
	Buttons: { MessageBoxButton }?,
	OnConfirm: (() -> ())?,
	OnCancel: (() -> ())?,
}

function argon:MessageBox(cfg: MessageBoxConfig)
	CloseAllPopups()

	local title = cfg.Title or "Confirmation"
	local content = cfg.Content or "Are you sure you want to proceed?"
	local buttons: { MessageBoxButton } = cfg.Buttons or {
		{ Text = "Confirm", Primary = true, Callback = cfg.OnConfirm },
		{ Text = "Cancel", Primary = false, Callback = cfg.OnCancel },
	}

	for _, child in ipairs(ModalBackdrop:GetChildren()) do
		child:Destroy()
	end

	ModalBackdrop.Visible = true
	ModalBackdrop.BackgroundTransparency = 1
	Tween(ModalBackdrop, 0.15, { BackgroundTransparency = 0.45 })

	local vp = GetRawViewport()
	local boxWidth = math.min(324, vp.X - 24)
	local textBounds = TextService:GetTextSize(content, 12, self.Font, Vector2.new(boxWidth - 28, 300))
	local boxHeight = math.max(118, textBounds.Y + 76)

	local dialog = Create("Frame", {
		Name = "MessageBox",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = self.Theme.WindowBg,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(boxWidth, boxHeight),
		ZIndex = 910,
		Parent = ModalBackdrop,
	})
	ApplyCrispBorder(dialog, "BorderGroup", true)

	local header = Create("Frame", {
		BackgroundColor3 = self.Theme.HeaderBg,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 24),
		ZIndex = 911,
		Parent = dialog,
	})

	Create("Frame", {
		BackgroundColor3 = self.Theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1),
		ZIndex = 912,
		Parent = header,
	})

	Create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(9, 0),
		Size = UDim2.new(1, -18, 1, 0),
		Font = self.Font,
		Text = title,
		TextColor3 = self.Theme.TextPrimary,
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 912,
		Parent = header,
	})

	Create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 34),
		Size = UDim2.new(1, -24, 0, textBounds.Y + 4),
		Font = self.Font,
		Text = content,
		TextColor3 = self.Theme.TextSecondary,
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 912,
		Parent = dialog,
	})

	local btnRow = Create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -10),
		Size = UDim2.new(1, -24, 0, 22),
		ZIndex = 912,
		Parent = dialog,
	}, {
		Create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local closed = false
	local function CloseDialog()
		if closed then
			return
		end
		closed = true
		Tween(ModalBackdrop, 0.12, { BackgroundTransparency = 1 })
		task.delay(0.12, function()
			ModalBackdrop.Visible = false
			for _, child in ipairs(ModalBackdrop:GetChildren()) do
				child:Destroy()
			end
		end)
	end

	for idx, bCfg in ipairs(buttons) do
		local w = math.max(72, MeasureText(bCfg.Text, 12, self.Font).X + 22)
		local btn = Create("TextButton", {
			LayoutOrder = idx,
			AutoButtonColor = false,
			BackgroundColor3 = bCfg.Danger and self.Theme.Danger
				or (bCfg.Primary and self.Theme.Accent or self.Theme.ElementBg),
			Size = UDim2.fromOffset(w, 22),
			Font = self.Font,
			Text = bCfg.Text,
			TextColor3 = (bCfg.Primary or bCfg.Danger) and Color3.fromRGB(245, 245, 250) or self.Theme.TextPrimary,
			TextSize = 12,
			ZIndex = 913,
			Parent = btnRow,
		})
		ApplyCrispBorder(btn, "BorderInner", false)
		if bCfg.Primary then
			ApplyVerticalBevel(btn, Color3.fromRGB(255, 255, 255), Color3.fromRGB(185, 185, 195))
		end

		TrackConnection(btn.MouseButton1Click:Connect(function()
			CloseDialog()
			if bCfg.Callback then
				task.spawn(bCfg.Callback)
			end
		end))
	end
end

export type ExecutorWarningConfig = {
	Title: string?,
	Content: string?,
	Feature: string?,
	Functions: { string }?,
	Check: boolean?,
	Force: boolean?,
	UnloadOption: boolean?,
	ContinueText: string?,
	OnContinue: (() -> ())?,
}

function argon:ExecutorWarning(cfgOrList: ExecutorWarningConfig | { string }): (boolean, { string })
	local isArray = type(cfgOrList) == "table" and (cfgOrList :: any)[1] ~= nil
	local cfg: ExecutorWarningConfig = isArray
			and { Functions = cfgOrList :: { string }, Check = false }
		or (cfgOrList :: ExecutorWarningConfig)

	local rawList = cfg.Functions or LibraryExecutorFunctions
	local shouldCheck = (cfg.Check == true) and not cfg.Force
	local targetList = shouldCheck and GetMissingFunctions(rawList) or rawList
	if #targetList == 0 then
		return true, {}
	end

	local bulletLines = {}
	for _, fnName in ipairs(targetList) do
		table.insert(bulletLines, " - " .. tostring(fnName))
	end

	local headerLine = cfg.Content
		or (
			cfg.Feature
				and ("Your executor does not support the following functions required for " .. cfg.Feature .. ":")
			or "Your current executor does not support the following functions:"
		)

	local bodyText = headerLine .. "\n\n" .. table.concat(bulletLines, "\n")

	local buttons: { MessageBoxButton } = {
		{
			Text = cfg.ContinueText or "Continue",
			Primary = true,
			Callback = cfg.OnContinue,
		},
	}

	if cfg.UnloadOption then
		table.insert(buttons, {
			Text = "Unload",
			Danger = true,
			Callback = function()
				self:Unload()
			end,
		})
	end

	self:MessageBox({
		Title = cfg.Title or "Executor Unsupported",
		Content = bodyText,
		Buttons = buttons,
	})

	return false, targetList
end

function argon:CheckExecutor(requiredFunctions: { string }?, options: ExecutorWarningConfig?): (boolean, { string })
	local opts: ExecutorWarningConfig = options and table.clone(options) or {}
	opts.Functions = requiredFunctions or opts.Functions or LibraryExecutorFunctions
	opts.Check = true
	return self:ExecutorWarning(opts)
end

export type InfoBarConfig = {
	Name: string?,
	Subtext: string?,
	Version: string?,
	Separator: string?,
	Position: UDim2?,
	Scale: number?,
	Visible: boolean?,
	BoldName: boolean?,
	ColorPing: boolean?,
	ColorFPS: boolean?,
	ShowName: boolean?,
	ShowSubtext: boolean?,
	ShowVersion: boolean?,
	ShowFPS: boolean?,
	ShowPing: boolean?,
	ShowTime: boolean?,
	Order: { string }?,
	Items: { [string]: any }?,
}

local function EscapeRichText(s: string): string
	return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function ResolveDynamicVersion(customOverride: string?): string
	local raw: any = customOverride
	if raw == nil or raw == "" then
		if type(getgenv) == "function" then
			local ok, genv = pcall(getgenv)
			if ok and type(genv) == "table" then
				raw = genv.Version or genv.ARGON_VERSION
			end
		end
	end
	if raw == nil or raw == "" then
		local fenv = getfenv() :: any
		raw = rawget(fenv, "Version")
			or rawget(fenv, "ARGON_VERSION")
			or (_G :: any).Version
			or (_G :: any).ARGON_VERSION
			or (shared :: any).Version
			or argon.Version
	end
	local str = tostring(raw or argon.Version)
	if not str:match("^[vV]%d") then
		str = "v" .. str
	end
	return str
end

function argon:CreateInfoBar(cfg: InfoBarConfig?)
	local opts: InfoBarConfig = cfg or {}
	local customName: string? = opts.Name
	local subtext: string = opts.Subtext or ""
	local customVersion: string? = opts.Version
	local separator: string = opts.Separator or " - "
	local isVisible: boolean = if opts.Visible ~= nil then opts.Visible else (self.InfoBannerVisible ~= false)
	self.InfoBannerVisible = isVisible
	if self.Items.__argon_info_banner_visible and self.Flags.__argon_info_banner_visible ~= isVisible then
		self.Items.__argon_info_banner_visible:SetValue(isVisible)
	end
	local boldName: boolean = if opts.BoldName ~= nil then (opts.BoldName == true) else (self.InfoBannerBoldName ~= false)
	self.InfoBannerBoldName = boldName
	local colorPing: boolean = if opts.ColorPing ~= nil then (opts.ColorPing == true) else (self.InfoBannerColorPing ~= false)
	self.InfoBannerColorPing = colorPing
	local colorFPS: boolean = if opts.ColorFPS ~= nil then (opts.ColorFPS == true) else (self.InfoBannerColorFPS ~= false)
	self.InfoBannerColorFPS = colorFPS
	local bannerScaleValue: number = math.clamp(opts.Scale or self.InfoBannerScale or 1, 0.6, 2.0)
	if opts.Scale then
		self.InfoBannerScale = bannerScaleValue
	end

	local enabledMap: { [string]: boolean } = {
		name    = opts.ShowName ~= false,
		subtext = if opts.ShowSubtext ~= nil then opts.ShowSubtext else true,
		version = opts.ShowVersion == true,
		fps     = opts.ShowFPS ~= false,
		ping    = opts.ShowPing ~= false,
		time    = opts.ShowTime == true,
	}

	local itemOrder: { string } = opts.Order and table.clone(opts.Order) or {
		"Name",
		"Subtext",
		"Version",
		"FPS",
		"Ping",
		"Time",
	}

	local customItems: { [string]: any } = {}
	if type(opts.Items) == "table" then
		for k, v in pairs(opts.Items) do
			customItems[k:lower()] = v
			if enabledMap[k:lower()] == nil then
				enabledMap[k:lower()] = true
			end
		end
	end

	local bannerFrame = Create("Frame", {
		Name = "argonInfoBanner",
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		Position = opts.Position or UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(220, 27),
		Visible = isVisible,
		ZIndex = 750,
		Parent = ScreenGui,
	})
	ApplyCrispBorder(bannerFrame, "BorderInner", true)

	local bannerGrad = ApplyVerticalBevel(
		bannerFrame,
		self.Theme.ElementBg,
		self.Theme.WindowBg
	)

	local bannerScale = Create("UIScale", {
		Scale = bannerScaleValue,
		Parent = bannerFrame,
	})

	local topAccent = Create("Frame", {
		Name = "AccentLine",
		BackgroundColor3 = self.Theme.Accent,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 2),
		ZIndex = 752,
		Parent = bannerFrame,
	})

	local bottomBevel = Create("Frame", {
		Name = "BottomBevel",
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = self.Theme.BorderOuter,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1),
		ZIndex = 752,
		Parent = bannerFrame,
	})

	local infoText = Create("TextLabel", {
		Name = "InfoText",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 2),
		Size = UDim2.new(1, -20, 1, -3),
		Font = self.Font,
		RichText = true,
		Text = "",
		TextColor3 = self.Theme.TextPrimary,
		TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
		TextStrokeTransparency = 0.3,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 753,
		Parent = bannerFrame,
	})

	OnThemeChanged(function()
		if not bannerFrame.Parent then
			return
		end
		bannerGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, self.Theme.ElementBg),
			ColorSequenceKeypoint.new(1, self.Theme.WindowBg),
		})
		infoText.TextColor3 = self.Theme.TextPrimary
		topAccent.BackgroundColor3 = self.Theme.Accent
		bottomBevel.BackgroundColor3 = self.Theme.BorderOuter
	end)

	local currentFPS = 60
	local currentPing = 0
	local frameCount = 0
	local lastFPSClock = os.clock()

	local function GetPingValue(): number
		local ok, pingVal = pcall(function()
			local net = Stats:FindFirstChild("Network")
			local srv = net and net:FindFirstChild("ServerStatsItem")
			local dp = srv and srv:FindFirstChild("Data Ping")
			return dp and dp:GetValue() or 0
		end)
		return ok and math.max(0, math.round(pingVal or 0)) or 0
	end

	local function GetPingString(): string
		currentPing = GetPingValue()
		return string.format("%dms", currentPing)
	end

	local function EvaluatePingColor(ms: number): Color3
		local good = self.Theme.Success
		local warn = self.Theme.Warning
		local bad = self.Theme.Danger
		if ms <= 55 then
			return good
		elseif ms <= 120 then
			local t = (ms - 55) / 65
			return good:Lerp(warn, t)
		elseif ms <= 200 then
			local t = (ms - 120) / 80
			return warn:Lerp(bad, t)
		end
		return bad
	end

	local function EvaluateFPSColor(fps: number): Color3
		local good = self.Theme.Success
		local warn = self.Theme.Warning
		local bad = self.Theme.Danger
		if fps >= 60 then
			return good
		elseif fps >= 35 then
			local t = (60 - fps) / 25
			return good:Lerp(warn, t)
		elseif fps > 18 then
			local t = (35 - fps) / 17
			return warn:Lerp(bad, t)
		end
		return bad
	end

	local function ResolveToken(rawToken: string): string?
		local key = rawToken:lower():gsub("[%s_%-]", "")
		if key == "window" or key == "windowname" or key == "primarywindowname" or key == "title" then
			key = "name"
		end

		if enabledMap[key] == false then
			return nil
		end

		if key == "name" then
			local resolvedName = (customName ~= nil and customName ~= "") and customName or self.PrimaryWindowTitle
			return (resolvedName ~= nil and resolvedName ~= "") and resolvedName or nil
		elseif key == "subtext" then
			return (subtext ~= nil and subtext ~= "") and subtext or nil
		elseif key == "version" then
			if not enabledMap.version then
				return nil
			end
			return ResolveDynamicVersion(customVersion)
		elseif key == "fps" then
			if not enabledMap.fps then
				return nil
			end
			return tostring(currentFPS) .. " fps"
		elseif key == "ping" then
			if not enabledMap.ping then
				return nil
			end
			return GetPingString()
		elseif key == "time" then
			if not enabledMap.time then
				return nil
			end
			return os.date("%H:%M:%S")
		elseif customItems[key] ~= nil then
			local entry = customItems[key]
			local val = type(entry) == "function" and entry() or entry
			local s = val ~= nil and tostring(val) or ""
			return s ~= "" and s or nil
		end
		return nil
	end

	local function RefreshInfoBar()
		if not bannerFrame.Parent or not isVisible then
			return
		end
		local plainSegments = {}
		local richSegments = {}
		for _, token in ipairs(itemOrder) do
			local seg = ResolveToken(token)
			if seg and seg ~= "" then
				table.insert(plainSegments, seg)
				local key = token:lower():gsub("[%s_%-]", "")
				local isNameToken = (key == "name" or key == "window" or key == "windowname" or key == "primarywindowname" or key == "title")
				local escaped = EscapeRichText(seg)
				if isNameToken and boldName then
					table.insert(richSegments, "<b>" .. escaped .. "</b>")
				elseif key == "ping" and colorPing then
					local hex = ColorToHex(EvaluatePingColor(currentPing))
					table.insert(richSegments, '<font color="' .. hex .. '">' .. escaped .. "</font>")
				elseif key == "fps" and colorFPS then
					local hex = ColorToHex(EvaluateFPSColor(currentFPS))
					table.insert(richSegments, '<font color="' .. hex .. '">' .. escaped .. "</font>")
				else
					table.insert(richSegments, escaped)
				end
			end
		end
		local plainFormatted = table.concat(plainSegments, separator)
		local richFormatted = table.concat(richSegments, EscapeRichText(separator))
		infoText.Text = richFormatted
		local measuredW = MeasureText(plainFormatted, 14, self.Font).X + (boldName and 4 or 0)
		local textW = math.max(measuredW, infoText.TextBounds.X)
		bannerFrame.Size = UDim2.fromOffset(math.max(68, textW + 22), 27)
	end

	local renderConn: RBXScriptConnection
	renderConn = TrackConnection(RunService.RenderStepped:Connect(function()
		if not bannerFrame.Parent then
			renderConn:Disconnect()
			return
		end
		frameCount += 1
		local now = os.clock()
		if now - lastFPSClock >= 0.4 then
			currentFPS = math.max(1, math.round(frameCount / (now - lastFPSClock)))
			frameCount = 0
			lastFPSClock = now
			RefreshInfoBar()
		end
	end))

	local draggingBar = false
	local dragStart = Vector2.zero
	local startPos = Vector2.zero

	TrackConnection(bannerFrame.InputBegan:Connect(function(input)
		if IsPointerDown(input) then
			draggingBar = true
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startPos = Vector2.new(bannerFrame.Position.X.Offset, bannerFrame.Position.Y.Offset)
		end
	end))

	TrackConnection(UserInputService.InputChanged:Connect(function(input)
		if draggingBar and IsPointerMove(input) then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
			local vp = GetRawViewport()
			local sFactor = math.max(0.4, bannerScale.Scale)
			local w = bannerFrame.Size.X.Offset * sFactor
			local h = bannerFrame.Size.Y.Offset * sFactor
			local nx = math.clamp(startPos.X + delta.X, 4, math.max(4, vp.X - w - 4))
			local ny = math.clamp(startPos.Y + delta.Y, 4, math.max(4, vp.Y - h - 4))
			bannerFrame.Position = UDim2.fromOffset(nx, ny)
		end
	end))

	TrackConnection(UserInputService.InputEnded:Connect(function(input)
		if IsPointerDown(input) then
			draggingBar = false
		end
	end))

	local InfoBarController = {
		Instance = bannerFrame,
	}

	function InfoBarController:Refresh()
		RefreshInfoBar()
	end

	function InfoBarController:SetScale(newScale: number, instant: boolean?)
		bannerScaleValue = math.clamp(newScale, 0.6, 2.0)
		argon.InfoBannerScale = bannerScaleValue
		if not bannerScale.Parent then
			return
		end
		if instant then
			bannerScale.Scale = bannerScaleValue
		else
			Tween(bannerScale, 0.14, { Scale = bannerScaleValue }, Enum.EasingStyle.Sine)
		end
	end

	InfoBarController.SetSize = InfoBarController.SetScale

	function InfoBarController:GetScale(): number
		return bannerScaleValue
	end

	function InfoBarController:SetVisible(state: boolean)
		isVisible = state == true
		argon.InfoBannerVisible = isVisible
		bannerFrame.Visible = isVisible
		if isVisible then
			RefreshInfoBar()
		end
	end

	function InfoBarController:Toggle()
		self:SetVisible(not isVisible)
	end

	function InfoBarController:SetName(newName: string?)
		customName = newName
		RefreshInfoBar()
	end

	function InfoBarController:SetBoldName(state: boolean)
		boldName = state == true
		argon.InfoBannerBoldName = boldName
		RefreshInfoBar()
	end

	function InfoBarController:GetBoldName(): boolean
		return boldName
	end

	function InfoBarController:SetColorPing(state: boolean)
		colorPing = state == true
		argon.InfoBannerColorPing = colorPing
		RefreshInfoBar()
	end

	InfoBarController.SetPingColor = InfoBarController.SetColorPing

	function InfoBarController:GetColorPing(): boolean
		return colorPing
	end

	function InfoBarController:SetColorFPS(state: boolean)
		colorFPS = state == true
		argon.InfoBannerColorFPS = colorFPS
		RefreshInfoBar()
	end

	InfoBarController.SetFPSColor = InfoBarController.SetColorFPS

	function InfoBarController:GetColorFPS(): boolean
		return colorFPS
	end

	function InfoBarController:SetSubtext(newSubtext: string?)
		subtext = newSubtext or ""
		RefreshInfoBar()
	end

	function InfoBarController:SetVersion(newVersion: string?)
		customVersion = newVersion
		RefreshInfoBar()
	end

	function InfoBarController:SetSeparator(newSep: string)
		separator = newSep or " - "
		RefreshInfoBar()
	end

	function InfoBarController:SetOrder(newOrder: { string })
		if type(newOrder) == "table" then
			itemOrder = table.clone(newOrder)
			RefreshInfoBar()
		end
	end

	function InfoBarController:SetEnabled(tokenName: string, state: boolean)
		local key = tokenName:lower():gsub("[%s_%-]", "")
		if key == "window" or key == "windowname" or key == "primarywindowname" or key == "title" then
			key = "name"
		end
		enabledMap[key] = state == true
		RefreshInfoBar()
	end

	function InfoBarController:SetItem(tokenName: string, valueOrFn: any)
		local key = tokenName:lower():gsub("[%s_%-]", "")
		customItems[key] = valueOrFn
		if enabledMap[key] == nil then
			enabledMap[key] = true
		end
		local existsInOrder = false
		for _, t in ipairs(itemOrder) do
			if t:lower():gsub("[%s_%-]", "") == key then
				existsInOrder = true
				break
			end
		end
		if not existsInOrder then
			table.insert(itemOrder, tokenName)
		end
		RefreshInfoBar()
	end

	function InfoBarController:Destroy()
		if renderConn and renderConn.Connected then
			renderConn:Disconnect()
		end
		if bannerFrame and bannerFrame.Parent then
			bannerFrame:Destroy()
		end
		local idx = table.find(argon.InfoBars, InfoBarController)
		if idx then
			table.remove(argon.InfoBars, idx)
		end
		argon.InfoBanner = argon.InfoBars[#argon.InfoBars]
		argon.InfoBar = argon.InfoBanner
	end

	table.insert(self.InfoBars, InfoBarController)
	self.InfoBanner = InfoBarController
	self.InfoBar = InfoBarController
	RefreshInfoBar()
	return InfoBarController
end

argon.CreateInfoBanner = argon.CreateInfoBar

function argon:GetInfoBanner(index: number?)
	if type(index) == "number" then
		return self.InfoBars[index]
	end
	return self.InfoBars[#self.InfoBars] or self.InfoBanner
end

argon.GetInfoBar = argon.GetInfoBanner

function argon:GetInfoBanners()
	return self.InfoBars
end

argon.GetInfoBars = argon.GetInfoBanners

function argon:RegisterFunctionProbe(functionName: string, probeFn: (fn: any) -> ())
	if type(functionName) == "string" and type(probeFn) == "function" then
		FunctionalProbes[functionName] = probeFn
		ProbeCache[functionName] = nil
	end
end

local function AttachColorPicker(
	parentRow: GuiObject,
	rightStack: GuiObject,
	swatchCfg: {
		Flag: string?,
		Default: Color3?,
		Alpha: number?,
		Title: string?,
		Callback: ((color: Color3, alpha: number) -> ())?,
	}
)
	local colorVal: Color3 = swatchCfg.Default or Color3.fromRGB(255, 255, 255)
	local alphaVal: number = swatchCfg.Alpha or 0
	local h, s, v = Color3.toHSV(colorVal)

	local swatchBtn = Create("TextButton", {
		Name = "ColorSwatch",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		Size = UDim2.fromOffset(24, 11),
		Text = "",
		ZIndex = parentRow.ZIndex + 2,
		Parent = rightStack,
	})
	ApplyCrispBorder(swatchBtn, "BorderOuter", false)

	local swatchGrad = ApplyVerticalBevel(swatchBtn, colorVal, DarkenColor(colorVal, 0.56))

	local function RefreshSwatchVisual()
		swatchGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, colorVal),
			ColorSequenceKeypoint.new(1, DarkenColor(colorVal, 0.54)),
		})
	end

	local popupFrame: Frame? = nil
	local function ClosePopup()
		if popupFrame and popupFrame.Parent then
			popupFrame:Destroy()
		end
		popupFrame = nil
	end

	local itemController = {}

	function itemController:SetValue(newColor: Color3, newAlpha: number?)
		if typeof(newColor) == "Color3" then
			colorVal = newColor
			local nh, ns, nv = Color3.toHSV(newColor)
			h, s, v = nh, ns, nv
		end
		if type(newAlpha) == "number" then
			alphaVal = math.clamp(newAlpha, 0, 1)
		end
		RefreshSwatchVisual()
		if swatchCfg.Flag then
			argon.Flags[swatchCfg.Flag] = colorVal
		end
		if swatchCfg.Callback then
			task.spawn(swatchCfg.Callback, colorVal, alphaVal)
		end
	end

	function itemController:GetValue(): (Color3, number)
		return colorVal, alphaVal
	end

	local function OpenPopup()
		if popupFrame and popupFrame.Parent then
			CloseAllPopups()
			return
		end
		CloseAllPopups(ClosePopup)

		local sFactor = math.max(0.4, PopupScale.Scale)
		local rawPos, rawSize = ScreenRect(swatchBtn)
		local absPos = rawPos / sFactor
		local absSize = rawSize / sFactor
		local viewport = GetRawViewport() / sFactor
		local popW, popH = 176, 186
		local px = math.clamp(absPos.X - popW + absSize.X, 8, math.max(8, viewport.X - popW - 8))
		local py = absPos.Y + absSize.Y + 4
		if py + popH > viewport.Y - 8 then
			py = math.max(8, absPos.Y - popH - 4)
		end

		local pop = Create("Frame", {
			Name = "ColorPickerPopup",
			BackgroundColor3 = argon.Theme.GroupBg,
			Position = UDim2.fromOffset(px, py),
			Size = UDim2.fromOffset(popW, popH),
			ZIndex = 520,
			Parent = PopupOverlay,
		})
		popupFrame = pop
		ApplyCrispBorder(pop, "BorderGroup", true)

		Create("TextLabel", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(7, 4),
			Size = UDim2.new(1, -30, 0, 14),
			Font = argon.Font,
			Text = swatchCfg.Title or "Color",
			TextColor3 = argon.Theme.TextPrimary,
			TextSize = 11,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 521,
			Parent = pop,
		})

		local closeBtn = Create("TextButton", {
			AnchorPoint = Vector2.new(1, 0),
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Position = UDim2.new(1, -4, 0, 2),
			Size = UDim2.fromOffset(18, 16),
			Font = argon.Font,
			Text = "x",
			TextColor3 = argon.Theme.TextMuted,
			TextSize = 12,
			ZIndex = 522,
			Parent = pop,
		})
		closeBtn.MouseButton1Click:Connect(function()
			CloseAllPopups()
		end)

		local svBox = Create("TextButton", {
			Name = "SVSquare",
			AutoButtonColor = false,
			BackgroundColor3 = Color3.fromHSV(h, 1, 1),
			Position = UDim2.fromOffset(7, 22),
			Size = UDim2.fromOffset(138, 112),
			Text = "",
			ZIndex = 521,
			Parent = pop,
		})
		ApplyCrispBorder(svBox, "BorderInner", false)

		Create("Frame", {
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 522,
			Parent = svBox,
		}, {
			Create("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})

		Create("Frame", {
			BackgroundColor3 = Color3.fromRGB(0, 0, 0),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 523,
			Parent = svBox,
		}, {
			Create("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(1, 0),
				}),
			}),
		})

		local svCursor = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			Position = UDim2.fromScale(s, 1 - v),
			Size = UDim2.fromOffset(5, 5),
			ZIndex = 525,
			Parent = svBox,
		})
		ApplyCrispBorder(svCursor, "BorderOuter", false)

		local hueBar = Create("TextButton", {
			Name = "HueBar",
			AutoButtonColor = false,
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			Position = UDim2.fromOffset(152, 22),
			Size = UDim2.fromOffset(16, 112),
			Text = "",
			ZIndex = 521,
			Parent = pop,
		})
		ApplyCrispBorder(hueBar, "BorderInner", false)

		Create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 0, 0)),
				ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
				ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
				ColorSequenceKeypoint.new(0.50, Color3.fromRGB(0, 255, 255)),
				ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
				ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
				ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 0, 0)),
			}),
			Parent = hueBar,
		})

		local hueCursor = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			Position = UDim2.new(0.5, 0, h, 0),
			Size = UDim2.new(1, 2, 0, 3),
			ZIndex = 524,
			Parent = hueBar,
		})
		ApplyCrispBorder(hueCursor, "BorderOuter", false)

		local alphaBar = Create("TextButton", {
			Name = "AlphaBar",
			AutoButtonColor = false,
			BackgroundColor3 = argon.Theme.ElementBg,
			Position = UDim2.fromOffset(7, 140),
			Size = UDim2.fromOffset(161, 10),
			Text = "",
			ZIndex = 521,
			Parent = pop,
		})
		ApplyCrispBorder(alphaBar, "BorderInner", false)

		local alphaFill = Create("Frame", {
			BackgroundColor3 = colorVal,
			BorderSizePixel = 0,
			Size = UDim2.new(1 - alphaVal, 0, 1, 0),
			ZIndex = 522,
			Parent = alphaBar,
		})

		local hexInput = Create("TextBox", {
			BackgroundColor3 = argon.Theme.ElementBg,
			Position = UDim2.fromOffset(7, 156),
			Size = UDim2.fromOffset(161, 22),
			ClearTextOnFocus = false,
			Font = argon.Font,
			PlaceholderText = "#FFFFFF",
			Text = ColorToHex(colorVal),
			TextColor3 = argon.Theme.TextPrimary,
			TextSize = 11,
			ZIndex = 522,
			Parent = pop,
		})
		ApplyCrispBorder(hexInput, "BorderInner", false)

		local function SyncColorFromHSV()
			colorVal = Color3.fromHSV(h, s, v)
			svBox.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
			svCursor.Position = UDim2.fromScale(s, 1 - v)
			hueCursor.Position = UDim2.new(0.5, 0, h, 0)
			alphaFill.BackgroundColor3 = colorVal
			alphaFill.Size = UDim2.new(1 - alphaVal, 0, 1, 0)
			hexInput.Text = ColorToHex(colorVal)
			RefreshSwatchVisual()
			if swatchCfg.Flag then
				argon.Flags[swatchCfg.Flag] = colorVal
			end
			if swatchCfg.Callback then
				task.spawn(swatchCfg.Callback, colorVal, alphaVal)
			end
		end

		local draggingSV = false
		local draggingHue = false
		local draggingAlpha = false

		local function UpdateSV(rawPos: Vector3)
			local relX = math.clamp((rawPos.X - svBox.AbsolutePosition.X) / math.max(1, svBox.AbsoluteSize.X), 0, 1)
			local relY = math.clamp((rawPos.Y - svBox.AbsolutePosition.Y) / math.max(1, svBox.AbsoluteSize.Y), 0, 1)
			s = relX
			v = 1 - relY
			SyncColorFromHSV()
		end

		local function UpdateHue(rawPos: Vector3)
			local relY = math.clamp((rawPos.Y - hueBar.AbsolutePosition.Y) / math.max(1, hueBar.AbsoluteSize.Y), 0, 1)
			h = relY
			SyncColorFromHSV()
		end

		local function UpdateAlpha(rawPos: Vector3)
			local relX = math.clamp((rawPos.X - alphaBar.AbsolutePosition.X) / math.max(1, alphaBar.AbsoluteSize.X), 0, 1)
			alphaVal = 1 - relX
			SyncColorFromHSV()
		end

		svBox.InputBegan:Connect(function(input)
			if IsPointerDown(input) then
				draggingSV = true
				UpdateSV(input.Position)
			end
		end)

		hueBar.InputBegan:Connect(function(input)
			if IsPointerDown(input) then
				draggingHue = true
				UpdateHue(input.Position)
			end
		end)

		alphaBar.InputBegan:Connect(function(input)
			if IsPointerDown(input) then
				draggingAlpha = true
				UpdateAlpha(input.Position)
			end
		end)

		local moveConn: RBXScriptConnection
		local endConn: RBXScriptConnection

		moveConn = TrackConnection(UserInputService.InputChanged:Connect(function(input)
			if not pop.Parent then
				moveConn:Disconnect()
				return
			end
			if IsPointerMove(input) then
				if draggingSV then
					UpdateSV(input.Position)
				elseif draggingHue then
					UpdateHue(input.Position)
				elseif draggingAlpha then
					UpdateAlpha(input.Position)
				end
			end
		end))

		endConn = TrackConnection(UserInputService.InputEnded:Connect(function(input)
			if not pop.Parent then
				endConn:Disconnect()
				return
			end
			if IsPointerDown(input) then
				draggingSV = false
				draggingHue = false
				draggingAlpha = false
			end
		end))

		hexInput.FocusLost:Connect(function()
			local parsed = HexToColor(hexInput.Text)
			if parsed then
				local nh, ns, nv = Color3.toHSV(parsed)
				h, s, v = nh, ns, nv
				SyncColorFromHSV()
			else
				hexInput.Text = ColorToHex(colorVal)
			end
		end)
	end

	TrackConnection(swatchBtn.MouseButton1Click:Connect(OpenPopup))

	if swatchCfg.Flag then
		argon.Flags[swatchCfg.Flag] = colorVal
		argon.Items[swatchCfg.Flag] = itemController
	end

	return itemController
end

local function AttachKeybindPill(
	parentRow: GuiObject,
	rightStack: GuiObject,
	bindCfg: {
		Flag: string?,
		Default: (Enum.KeyCode | Enum.UserInputType)?,
		Mode: string?,
		Callback: ((key: any) -> ())?,
		OnChange: ((newKey: any) -> ())?,
	}
)
	local currentKey: any = bindCfg.Default
	local mode: string = bindCfg.Mode or "Toggle"
	local binding = false
	local activeState = false

	local pill = Create("TextButton", {
		Name = "KeybindPill",
		AutoButtonColor = false,
		BackgroundColor3 = argon.Theme.ElementBg,
		Size = UDim2.fromOffset(38, 13),
		Font = argon.Font,
		Text = "[" .. FormatKeyName(currentKey) .. "]",
		TextColor3 = argon.Theme.TextMuted,
		TextSize = 10,
		ZIndex = parentRow.ZIndex + 2,
		Parent = rightStack,
	})
	ApplyCrispBorder(pill, "BorderInner", false)

	local function UpdatePillSize()
		local txt = binding and "[...]" or ("[" .. FormatKeyName(currentKey) .. "]")
		pill.Text = txt
		local w = math.max(26, MeasureText(txt, 10, argon.Font).X + 8)
		pill.Size = UDim2.fromOffset(w, 13)
	end
	UpdatePillSize()

	OnThemeChanged(function()
		if pill.Parent then
			pill.BackgroundColor3 = argon.Theme.ElementBg
			pill.TextColor3 = binding and argon.Theme.Accent or argon.Theme.TextMuted
		end
	end)

	TrackConnection(pill.MouseButton1Click:Connect(function()
		binding = not binding
		argon.IsBindingKey = binding
		pill.TextColor3 = binding and argon.Theme.Accent or argon.Theme.TextMuted
		UpdatePillSize()
	end))

	TrackConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if binding then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
					currentKey = nil
				else
					currentKey = input.KeyCode
				end
				binding = false
				task.defer(function()
					argon.IsBindingKey = false
				end)
				pill.TextColor3 = argon.Theme.TextMuted
				UpdatePillSize()
				if bindCfg.Flag then
					argon.Flags[bindCfg.Flag] = currentKey
				end
				if bindCfg.OnChange then
					task.spawn(bindCfg.OnChange, currentKey)
				end
			elseif
				input.UserInputType == Enum.UserInputType.MouseButton2
				or input.UserInputType == Enum.UserInputType.MouseButton3
			then
				currentKey = input.UserInputType
				binding = false
				task.defer(function()
					argon.IsBindingKey = false
				end)
				pill.TextColor3 = argon.Theme.TextMuted
				UpdatePillSize()
				if bindCfg.Flag then
					argon.Flags[bindCfg.Flag] = currentKey
				end
				if bindCfg.OnChange then
					task.spawn(bindCfg.OnChange, currentKey)
				end
			end
			return
		end

		if gameProcessed or not currentKey then
			return
		end

		local matched = (input.KeyCode == currentKey) or (input.UserInputType == currentKey)
		if matched then
			if mode == "Toggle" then
				activeState = not activeState
			else
				activeState = true
			end
			if bindCfg.Callback then
				task.spawn(bindCfg.Callback, activeState)
			end
		end
	end))

	TrackConnection(UserInputService.InputEnded:Connect(function(input)
		if not binding and currentKey and mode == "Hold" then
			local matched = (input.KeyCode == currentKey) or (input.UserInputType == currentKey)
			if matched then
				activeState = false
				if bindCfg.Callback then
					task.spawn(bindCfg.Callback, false)
				end
			end
		end
	end))

	local controller = {}
	function controller:SetValue(newKey: any)
		currentKey = newKey
		UpdatePillSize()
		if bindCfg.Flag then
			argon.Flags[bindCfg.Flag] = currentKey
		end
		if bindCfg.OnChange then
			task.spawn(bindCfg.OnChange, currentKey)
		end
	end
	function controller:GetValue()
		return currentKey
	end

	if bindCfg.Flag then
		argon.Flags[bindCfg.Flag] = currentKey
		argon.Items[bindCfg.Flag] = controller
	end

	return controller
end

export type WindowConfig = {
	Title: string?,
	Subtext: string?,
	Size: UDim2?,
	MinSize: Vector2?,
	Position: UDim2?,
	ToggleKey: Enum.KeyCode?,
	Theme: (string | { [string]: Color3 })?,
	Folder: string?,
	ConfigFolder: string?,
	UniversalConfigs: boolean?,
	Resizable: boolean?,
	MobileToggle: boolean?,
	AutoScale: boolean?,
	NotificationPosition: (NotificationAnchor | string)?,
	CheckExecutor: boolean?,
	RequiredFunctions: { string }?,
}

function argon:CreateWindow(cfg: WindowConfig?)
	local opts: any = cfg or {}
	if opts.Theme then
		self:SetTheme(opts.Theme)
	end
	if type(opts.Folder) == "string" and opts.Folder ~= "" then
		self.Folder = opts.Folder
	elseif type(opts.ConfigFolder) == "string" and opts.ConfigFolder ~= "" then
		self.Folder = opts.ConfigFolder
	end
	if opts.UniversalConfigs ~= nil then
		self.UniversalConfigs = opts.UniversalConfigs == true
	end
	if opts.AutoScale ~= nil then
		self.AutoScale = opts.AutoScale
	end
	if opts.NotificationPosition then
		self:SetNotificationPosition(opts.NotificationPosition)
	end

	local shouldCheckExec = opts.CheckExecutor
	if shouldCheckExec == nil then
		shouldCheckExec = self.CheckExecutor ~= false
	end
	if shouldCheckExec then
		local checkList = table.clone(LibraryExecutorFunctions)
		for _, fnName in ipairs(self.RequiredFunctions) do
			if not table.find(checkList, fnName) then
				table.insert(checkList, fnName)
			end
		end
		local extraFns = opts.RequiredFunctions or opts.ExecutorFunctions or opts.Functions
		if type(extraFns) == "table" then
			for _, fnName in ipairs(extraFns) do
				if not table.find(checkList, fnName) then
					table.insert(checkList, fnName)
				end
			end
		end
		self:CheckExecutor(checkList, {
			Title = "Executor Unsupported",
			Feature = "UI & script features",
		})
	end

	local initVp      = GetRawViewport()
	local brandTitle  = opts.Title or "argon"
	self.PrimaryWindowTitle = brandTitle
	for _, bar in ipairs(self.InfoBars) do
		if bar and bar.Refresh then
			pcall(function()
				bar:Refresh()
			end)
		end
	end
	local subtextStr  = opts.Subtext or opts.SubTitle or "uid: 11706232031  ~  september 2 $"
	local desiredW    = opts.Size
			and math.floor(opts.Size.X.Scale * initVp.X + opts.Size.X.Offset)
		or 555
	local desiredH    = opts.Size
			and math.floor(opts.Size.Y.Scale * initVp.Y + opts.Size.Y.Offset)
		or 620
	if desiredW <= 0 then
		desiredW = 555
	end
	if desiredH <= 0 then
		desiredH = 620
	end
	local minSize     = opts.MinSize or Vector2.new(340, 320)
	local toggleKey   = opts.ToggleKey or Enum.KeyCode.RightShift
	local isResizable = opts.Resizable ~= false
	local showMobile  = (opts.MobileToggle == true) or (opts.MobileToggle == nil and UserInputService.TouchEnabled)

	local initPos = opts.Position
	local centerX = initPos
			and (initPos.X.Scale * initVp.X + initPos.X.Offset + desiredW * 0.5)
		or math.floor(initVp.X * 0.5)
	local centerY = initPos
			and (initPos.Y.Scale * initVp.Y + initPos.Y.Offset + desiredH * 0.5)
		or math.floor(initVp.Y * 0.5)

	local MainFrame = Create("Frame", {
		Name = "argonWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = self.Theme.WindowBg,
		Position = UDim2.fromOffset(centerX, centerY),
		Size = UDim2.fromOffset(desiredW, desiredH),
		ZIndex = 10,
		Parent = ScreenGui,
	})
	ApplyCrispBorder(MainFrame, "BorderGroup", true)

	local WindowScale = Create("UIScale", {
		Scale = self.Scale,
		Parent = MainFrame,
	})

	table.insert(self.ScaleHooks, function(newScale: number, _oldScale: number, instant: boolean?)
		if not WindowScale.Parent then
			return
		end
		if instant then
			WindowScale.Scale = newScale
		else
			Tween(WindowScale, 0.14, { Scale = newScale }, Enum.EasingStyle.Sine)
		end
	end)

	local HeaderBar = Create("Frame", {
		Name = "HeaderBar",
		BackgroundColor3 = self.Theme.HeaderBg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, 27),
		ZIndex = 12,
		Parent = MainFrame,
	})

	local AccentSeparator = Create("Frame", {
		Name = "AccentLine",
		BackgroundColor3 = self.Theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 27),
		Size = UDim2.new(1, 0, 0, 1),
		ZIndex = 13,
		Parent = MainFrame,
	})

	local TabBar = Create("ScrollingFrame", {
		Name = "TabBar",
		AnchorPoint = Vector2.new(1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.new(1, -10, 0, 0),
		Size = UDim2.fromOffset(10, 27),
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 0,
		ZIndex = 14,
		Parent = HeaderBar,
	})

	local TabListLayout = Create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = TabBar,
	})

	local MetaContainer = Create("Frame", {
		Name = "MetadataCluster",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -24, 1, 0),
		ZIndex = 13,
		Parent = HeaderBar,
	})

	local BrandLabel = Create("TextLabel", {
		Name = "BrandLabel",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(0, 70, 1, 0),
		Font = self.Font,
		Text = brandTitle,
		TextColor3 = self.Theme.TextSecondary,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 14,
		Parent = MetaContainer,
	})

	local SubtextLabel = Create("TextLabel", {
		Name = "SubtextLabel",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(78, 0),
		Size = UDim2.new(1, -78, 1, 0),
		Font = self.Font,
		Text = subtextStr,
		TextColor3 = self.Theme.TextMuted,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 14,
		Parent = MetaContainer,
	})

	local WindowObj = {
		Instance = MainFrame,
		Tabs = {} :: { any },
		ActiveTab = nil :: any,
		ToggleKey = toggleKey,
		Visible = true,
	}

	local function RecalculateHeaderLayout()
		local sFactor = math.max(0.4, WindowScale.Scale)
		local totalW = MainFrame.Size.X.Offset
		if totalW <= 0 then
			totalW = math.floor(MainFrame.AbsoluteSize.X / sFactor)
		end
		if totalW <= 0 then
			totalW = desiredW
		end

		local exactTabsW = 0
		local tabCount = #WindowObj.Tabs
		for idx, t in ipairs(WindowObj.Tabs) do
			local w = MeasureText(t.Name, 13, argon.Font).X + 2
			t.Button.Size = UDim2.fromOffset(w, 27)
			exactTabsW += w
			if idx < tabCount then
				exactTabsW += 10
			end
		end

		local maxTabBarW = math.floor(totalW * 0.65)
		local actualTabBarW = math.clamp(exactTabsW + 2, 0, math.max(40, maxTabBarW))
		TabBar.Size = UDim2.fromOffset(actualTabBarW, 27)
		TabBar.CanvasSize = UDim2.fromOffset(exactTabsW, 27)
		if exactTabsW > actualTabBarW then
			TabListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		else
			TabListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		end

		local availMetaW = math.max(40, totalW - actualTabBarW - 28)
		MetaContainer.Size = UDim2.fromOffset(availMetaW, 27)

		local rawBrandW = MeasureText(BrandLabel.Text, 13, argon.Font).X + 4
		local clampedBrandW = math.min(rawBrandW, math.max(36, availMetaW - 10))
		BrandLabel.Size = UDim2.new(0, clampedBrandW, 1, 0)

		local remainForSubtext = availMetaW - clampedBrandW - 12
		if remainForSubtext < 24 or SubtextLabel.Text == "" then
			SubtextLabel.Visible = false
		else
			SubtextLabel.Visible = true
			SubtextLabel.Position = UDim2.fromOffset(clampedBrandW + 12, 0)
			SubtextLabel.Size = UDim2.new(0, remainForSubtext, 1, 0)
		end
	end

	TrackConnection(MainFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(RecalculateHeaderLayout))

	local PagesHolder = Create("Frame", {
		Name = "PagesHolder",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, 0, 1, -28),
		ZIndex = 11,
		Parent = MainFrame,
	})

	local ResizeGrip: TextButton? = nil
	if isResizable then
		local grip = Create("TextButton", {
			Name = "ResizeGrip",
			AnchorPoint = Vector2.new(1, 1),
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Position = UDim2.new(1, 0, 1, 0),
			Size = UDim2.fromOffset(16, 16),
			Text = "",
			ZIndex = 30,
			Parent = MainFrame,
		})
		ResizeGrip = grip

		Create("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			BackgroundColor3 = self.Theme.BorderInner,
			BorderSizePixel = 0,
			Position = UDim2.new(1, -3, 1, -3),
			Size = UDim2.fromOffset(6, 1),
			ZIndex = 31,
			Parent = grip,
		})
		Create("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			BackgroundColor3 = self.Theme.BorderInner,
			BorderSizePixel = 0,
			Position = UDim2.new(1, -3, 1, -3),
			Size = UDim2.fromOffset(1, 6),
			ZIndex = 31,
			Parent = grip,
		})
	end

	local function UpdateResponsiveColumns()
		local winW = MainFrame.Size.X.Offset
		local singleColumnMode = winW < 420
		for _, tab in ipairs(WindowObj.Tabs) do
			if tab.UpdateColumnLayout then
				tab:UpdateColumnLayout(singleColumnMode)
			end
		end
	end

	local hasCenteredOnce = opts.Position ~= nil
	local function FitWindowToViewport()
		local rawVp = GetRawViewport()

		if self.AutoScale then
			local autoS = 1
			if rawVp.Y < 520 or rawVp.X < 520 then
				autoS = math.clamp(math.min(rawVp.X / 600, rawVp.Y / 640), 0.62, 1)
			elseif rawVp.Y < 680 then
				autoS = math.clamp(rawVp.Y / 680, 0.78, 1)
			end
			self:SetScale(autoS, true)
		end

		local sFactor = math.max(0.4, self.Scale)
		local maxW = math.max(minSize.X, math.floor((rawVp.X - 16) / sFactor))
		local maxH = math.max(minSize.Y, math.floor((rawVp.Y - 16) / sFactor))
		local newW = math.clamp(desiredW, math.min(minSize.X, maxW), maxW)
		local newH = math.clamp(desiredH, math.min(minSize.Y, maxH), maxH)

		MainFrame.Size = UDim2.fromOffset(newW, newH)

		local halfW = (newW * sFactor) * 0.5
		local halfH = (newH * sFactor) * 0.5
		if not hasCenteredOnce then
			hasCenteredOnce = true
			MainFrame.Position = UDim2.fromOffset(math.floor(rawVp.X * 0.5), math.floor(rawVp.Y * 0.5))
		else
			local curX = MainFrame.Position.X.Offset
			local curY = MainFrame.Position.Y.Offset
			local clampedX = math.clamp(curX, halfW + 4, math.max(halfW + 4, rawVp.X - halfW - 4))
			local clampedY = math.clamp(curY, halfH + 4, math.max(halfH + 4, rawVp.Y - halfH - 4))
			MainFrame.Position = UDim2.fromOffset(clampedX, clampedY)
		end

		RecalculateHeaderLayout()
		UpdateResponsiveColumns()
	end

	task.defer(FitWindowToViewport)
	TrackConnection(ScreenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(FitWindowToViewport))

	OnThemeChanged(function()
		if not MainFrame.Parent then
			return
		end
		MainFrame.BackgroundColor3 = self.Theme.WindowBg
		HeaderBar.BackgroundColor3 = self.Theme.HeaderBg
		AccentSeparator.BackgroundColor3 = self.Theme.Accent
		BrandLabel.TextColor3 = self.Theme.TextSecondary
		SubtextLabel.TextColor3 = self.Theme.TextMuted
	end)

	local draggingWindow = false
	local dragStart = Vector2.zero
	local startOffset = Vector2.zero

	TrackConnection(HeaderBar.InputBegan:Connect(function(input)
		if IsPointerDown(input) then
			CloseAllPopups()
			draggingWindow = true
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startOffset = Vector2.new(MainFrame.Position.X.Offset, MainFrame.Position.Y.Offset)
		end
	end))

	local resizingWindow = false
	local resizeStart = Vector2.zero
	local startSize = Vector2.zero
	local startCenter = Vector2.zero

	if ResizeGrip then
		TrackConnection(ResizeGrip.InputBegan:Connect(function(input)
			if IsPointerDown(input) then
				CloseAllPopups()
				resizingWindow = true
				resizeStart = Vector2.new(input.Position.X, input.Position.Y)
				startSize = Vector2.new(MainFrame.Size.X.Offset, MainFrame.Size.Y.Offset)
				startCenter = Vector2.new(MainFrame.Position.X.Offset, MainFrame.Position.Y.Offset)
			end
		end))
	end

	TrackConnection(UserInputService.InputChanged:Connect(function(input)
		if not IsPointerMove(input) then
			return
		end
		local pt = Vector2.new(input.Position.X, input.Position.Y)
		local rawVp = GetRawViewport()
		local sFactor = math.max(0.4, WindowScale.Scale)

		if draggingWindow then
			local delta = pt - dragStart
			local halfW = (MainFrame.Size.X.Offset * sFactor) * 0.5
			local halfH = (MainFrame.Size.Y.Offset * sFactor) * 0.5
			local nx = math.clamp(startOffset.X + delta.X, halfW + 4, math.max(halfW + 4, rawVp.X - halfW - 4))
			local ny = math.clamp(startOffset.Y + delta.Y, halfH + 4, math.max(halfH + 4, rawVp.Y - halfH - 4))
			MainFrame.Position = UDim2.fromOffset(nx, ny)
		elseif resizingWindow then
			local delta = (pt - resizeStart) / sFactor
			local topLeftX = startCenter.X - (startSize.X * sFactor) * 0.5
			local topLeftY = startCenter.Y - (startSize.Y * sFactor) * 0.5
			local maxW = math.max(minSize.X, math.floor((rawVp.X - topLeftX - 6) / sFactor))
			local maxH = math.max(minSize.Y, math.floor((rawVp.Y - topLeftY - 6) / sFactor))
			desiredW = math.clamp(math.floor(startSize.X + delta.X), minSize.X, maxW)
			desiredH = math.clamp(math.floor(startSize.Y + delta.Y), minSize.Y, maxH)
			MainFrame.Size = UDim2.fromOffset(desiredW, desiredH)
			MainFrame.Position = UDim2.fromOffset(
				math.floor(topLeftX + (desiredW * sFactor) * 0.5),
				math.floor(topLeftY + (desiredH * sFactor) * 0.5)
			)
			RecalculateHeaderLayout()
			UpdateResponsiveColumns()
		end
	end))

	TrackConnection(UserInputService.InputEnded:Connect(function(input)
		if IsPointerDown(input) then
			draggingWindow = false
			resizingWindow = false
		end
	end))

	if showMobile then
		local mobileBtn = Create("TextButton", {
			Name = "MobileTogglePill",
			AnchorPoint = Vector2.new(0.5, 0),
			AutoButtonColor = false,
			BackgroundColor3 = self.Theme.HeaderBg,
			Position = UDim2.fromOffset(math.floor(initVp.X * 0.5), 10),
			Size = UDim2.fromOffset(96, 24),
			Font = self.Font,
			Text = brandTitle,
			TextColor3 = self.Theme.TextPrimary,
			TextSize = 12,
			ZIndex = 850,
			Parent = ScreenGui,
		})
		ApplyCrispBorder(mobileBtn, "BorderGroup", true)

		local pillAccent = Create("Frame", {
			BackgroundColor3 = self.Theme.Accent,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 0, 1, -1),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 851,
			Parent = mobileBtn,
		})

		OnThemeChanged(function()
			if mobileBtn.Parent then
				mobileBtn.BackgroundColor3 = self.Theme.HeaderBg
				mobileBtn.TextColor3 = self.Theme.TextPrimary
				pillAccent.BackgroundColor3 = self.Theme.Accent
			end
		end)

		local mDragging = false
		local mMoved = false
		local mStart = Vector2.zero
		local mOrigin = Vector2.zero

		TrackConnection(mobileBtn.InputBegan:Connect(function(input)
			if IsPointerDown(input) then
				mDragging = true
				mMoved = false
				mStart = Vector2.new(input.Position.X, input.Position.Y)
				mOrigin = Vector2.new(mobileBtn.Position.X.Offset, mobileBtn.Position.Y.Offset)
			end
		end))

		TrackConnection(UserInputService.InputChanged:Connect(function(input)
			if mDragging and IsPointerMove(input) then
				local delta = Vector2.new(input.Position.X, input.Position.Y) - mStart
				if delta.Magnitude > 5 then
					mMoved = true
					local vp = GetRawViewport()
					local nx = math.clamp(mOrigin.X + delta.X, 52, vp.X - 52)
					local ny = math.clamp(mOrigin.Y + delta.Y, 6, vp.Y - 30)
					mobileBtn.Position = UDim2.fromOffset(nx, ny)
				end
			end
		end))

		TrackConnection(UserInputService.InputEnded:Connect(function(input)
			if mDragging and IsPointerDown(input) then
				mDragging = false
				if not mMoved then
					WindowObj:Toggle()
				end
			end
		end))
	end

	function WindowObj:SetVisible(state: boolean)
		self.Visible = state
		if not state then
			CloseAllPopups()
		end
		MainFrame.Visible = state
	end

	function WindowObj:Toggle()
		self:SetVisible(not self.Visible)
	end

	function WindowObj:SetTitle(newTitle: string)
		BrandLabel.Text = newTitle
		argon.PrimaryWindowTitle = newTitle
		for _, bar in ipairs(argon.InfoBars) do
			if bar and bar.Refresh then
				pcall(function()
					bar:Refresh()
				end)
			end
		end
		RecalculateHeaderLayout()
	end

	function WindowObj:SetSubtext(newSubtext: string)
		SubtextLabel.Text = newSubtext
		RecalculateHeaderLayout()
	end

	function WindowObj:SetMetadata(newTitle: string?, newSubtext: string?)
		if newTitle then
			BrandLabel.Text = newTitle
			argon.PrimaryWindowTitle = newTitle
			for _, bar in ipairs(argon.InfoBars) do
				if bar and bar.Refresh then
					pcall(function()
						bar:Refresh()
					end)
				end
			end
		end
		if newSubtext then
			SubtextLabel.Text = newSubtext
		end
		RecalculateHeaderLayout()
	end

	function WindowObj:CreateInfoBar(barCfg: InfoBarConfig?)
		return argon:CreateInfoBar(barCfg)
	end

	WindowObj.CreateInfoBanner = WindowObj.CreateInfoBar

	function WindowObj:GetInfoBanner(index: number?)
		return argon:GetInfoBanner(index)
	end

	WindowObj.GetInfoBar = WindowObj.GetInfoBanner

	function WindowObj:CheckExecutor(requiredFunctions: { string }?, options: ExecutorWarningConfig?): (boolean, { string })
		return argon:CheckExecutor(requiredFunctions, options)
	end

	function WindowObj:ExecutorWarning(cfgOrList: ExecutorWarningConfig | { string }): (boolean, { string })
		return argon:ExecutorWarning(cfgOrList)
	end

	function WindowObj:DeleteTab(tabOrName: any): boolean
		local targetIndex: number? = nil
		local targetTab: any = nil
		for idx, t in ipairs(self.Tabs) do
			if t == tabOrName or (type(tabOrName) == "string" and t.Name == tabOrName) then
				targetIndex = idx
				targetTab = t
				break
			end
		end
		if not targetTab or not targetIndex then
			return false
		end

		CloseAllPopups()
		table.remove(self.Tabs, targetIndex)

		for idx, t in ipairs(self.Tabs) do
			if t.Button and t.Button.Parent then
				t.Button.LayoutOrder = idx
			end
		end

		if targetTab.Button and targetTab.Button.Parent then
			targetTab.Button:Destroy()
		end
		if targetTab.Page and targetTab.Page.Parent then
			targetTab.Page:Destroy()
		end

		if self.ActiveTab == targetTab then
			self.ActiveTab = nil
			if #self.Tabs > 0 then
				local nextIdx = math.clamp(targetIndex, 1, #self.Tabs)
				self.Tabs[nextIdx]:Select()
			end
		end

		RecalculateHeaderLayout()
		return true
	end

	WindowObj.RemoveTab = WindowObj.DeleteTab

	TrackConnection(UserInputService.InputBegan:Connect(function(input)
		if
			not argon.IsBindingKey
			and UserInputService:GetFocusedTextBox() == nil
			and input.KeyCode == WindowObj.ToggleKey
		then
			WindowObj:Toggle()
		end
	end))

	function WindowObj:AddTab(tabName: string)
		local tabOrder = #self.Tabs + 1
		local btnW = MeasureText(tabName, 13, argon.Font).X + 2

		local tabBtn = Create("TextButton", {
			Name = "Tab_" .. tabName,
			LayoutOrder = tabOrder,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(btnW, 27),
			Font = argon.Font,
			Text = tabName,
			TextColor3 = argon.Theme.TextMuted,
			TextSize = 13,
			ZIndex = 15,
			Parent = TabBar,
		})

		local pageScroll = Create("ScrollingFrame", {
			Name = "Page_" .. tabName,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(10, 10),
			Size = UDim2.new(1, -20, 1, -18),
			CanvasSize = UDim2.fromOffset(0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = argon.Theme.Accent,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Visible = false,
			ZIndex = 12,
			Parent = PagesHolder,
		})

		TrackConnection(pageScroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			if #argon.OpenPopups > 0 then
				CloseAllPopups()
			end
		end))

		local leftColumn = Create("Frame", {
			Name = "LeftColumn",
			LayoutOrder = 1,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.new(0.5, -6, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 12,
			Parent = pageScroll,
		}, {
			Create("UIListLayout", {
				Padding = UDim.new(0, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Create("UIPadding", {
				PaddingTop = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 10),
			}),
		})

		local rightColumn = Create("Frame", {
			Name = "RightColumn",
			LayoutOrder = 2,
			BackgroundTransparency = 1,
			Position = UDim2.new(0.5, 6, 0, 0),
			Size = UDim2.new(0.5, -6, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 12,
			Parent = pageScroll,
		}, {
			Create("UIListLayout", {
				Padding = UDim.new(0, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Create("UIPadding", {
				PaddingTop = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 10),
			}),
		})

		local singleColLayout: UIListLayout? = nil

		local TabObj = {
			Name = tabName,
			Button = tabBtn,
			Page = pageScroll,
			LeftColumn = leftColumn,
			RightColumn = rightColumn,
			SectionCount = 0,
			Categories = {} :: { [string]: any },
			CategoryOrder = {} :: { string },
			ActiveCategory = nil :: string?,
			CategoryBar = nil :: Frame?,
			CategorySelector = nil :: any,
			AlwaysShowCategory = false,
			_singleColumn = false,
		}

		function TabObj:UpdateColumnLayout(singleColumn: boolean)
			self._singleColumn = singleColumn == true
			local hasCatBar = self.CategoryBar ~= nil
				and (#self.CategoryOrder > 1 or (self.AlwaysShowCategory and #self.CategoryOrder >= 1))
			if self.CategoryBar then
				self.CategoryBar.Visible = hasCatBar
			end
			local topOffset = hasCatBar and 44 or 0

			if self._singleColumn then
				if not singleColLayout then
					singleColLayout = Create("UIListLayout", {
						Padding = UDim.new(0, 6),
						SortOrder = Enum.SortOrder.LayoutOrder,
						Parent = pageScroll,
					})
				end
				leftColumn.Position = UDim2.fromOffset(0, 0)
				leftColumn.Size = UDim2.new(1, -4, 0, 0)
				rightColumn.Position = UDim2.fromOffset(0, 0)
				rightColumn.Size = UDim2.new(1, -4, 0, 0)
			else
				if singleColLayout then
					singleColLayout:Destroy()
					singleColLayout = nil
				end
				leftColumn.Position = UDim2.fromOffset(0, topOffset)
				leftColumn.Size = UDim2.new(0.5, -6, 0, 0)
				rightColumn.Position = UDim2.new(0.5, 6, 0, topOffset)
				rightColumn.Size = UDim2.new(0.5, -6, 0, 0)
			end
		end

		function TabObj:Select()
			CloseAllPopups()
			for _, t in ipairs(WindowObj.Tabs) do
				t.Page.Visible = false
				t.Button.TextColor3 = argon.Theme.TextMuted
			end
			self.Page.Visible = true
			self.Button.TextColor3 = argon.Theme.TextPrimary
			WindowObj.ActiveTab = self
		end

		function TabObj:Delete(): boolean
			return WindowObj:DeleteTab(self)
		end

		TabObj.Remove = TabObj.Delete
		TabObj.Destroy = TabObj.Delete

		TrackConnection(tabBtn.MouseButton1Click:Connect(function()
			TabObj:Select()
		end))

		TrackConnection(tabBtn.MouseEnter:Connect(function()
			if WindowObj.ActiveTab ~= TabObj then
				tabBtn.TextColor3 = argon.Theme.TextSecondary
			end
		end))

		TrackConnection(tabBtn.MouseLeave:Connect(function()
			if WindowObj.ActiveTab ~= TabObj then
				tabBtn.TextColor3 = argon.Theme.TextMuted
			end
		end))

		OnThemeChanged(function()
			if not tabBtn.Parent then
				return
			end
			pageScroll.ScrollBarImageColor3 = argon.Theme.Accent
			if WindowObj.ActiveTab == TabObj then
				tabBtn.TextColor3 = argon.Theme.TextPrimary
			else
				tabBtn.TextColor3 = argon.Theme.TextMuted
			end
		end)

		table.insert(self.Tabs, TabObj)
		if #self.Tabs == 1 then
			TabObj:Select()
		end
		RecalculateHeaderLayout()

		export type SectionConfig = {
			Name: string?,
			Title: string?,
			Side: string?,
		}

		function TabObj:AddSection(secCfg: SectionConfig | string, sideArg: string?)
			self.SectionCount += 1
			local title = type(secCfg) == "string" and secCfg or (secCfg.Title or secCfg.Name or "Section")
			local side = (type(secCfg) == "table" and secCfg.Side) or sideArg or "Left"
			local parentCol = (side:lower() == "right") and self.RightColumn or self.LeftColumn

			local sectionFrame = Create("Frame", {
				Name = "Section_" .. title,
				LayoutOrder = self.SectionCount,
				BackgroundColor3 = argon.Theme.GroupBg,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				ZIndex = 14,
				Parent = parentCol,
			})
			ApplyCrispBorder(sectionFrame, "BorderGroup", true)

			local titleWidth = MeasureText(title, 12, argon.Font).X + 8
			local titleMask = Create("Frame", {
				Name = "HeaderBreakMask",
				BackgroundColor3 = argon.Theme.GroupBg,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(9, -7),
				Size = UDim2.fromOffset(titleWidth, 13),
				ZIndex = 16,
				Parent = sectionFrame,
			})

			local titleLabel = Create("TextLabel", {
				Name = "SectionTitle",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(3, 0),
				Size = UDim2.new(1, -6, 1, 0),
				Font = argon.Font,
				Text = title,
				TextColor3 = argon.Theme.TextPrimary,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 17,
				Parent = titleMask,
			})

			local itemContainer = Create("Frame", {
				Name = "Items",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				ZIndex = 15,
				Parent = sectionFrame,
			}, {
				Create("UIListLayout", {
					Padding = UDim.new(0, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Create("UIPadding", {
					PaddingTop = UDim.new(0, 12),
					PaddingBottom = UDim.new(0, 10),
					PaddingLeft = UDim.new(0, 10),
					PaddingRight = UDim.new(0, 10),
				}),
			})

			OnThemeChanged(function()
				if not sectionFrame.Parent then
					return
				end
				sectionFrame.BackgroundColor3 = argon.Theme.GroupBg
				titleMask.BackgroundColor3 = argon.Theme.GroupBg
				titleLabel.TextColor3 = argon.Theme.TextPrimary
			end)

			local SectionObj = {
				Instance = sectionFrame,
				Container = itemContainer,
				ItemOrder = 0,
			}

			local function NextOrder(): number
				SectionObj.ItemOrder += 1
				return SectionObj.ItemOrder
			end

			export type ToggleConfig = {
				Name: string?,
				Text: string?,
				Flag: string?,
				Default: boolean?,
				Callback: ((state: boolean) -> ())?,
			}

			function SectionObj:AddToggle(tCfg: ToggleConfig)
				local labelText = tCfg.Text or tCfg.Name or "Toggle"
				local state = tCfg.Default == true

				local row = Create("Frame", {
					Name = "Toggle_" .. labelText,
					LayoutOrder = NextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 16),
					ZIndex = 16,
					Parent = itemContainer,
				})

				local hitButton = Create("TextButton", {
					Name = "Hitbox",
					AutoButtonColor = false,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					Text = "",
					ZIndex = 17,
					Parent = row,
				})

				local box = Create("Frame", {
					Name = "Checkbox",
					AnchorPoint = Vector2.new(0, 0.5),
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					Position = UDim2.new(0, 0, 0.5, 0),
					Size = UDim2.fromOffset(8, 8),
					ZIndex = 17,
					Parent = row,
				})
				ApplyCrispBorder(box, "BorderOuter", false)

				local boxGrad = ApplyVerticalBevel(
					box,
					state and argon.Theme.Accent or argon.Theme.ElementBg,
					state and argon.Theme.AccentDark or DarkenColor(argon.Theme.ElementBg, 0.72)
				)

				local textLabel = Create("TextLabel", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(17, 0),
					Size = UDim2.new(1, -18, 1, 0),
					Font = argon.Font,
					Text = labelText,
					TextColor3 = state and argon.Theme.TextPrimary or argon.Theme.TextSecondary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 17,
					Parent = row,
				})

				local rightStack = Create("Frame", {
					Name = "Attachments",
					AnchorPoint = Vector2.new(1, 0.5),
					BackgroundTransparency = 1,
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.fromOffset(0, 13),
					ZIndex = 17,
					Parent = row,
				})

				local rightLayout = Create("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Right,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 5),
					SortOrder = Enum.SortOrder.LayoutOrder,
					Parent = rightStack,
				})

				local function SyncAttachmentWidth()
					local sFactor = math.max(0.4, WindowScale.Scale)
					local attW = math.ceil(rightLayout.AbsoluteContentSize.X / sFactor)
					if attW > 0 then
						rightStack.Size = UDim2.fromOffset(attW, 13)
						textLabel.Size = UDim2.new(1, -(18 + attW + 6), 1, 0)
						hitButton.Size = UDim2.new(1, -(attW + 6), 1, 0)
					else
						rightStack.Size = UDim2.fromOffset(0, 13)
						textLabel.Size = UDim2.new(1, -18, 1, 0)
						hitButton.Size = UDim2.new(1, 0, 1, 0)
					end
				end

				TrackConnection(rightLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(SyncAttachmentWidth))

				local function RefreshToggleVisual()
					if state then
						boxGrad.Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, argon.Theme.Accent),
							ColorSequenceKeypoint.new(1, argon.Theme.AccentDark),
						})
						textLabel.TextColor3 = argon.Theme.TextPrimary
					else
						boxGrad.Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, argon.Theme.ElementBg),
							ColorSequenceKeypoint.new(1, DarkenColor(argon.Theme.ElementBg, 0.72)),
						})
						textLabel.TextColor3 = argon.Theme.TextSecondary
					end
				end

				OnThemeChanged(function()
					if row.Parent then
						RefreshToggleVisual()
					end
				end)

				local ToggleController = {}

				function ToggleController:SetValue(newVal: boolean)
					state = newVal == true
					RefreshToggleVisual()
					if tCfg.Flag then
						argon.Flags[tCfg.Flag] = state
					end
					if tCfg.Callback then
						task.spawn(tCfg.Callback, state)
					end
				end

				function ToggleController:GetValue(): boolean
					return state
				end

				function ToggleController:AddColorPicker(cpCfg: {
					Flag: string?,
					Default: Color3?,
					Alpha: number?,
					Title: string?,
					Callback: ((color: Color3, alpha: number) -> ())?,
				})
					AttachColorPicker(row, rightStack, {
						Flag = cpCfg.Flag,
						Default = cpCfg.Default,
						Alpha = cpCfg.Alpha,
						Title = cpCfg.Title or labelText,
						Callback = cpCfg.Callback,
					})
					SyncAttachmentWidth()
					return ToggleController
				end

				function ToggleController:AddKeybind(kbCfg: {
					Flag: string?,
					Default: (Enum.KeyCode | Enum.UserInputType)?,
					Mode: string?,
					Callback: ((active: boolean) -> ())?,
					OnChange: ((newKey: any) -> ())?,
				})
					AttachKeybindPill(row, rightStack, {
						Flag = kbCfg.Flag,
						Default = kbCfg.Default,
						Mode = kbCfg.Mode,
						Callback = function(active)
							if (kbCfg.Mode or "Toggle") == "Toggle" then
								ToggleController:SetValue(not state)
							else
								ToggleController:SetValue(active)
							end
							if kbCfg.Callback then
								kbCfg.Callback(active)
							end
						end,
						OnChange = kbCfg.OnChange,
					})
					SyncAttachmentWidth()
					return ToggleController
				end

				TrackConnection(hitButton.MouseButton1Click:Connect(function()
					ToggleController:SetValue(not state)
				end))

				TrackConnection(hitButton.MouseEnter:Connect(function()
					if not state then
						textLabel.TextColor3 = argon.Theme.TextPrimary
					end
				end))

				TrackConnection(hitButton.MouseLeave:Connect(function()
					if not state then
						textLabel.TextColor3 = argon.Theme.TextSecondary
					end
				end))

				if tCfg.Flag then
					argon.Flags[tCfg.Flag] = state
					argon.Items[tCfg.Flag] = ToggleController
				end

				return ToggleController
			end

			export type ColorRowConfig = {
				Name: string?,
				Text: string?,
				Flag: string?,
				Default: Color3?,
				Alpha: number?,
				Callback: ((color: Color3, alpha: number) -> ())?,
			}

			function SectionObj:AddColorPicker(cCfg: ColorRowConfig)
				local labelText = cCfg.Text or cCfg.Name or "Color"

				local row = Create("Frame", {
					Name = "ColorRow_" .. labelText,
					LayoutOrder = NextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 16),
					ZIndex = 16,
					Parent = itemContainer,
				})

				local textLabel = Create("TextLabel", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(0, 0),
					Size = UDim2.new(1, -30, 1, 0),
					Font = argon.Font,
					Text = labelText,
					TextColor3 = argon.Theme.TextSecondary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 17,
					Parent = row,
				})

				OnThemeChanged(function()
					if textLabel.Parent then
						textLabel.TextColor3 = argon.Theme.TextSecondary
					end
				end)

				local rightStack = Create("Frame", {
					AnchorPoint = Vector2.new(1, 0.5),
					BackgroundTransparency = 1,
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.fromOffset(28, 13),
					ZIndex = 17,
					Parent = row,
				}, {
					Create("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 5),
					}),
				})

				return AttachColorPicker(row, rightStack, {
					Flag = cCfg.Flag,
					Default = cCfg.Default,
					Alpha = cCfg.Alpha,
					Title = labelText,
					Callback = cCfg.Callback,
				})
			end

			export type SliderConfig = {
				Name: string?,
				Text: string?,
				Flag: string?,
				Min: number?,
				Max: number?,
				Default: number?,
				Step: number?,
				Decimals: number?,
				Suffix: string?,
				Callback: ((val: number) -> ())?,
			}

			function SectionObj:AddSlider(sCfg: SliderConfig)
				local labelText = sCfg.Text or sCfg.Name or "Slider"
				local minVal = sCfg.Min or 0
				local maxVal = sCfg.Max or 100
				local decimals = sCfg.Decimals or 0
				local step = sCfg.Step or (1 / (10 ^ decimals))
				local suffix = sCfg.Suffix or ""
				local currentVal = math.clamp(sCfg.Default or minVal, minVal, maxVal)

				local holder = Create("Frame", {
					Name = "Slider_" .. labelText,
					LayoutOrder = NextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 28),
					ZIndex = 16,
					Parent = itemContainer,
				})

				local titleLbl = Create("TextLabel", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(0, 0),
					Size = UDim2.new(1, 0, 0, 13),
					Font = argon.Font,
					Text = labelText,
					TextColor3 = argon.Theme.TextSecondary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 17,
					Parent = holder,
				})

				local minusBtn = Create("TextButton", {
					Name = "MinusStep",
					AutoButtonColor = false,
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(0, 13),
					Size = UDim2.fromOffset(18, 15),
					Font = argon.Font,
					Text = "-",
					TextColor3 = argon.Theme.TextMuted,
					TextSize = 12,
					ZIndex = 18,
					Parent = holder,
				})

				local plusBtn = Create("TextButton", {
					Name = "PlusStep",
					AnchorPoint = Vector2.new(1, 0),
					AutoButtonColor = false,
					BackgroundTransparency = 1,
					Position = UDim2.new(1, 0, 0, 13),
					Size = UDim2.fromOffset(18, 15),
					Font = argon.Font,
					Text = "+",
					TextColor3 = argon.Theme.TextMuted,
					TextSize = 12,
					ZIndex = 18,
					Parent = holder,
				})

				local trackHitbox = Create("TextButton", {
					Name = "TrackHitbox",
					AutoButtonColor = false,
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(20, 13),
					Size = UDim2.new(1, -40, 0, 15),
					Text = "",
					ZIndex = 17,
					Parent = holder,
				})

				local trackBar = Create("Frame", {
					Name = "Track",
					AnchorPoint = Vector2.new(0, 0.5),
					BackgroundColor3 = argon.Theme.ElementBg,
					Position = UDim2.new(0, 0, 0.5, 0),
					Size = UDim2.new(1, 0, 0, 5),
					ZIndex = 17,
					Parent = trackHitbox,
				})
				ApplyCrispBorder(trackBar, "BorderOuter", false)

				local fillBar = Create("Frame", {
					Name = "Fill",
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BorderSizePixel = 0,
					Size = UDim2.new(0, 0, 1, 0),
					ZIndex = 18,
					Parent = trackBar,
				})

				local fillGrad = ApplyVerticalBevel(fillBar, argon.Theme.Accent, argon.Theme.AccentDark)

				local valueLabel = Create("TextLabel", {
					Name = "InlineValue",
					AnchorPoint = Vector2.new(0.5, 0.5),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 1,
					Position = UDim2.new(0, 0, 0.5, 0),
					Size = UDim2.fromOffset(0, 12),
					Font = argon.Font,
					Text = "",
					TextColor3 = argon.Theme.TextPrimary,
					TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
					TextStrokeTransparency = 0.15,
					TextSize = 11,
					ZIndex = 20,
					Parent = trackBar,
				})

				local function FormatNumber(n: number): string
					local fmt = string.format("%." .. tostring(decimals) .. "f", n)
					if decimals > 0 then
						fmt = fmt:gsub("%.?0+$", "")
					end
					if fmt == "-0" then
						fmt = "0"
					end
					return fmt .. suffix
				end

				local function RefreshSliderVisual()
					local alpha = math.clamp((currentVal - minVal) / math.max(1e-6, maxVal - minVal), 0, 1)
					fillBar.Size = UDim2.new(alpha, 0, 1, 0)
					local txt = FormatNumber(currentVal)
					valueLabel.Text = txt

					local anchorX = alpha
					if alpha < 0.12 then
						anchorX = 0
					elseif alpha > 0.88 then
						anchorX = 1
					else
						anchorX = 0.5
					end
					valueLabel.AnchorPoint = Vector2.new(anchorX, 0.5)
					valueLabel.Position = UDim2.new(alpha, 0, 0.5, 0)

					fillGrad.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, argon.Theme.Accent),
						ColorSequenceKeypoint.new(1, argon.Theme.AccentDark),
					})
				end
				RefreshSliderVisual()

				OnThemeChanged(function()
					if not holder.Parent then
						return
					end
					titleLbl.TextColor3 = argon.Theme.TextSecondary
					minusBtn.TextColor3 = argon.Theme.TextMuted
					plusBtn.TextColor3 = argon.Theme.TextMuted
					trackBar.BackgroundColor3 = argon.Theme.ElementBg
					valueLabel.TextColor3 = argon.Theme.TextPrimary
					RefreshSliderVisual()
				end)

				local SliderController = {}

				function SliderController:SetValue(newVal: number)
					local snapped = math.round((newVal - minVal) / step) * step + minVal
					local mult = 10 ^ decimals
					currentVal = math.clamp(math.round(snapped * mult) / mult, minVal, maxVal)
					RefreshSliderVisual()
					if sCfg.Flag then
						argon.Flags[sCfg.Flag] = currentVal
					end
					if sCfg.Callback then
						task.spawn(sCfg.Callback, currentVal)
					end
				end

				function SliderController:GetValue(): number
					return currentVal
				end

				local draggingSlider = false
				local frozenTrackLeft = 0
				local frozenTrackWidth = 1

				local function UpdateFromPointer(rawX: number)
					local rel = math.clamp((rawX - frozenTrackLeft) / math.max(1, frozenTrackWidth), 0, 1)
					SliderController:SetValue(minVal + (maxVal - minVal) * rel)
				end

				TrackConnection(trackHitbox.InputBegan:Connect(function(input)
					if IsPointerDown(input) then
						draggingSlider = true
						frozenTrackLeft = trackBar.AbsolutePosition.X
						frozenTrackWidth = math.max(1, trackBar.AbsoluteSize.X)
						UpdateFromPointer(input.Position.X)
					end
				end))

				TrackConnection(UserInputService.InputChanged:Connect(function(input)
					if draggingSlider and IsPointerMove(input) then
						UpdateFromPointer(input.Position.X)
					end
				end))

				TrackConnection(UserInputService.InputEnded:Connect(function(input)
					if IsPointerDown(input) then
						draggingSlider = false
					end
				end))

				TrackConnection(minusBtn.MouseButton1Click:Connect(function()
					SliderController:SetValue(currentVal - step)
				end))

				TrackConnection(plusBtn.MouseButton1Click:Connect(function()
					SliderController:SetValue(currentVal + step)
				end))

				if sCfg.Flag then
					argon.Flags[sCfg.Flag] = currentVal
					argon.Items[sCfg.Flag] = SliderController
				end

				return SliderController
			end

			export type DropdownConfig = {
				Name: string?,
				Text: string?,
				Flag: string?,
				Options: { string }?,
				Items: { string }?,
				Default: (string | { string })?,
				Multi: boolean?,
				AllowNull: boolean?,
				Callback: ((val: any) -> ())?,
			}

			function SectionObj:AddDropdown(dCfg: DropdownConfig)
				local labelText = dCfg.Text or dCfg.Name or "Dropdown"
				local options: { string } = dCfg.Options or dCfg.Items or {}
				local isMulti = dCfg.Multi == true

				local selectedSingle: string? = nil
				local selectedMulti: { [string]: boolean } = {}

				if isMulti then
					if type(dCfg.Default) == "table" then
						for _, item in ipairs(dCfg.Default) do
							selectedMulti[item] = true
						end
					elseif type(dCfg.Default) == "string" and dCfg.Default ~= "" then
						selectedMulti[dCfg.Default] = true
					end
				else
					if type(dCfg.Default) == "string" then
						selectedSingle = dCfg.Default
					elseif not dCfg.AllowNull and #options > 0 then
						selectedSingle = options[1]
					end
				end

				local holder = Create("Frame", {
					Name = "Dropdown_" .. labelText,
					LayoutOrder = NextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 34),
					ZIndex = 16,
					Parent = itemContainer,
				})

				local titleLbl = Create("TextLabel", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(4, 0),
					Size = UDim2.new(1, -8, 0, 13),
					Font = argon.Font,
					Text = labelText,
					TextColor3 = argon.Theme.TextSecondary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 17,
					Parent = holder,
				})

				local boxBtn = Create("TextButton", {
					Name = "DropdownBox",
					AutoButtonColor = false,
					BackgroundColor3 = argon.Theme.ElementBg,
					Position = UDim2.fromOffset(4, 15),
					Size = UDim2.new(1, -8, 0, 18),
					Text = "",
					ZIndex = 17,
					Parent = holder,
				})
				ApplyCrispBorder(boxBtn, "BorderInner", true)
				ApplyVerticalBevel(boxBtn, Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 200, 210))

				local displayLbl = Create("TextLabel", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(6, 0),
					Size = UDim2.new(1, -22, 1, 0),
					Font = argon.Font,
					Text = "",
					TextColor3 = argon.Theme.TextPrimary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 18,
					Parent = boxBtn,
				})

				local arrowLbl = Create("TextLabel", {
					AnchorPoint = Vector2.new(1, 0),
					BackgroundTransparency = 1,
					Position = UDim2.new(1, -5, 0, 0),
					Size = UDim2.new(0, 12, 1, 0),
					Font = argon.Font,
					Text = "v",
					TextColor3 = argon.Theme.TextMuted,
					TextSize = 10,
					ZIndex = 18,
					Parent = boxBtn,
				})

				local function FormatDisplayString(): string
					if isMulti then
						local activeList = {}
						for _, opt in ipairs(options) do
							if selectedMulti[opt] then
								table.insert(activeList, opt)
							end
						end
						if #activeList == 0 then
							return "None"
						end
						return table.concat(activeList, ", ")
					else
						return selectedSingle or "None"
					end
				end

				local function GetExportValue(): any
					if isMulti then
						local out = {}
						for _, opt in ipairs(options) do
							if selectedMulti[opt] then
								table.insert(out, opt)
							end
						end
						return out
					end
					return selectedSingle
				end

				local function RefreshDropdownText()
					local txt = FormatDisplayString()
					displayLbl.Text = txt
					displayLbl.TextColor3 = (txt == "None") and argon.Theme.TextMuted or argon.Theme.TextPrimary
				end
				RefreshDropdownText()

				OnThemeChanged(function()
					if not holder.Parent then
						return
					end
					titleLbl.TextColor3 = argon.Theme.TextSecondary
					boxBtn.BackgroundColor3 = argon.Theme.ElementBg
					arrowLbl.TextColor3 = argon.Theme.TextMuted
					RefreshDropdownText()
				end)

				local listPopup: Frame? = nil
				local function CloseList()
					if listPopup and listPopup.Parent then
						listPopup:Destroy()
					end
					listPopup = nil
					if arrowLbl.Parent then
						arrowLbl.Text = "v"
						arrowLbl.TextColor3 = argon.Theme.TextMuted
					end
				end

				local DropdownController = {}

				function DropdownController:SetValue(val: any)
					if isMulti then
						table.clear(selectedMulti)
						if type(val) == "table" then
							for k, v in pairs(val) do
								if type(k) == "number" and type(v) == "string" then
									selectedMulti[v] = true
								elseif type(k) == "string" and v == true then
									selectedMulti[k] = true
								end
							end
						elseif type(val) == "string" and val ~= "" then
							selectedMulti[val] = true
						end
					else
						selectedSingle = val
					end
					RefreshDropdownText()
					local exported = GetExportValue()
					if dCfg.Flag then
						argon.Flags[dCfg.Flag] = exported
					end
					if dCfg.Callback then
						task.spawn(dCfg.Callback, exported)
					end
				end

				function DropdownController:GetValue(): any
					return GetExportValue()
				end

				function DropdownController:SetOptions(newOptions: { string })
					options = newOptions
					CloseAllPopups()
					RefreshDropdownText()
				end

				local function OpenList()
					if listPopup and listPopup.Parent then
						CloseAllPopups()
						return
					end
					CloseAllPopups(CloseList)
					arrowLbl.Text = "^"
					arrowLbl.TextColor3 = argon.Theme.Accent

					local sFactor = math.max(0.4, PopupScale.Scale)
					local rawPos, rawSize = ScreenRect(boxBtn)
					local absPos = rawPos / sFactor
					local absSize = rawSize / sFactor
					local vp = GetRawViewport() / sFactor
					local itemHeight = UserInputService.TouchEnabled and 22 or 19
					local headerHeight = isMulti and 20 or 0
					local listBodyH = math.min(#options * itemHeight + 4, 152)
					local totalHeight = listBodyH + headerHeight

					local py = absPos.Y + absSize.Y + 2
					if py + totalHeight > vp.Y - 8 and (absPos.Y - totalHeight - 2) > 8 then
						py = absPos.Y - totalHeight - 2
					end

					local pop = Create("Frame", {
						Name = "DropdownMenu",
						BackgroundColor3 = argon.Theme.ElementBg,
						Position = UDim2.fromOffset(absPos.X, py),
						Size = UDim2.fromOffset(absSize.X, totalHeight),
						ZIndex = 530,
						Parent = PopupOverlay,
					})
					listPopup = pop
					ApplyCrispBorder(pop, "BorderInner", true)

					local optionCheckFrames: { [string]: Frame } = {}
					local optionButtons: { [string]: TextButton } = {}

					local function SyncMultiRowVisuals()
						for _, opt in ipairs(options) do
							local active = selectedMulti[opt] == true
							local btn = optionButtons[opt]
							local chk = optionCheckFrames[opt]
							if btn then
								btn.TextColor3 = active and argon.Theme.TextPrimary or argon.Theme.TextSecondary
								btn.BackgroundColor3 = active and argon.Theme.ElementHover or argon.Theme.ElementBg
							end
							if chk then
								chk.BackgroundColor3 = active and argon.Theme.Accent or argon.Theme.GroupBg
							end
						end
					end

					if isMulti then
						local topBar = Create("Frame", {
							BackgroundColor3 = argon.Theme.HeaderBg,
							BorderSizePixel = 0,
							Size = UDim2.new(1, 0, 0, headerHeight),
							ZIndex = 532,
							Parent = pop,
						})

						Create("Frame", {
							BackgroundColor3 = argon.Theme.BorderInner,
							BorderSizePixel = 0,
							Position = UDim2.new(0, 0, 1, -1),
							Size = UDim2.new(1, 0, 0, 1),
							ZIndex = 533,
							Parent = topBar,
						})

						local allBtn = Create("TextButton", {
							AutoButtonColor = false,
							BackgroundTransparency = 1,
							Position = UDim2.fromOffset(6, 0),
							Size = UDim2.fromOffset(28, headerHeight),
							Font = argon.Font,
							Text = "All",
							TextColor3 = argon.Theme.TextMuted,
							TextSize = 11,
							TextXAlignment = Enum.TextXAlignment.Left,
							ZIndex = 533,
							Parent = topBar,
						})

						local clearBtn = Create("TextButton", {
							AutoButtonColor = false,
							BackgroundTransparency = 1,
							Position = UDim2.fromOffset(36, 0),
							Size = UDim2.fromOffset(42, headerHeight),
							Font = argon.Font,
							Text = "Clear",
							TextColor3 = argon.Theme.TextMuted,
							TextSize = 11,
							TextXAlignment = Enum.TextXAlignment.Left,
							ZIndex = 533,
							Parent = topBar,
						})

						local doneBtn = Create("TextButton", {
							AnchorPoint = Vector2.new(1, 0),
							AutoButtonColor = false,
							BackgroundTransparency = 1,
							Position = UDim2.new(1, -6, 0, 0),
							Size = UDim2.fromOffset(44, headerHeight),
							Font = argon.Font,
							Text = "Done x",
							TextColor3 = argon.Theme.Accent,
							TextSize = 11,
							TextXAlignment = Enum.TextXAlignment.Right,
							ZIndex = 533,
							Parent = topBar,
						})

						allBtn.MouseButton1Click:Connect(function()
							for _, opt in ipairs(options) do
								selectedMulti[opt] = true
							end
							SyncMultiRowVisuals()
							RefreshDropdownText()
							local exported = GetExportValue()
							if dCfg.Flag then
								argon.Flags[dCfg.Flag] = exported
							end
							if dCfg.Callback then
								task.spawn(dCfg.Callback, exported)
							end
						end)

						clearBtn.MouseButton1Click:Connect(function()
							table.clear(selectedMulti)
							SyncMultiRowVisuals()
							RefreshDropdownText()
							local exported = GetExportValue()
							if dCfg.Flag then
								argon.Flags[dCfg.Flag] = exported
							end
							if dCfg.Callback then
								task.spawn(dCfg.Callback, exported)
							end
						end)

						doneBtn.MouseButton1Click:Connect(function()
							CloseAllPopups()
						end)
					end

					local scroll = Create("ScrollingFrame", {
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						Position = UDim2.fromOffset(2, headerHeight + 2),
						Size = UDim2.new(1, -4, 1, -(headerHeight + 4)),
						CanvasSize = UDim2.fromOffset(0, #options * itemHeight),
						ScrollBarThickness = 2,
						ScrollBarImageColor3 = argon.Theme.Accent,
						ZIndex = 531,
						Parent = pop,
					}, {
						Create("UIListLayout", {
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					})

					for idx, opt in ipairs(options) do
						local isSelected = isMulti and (selectedMulti[opt] == true) or (selectedSingle == opt)

						local optBtn = Create("TextButton", {
							LayoutOrder = idx,
							AutoButtonColor = false,
							BackgroundColor3 = isSelected and argon.Theme.ElementHover or argon.Theme.ElementBg,
							BorderSizePixel = 0,
							Size = UDim2.new(1, 0, 0, itemHeight),
							Font = argon.Font,
							Text = isMulti and ("      " .. opt) or ("  " .. opt),
							TextColor3 = isSelected
								and (isMulti and argon.Theme.TextPrimary or argon.Theme.Accent)
								or argon.Theme.TextSecondary,
							TextSize = 12,
							TextTruncate = Enum.TextTruncate.AtEnd,
							TextXAlignment = Enum.TextXAlignment.Left,
							ZIndex = 532,
							Parent = scroll,
						})
						optionButtons[opt] = optBtn

						if isMulti then
							local miniBox = Create("Frame", {
								AnchorPoint = Vector2.new(0, 0.5),
								BackgroundColor3 = isSelected and argon.Theme.Accent or argon.Theme.GroupBg,
								Position = UDim2.new(0, 6, 0.5, 0),
								Size = UDim2.fromOffset(7, 7),
								ZIndex = 533,
								Parent = optBtn,
							})
							ApplyCrispBorder(miniBox, "BorderOuter", false)
							optionCheckFrames[opt] = miniBox
						end

						optBtn.MouseEnter:Connect(function()
							optBtn.BackgroundColor3 = argon.Theme.ElementHover
						end)

						optBtn.MouseLeave:Connect(function()
							local activeNow = isMulti and (selectedMulti[opt] == true) or (selectedSingle == opt)
							optBtn.BackgroundColor3 = activeNow and argon.Theme.ElementHover or argon.Theme.ElementBg
						end)

						optBtn.MouseButton1Click:Connect(function()
							if isMulti then
								selectedMulti[opt] = not selectedMulti[opt]
								SyncMultiRowVisuals()
								RefreshDropdownText()
								local exported = GetExportValue()
								if dCfg.Flag then
									argon.Flags[dCfg.Flag] = exported
								end
								if dCfg.Callback then
									task.spawn(dCfg.Callback, exported)
								end
							else
								if selectedSingle == opt and dCfg.AllowNull then
									DropdownController:SetValue(nil)
								else
									DropdownController:SetValue(opt)
								end
								CloseAllPopups()
							end
						end)
					end
				end

				TrackConnection(boxBtn.MouseButton1Click:Connect(OpenList))

				if dCfg.Flag then
					argon.Flags[dCfg.Flag] = GetExportValue()
					argon.Items[dCfg.Flag] = DropdownController
				end

				return DropdownController
			end

			export type ButtonConfig = {
				Name: string?,
				Text: string?,
				Confirm: boolean?,
				ConfirmText: string?,
				LayoutOrder: number?,
				Callback: (() -> ())?,
			}

			function SectionObj:AddButton(bCfg: ButtonConfig)
				local labelText = bCfg.Text or bCfg.Name or "Button"

				local holder = Create("Frame", {
					Name = "Button_" .. labelText,
					LayoutOrder = bCfg.LayoutOrder or NextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 20),
					ZIndex = 16,
					Parent = itemContainer,
				})

				local btn = Create("TextButton", {
					AutoButtonColor = false,
					BackgroundColor3 = argon.Theme.ElementBg,
					Position = UDim2.fromOffset(4, 1),
					Size = UDim2.new(1, -8, 0, 18),
					Font = argon.Font,
					Text = labelText,
					TextColor3 = argon.Theme.TextPrimary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					ZIndex = 17,
					Parent = holder,
				})
				ApplyCrispBorder(btn, "BorderInner", true)
				ApplyVerticalBevel(btn, Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 200))

				OnThemeChanged(function()
					if btn.Parent then
						btn.BackgroundColor3 = argon.Theme.ElementBg
						btn.TextColor3 = argon.Theme.TextPrimary
					end
				end)

				local confirming = false
				TrackConnection(btn.MouseEnter:Connect(function()
					btn.BackgroundColor3 = argon.Theme.ElementHover
				end))

				TrackConnection(btn.MouseLeave:Connect(function()
					btn.BackgroundColor3 = argon.Theme.ElementBg
					if confirming then
						confirming = false
						btn.Text = labelText
						btn.TextColor3 = argon.Theme.TextPrimary
					end
				end))

				TrackConnection(btn.MouseButton1Click:Connect(function()
					if bCfg.Confirm and not confirming then
						confirming = true
						btn.Text = bCfg.ConfirmText or ("Confirm " .. labelText .. "?")
						btn.TextColor3 = argon.Theme.Warning
						return
					end
					confirming = false
					btn.Text = labelText
					btn.TextColor3 = argon.Theme.Accent
					task.delay(0.12, function()
						if btn.Parent then
							btn.TextColor3 = argon.Theme.TextPrimary
						end
					end)
					if bCfg.Callback then
						task.spawn(bCfg.Callback)
					end
				end))

				local ButtonController = {}
				function ButtonController:SetText(newText: string)
					labelText = newText
					btn.Text = newText
				end
				return ButtonController
			end

			export type InputConfig = {
				Name: string?,
				Text: string?,
				Flag: string?,
				Default: string?,
				Placeholder: string?,
				ClearOnFocus: boolean?,
				Callback: ((val: string) -> ())?,
			}

			function SectionObj:AddInput(iCfg: InputConfig)
				local labelText = iCfg.Text or iCfg.Name or "Input"
				local currentText = iCfg.Default or ""

				local holder = Create("Frame", {
					Name = "Input_" .. labelText,
					LayoutOrder = NextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 34),
					ZIndex = 16,
					Parent = itemContainer,
				})

				local titleLbl = Create("TextLabel", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(4, 0),
					Size = UDim2.new(1, -8, 0, 13),
					Font = argon.Font,
					Text = labelText,
					TextColor3 = argon.Theme.TextSecondary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 17,
					Parent = holder,
				})

				local boxWrap = Create("Frame", {
					BackgroundColor3 = argon.Theme.ElementBg,
					Position = UDim2.fromOffset(4, 15),
					Size = UDim2.new(1, -8, 0, 18),
					ZIndex = 17,
					Parent = holder,
				})
				ApplyCrispBorder(boxWrap, "BorderInner", true)

				local tb = Create("TextBox", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(6, 0),
					Size = UDim2.new(1, -12, 1, 0),
					ClearTextOnFocus = iCfg.ClearOnFocus == true,
					Font = argon.Font,
					PlaceholderColor3 = argon.Theme.TextMuted,
					PlaceholderText = iCfg.Placeholder or "...",
					Text = currentText,
					TextColor3 = argon.Theme.TextPrimary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 18,
					Parent = boxWrap,
				})

				OnThemeChanged(function()
					if not holder.Parent then
						return
					end
					titleLbl.TextColor3 = argon.Theme.TextSecondary
					boxWrap.BackgroundColor3 = argon.Theme.ElementBg
					tb.TextColor3 = argon.Theme.TextPrimary
					tb.PlaceholderColor3 = argon.Theme.TextMuted
				end)

				local InputController = {}
				function InputController:SetValue(newText: string)
					currentText = tostring(newText or "")
					tb.Text = currentText
					if iCfg.Flag then
						argon.Flags[iCfg.Flag] = currentText
					end
					if iCfg.Callback then
						task.spawn(iCfg.Callback, currentText)
					end
				end

				function InputController:GetValue(): string
					return currentText
				end

				TrackConnection(tb.FocusLost:Connect(function()
					InputController:SetValue(tb.Text)
				end))

				if iCfg.Flag then
					argon.Flags[iCfg.Flag] = currentText
					argon.Items[iCfg.Flag] = InputController
				end

				return InputController
			end

			export type KeybindRowConfig = {
				Name: string?,
				Text: string?,
				Flag: string?,
				Default: (Enum.KeyCode | Enum.UserInputType)?,
				Mode: string?,
				Callback: ((active: boolean) -> ())?,
				OnChange: ((newKey: any) -> ())?,
			}

			function SectionObj:AddKeybind(kCfg: KeybindRowConfig)
				local labelText = kCfg.Text or kCfg.Name or "Keybind"

				local row = Create("Frame", {
					Name = "KeybindRow_" .. labelText,
					LayoutOrder = NextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 16),
					ZIndex = 16,
					Parent = itemContainer,
				})

				local textLabel = Create("TextLabel", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(0, 0),
					Size = UDim2.new(1, -54, 1, 0),
					Font = argon.Font,
					Text = labelText,
					TextColor3 = argon.Theme.TextSecondary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 17,
					Parent = row,
				})

				OnThemeChanged(function()
					if textLabel.Parent then
						textLabel.TextColor3 = argon.Theme.TextSecondary
					end
				end)

				local rightStack = Create("Frame", {
					AnchorPoint = Vector2.new(1, 0.5),
					BackgroundTransparency = 1,
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.fromOffset(50, 13),
					ZIndex = 17,
					Parent = row,
				}, {
					Create("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
					}),
				})

				return AttachKeybindPill(row, rightStack, kCfg)
			end

			function SectionObj:AddLabel(text: string)
				local lbl = Create("TextLabel", {
					LayoutOrder = NextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 14),
					Font = argon.Font,
					Text = text,
					TextColor3 = argon.Theme.TextSecondary,
					TextSize = 12,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 17,
					Parent = itemContainer,
				})

				OnThemeChanged(function()
					if lbl.Parent then
						lbl.TextColor3 = argon.Theme.TextSecondary
					end
				end)

				local LabelController = {}
				function LabelController:SetText(newText: string)
					lbl.Text = newText
				end
				return LabelController
			end

			function SectionObj:AddDivider()
				local line = Create("Frame", {
					LayoutOrder = NextOrder(),
					BackgroundColor3 = argon.Theme.BorderGroup,
					BorderSizePixel = 0,
					Size = UDim2.new(1, 0, 0, 1),
					ZIndex = 17,
					Parent = itemContainer,
				})
				OnThemeChanged(function()
					if line.Parent then
						line.BackgroundColor3 = argon.Theme.BorderGroup
					end
				end)
				return line
			end

			function SectionObj:AddUnloadButton(uCfg: ButtonConfig?)
				local opts: ButtonConfig = uCfg or {}
				if type(opts.Callback) == "function" then
					argon.UnloadCallback = opts.Callback
				end
				return self:AddButton({
					Name = opts.Text or opts.Name or "Unload",
					Confirm = opts.Confirm ~= false,
					ConfirmText = opts.ConfirmText,
					LayoutOrder = opts.LayoutOrder or 10000,
					Callback = function()
						if type(opts.Callback) == "function" then
							opts.Callback()
						elseif type(argon.UnloadCallback) == "function" then
							argon.UnloadCallback()
						else
							argon:Unload()
						end
					end,
				})
			end

			return SectionObj
		end

		TabObj.AddGroupbox = TabObj.AddSection

		local function EnsureCategoryBar()
			if TabObj.CategoryBar then
				return
			end

			local barHolder = Create("Frame", {
				Name = "CategoryBar",
				LayoutOrder = 0,
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.new(1, 0, 0, 36),
				Visible = false,
				ZIndex = 15,
				Parent = pageScroll,
			})
			TabObj.CategoryBar = barHolder

			local titleLbl = Create("TextLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(2, 0),
				Size = UDim2.new(1, -4, 0, 13),
				Font = argon.Font,
				Text = "Category",
				TextColor3 = argon.Theme.TextSecondary,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 16,
				Parent = barHolder,
			})

			local boxBtn = Create("TextButton", {
				Name = "CategoryDropdownBox",
				AutoButtonColor = false,
				BackgroundColor3 = argon.Theme.ElementBg,
				Position = UDim2.fromOffset(1, 16),
				Size = UDim2.new(1, -2, 0, 18),
				Text = "",
				ZIndex = 16,
				Parent = barHolder,
			})
			ApplyCrispBorder(boxBtn, "BorderInner", true)
			ApplyVerticalBevel(boxBtn, Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 200, 210))

			local displayLbl = Create("TextLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(6, 0),
				Size = UDim2.new(1, -22, 1, 0),
				Font = argon.Font,
				Text = "",
				TextColor3 = argon.Theme.TextPrimary,
				TextSize = 12,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 17,
				Parent = boxBtn,
			})

			local arrowLbl = Create("TextLabel", {
				AnchorPoint = Vector2.new(1, 0),
				BackgroundTransparency = 1,
				Position = UDim2.new(1, -5, 0, 0),
				Size = UDim2.new(0, 12, 1, 0),
				Font = argon.Font,
				Text = "v",
				TextColor3 = argon.Theme.TextMuted,
				TextSize = 10,
				ZIndex = 17,
				Parent = boxBtn,
			})

			OnThemeChanged(function()
				if not barHolder.Parent then
					return
				end
				titleLbl.TextColor3 = argon.Theme.TextSecondary
				boxBtn.BackgroundColor3 = argon.Theme.ElementBg
				displayLbl.TextColor3 = argon.Theme.TextPrimary
				arrowLbl.TextColor3 = argon.Theme.TextMuted
			end)

			local catPopup: Frame? = nil
			local function CloseCatList()
				if catPopup and catPopup.Parent then
					catPopup:Destroy()
				end
				catPopup = nil
				if arrowLbl.Parent then
					arrowLbl.Text = "v"
					arrowLbl.TextColor3 = argon.Theme.TextMuted
				end
			end

			local function OpenCatList()
				if catPopup and catPopup.Parent then
					CloseAllPopups()
					return
				end
				CloseAllPopups(CloseCatList)
				arrowLbl.Text = "^"
				arrowLbl.TextColor3 = argon.Theme.Accent

				local options = TabObj.CategoryOrder
				local sFactor = math.max(0.4, PopupScale.Scale)
				local rawPos, rawSize = ScreenRect(boxBtn)
				local absPos = rawPos / sFactor
				local absSize = rawSize / sFactor
				local vp = GetRawViewport() / sFactor
				local itemHeight = UserInputService.TouchEnabled and 22 or 19
				local totalHeight = math.min(#options * itemHeight + 4, 170)

				local py = absPos.Y + absSize.Y + 2
				if py + totalHeight > vp.Y - 8 and (absPos.Y - totalHeight - 2) > 8 then
					py = absPos.Y - totalHeight - 2
				end

				local pop = Create("Frame", {
					Name = "CategoryDropdownMenu",
					BackgroundColor3 = argon.Theme.ElementBg,
					Position = UDim2.fromOffset(absPos.X, py),
					Size = UDim2.fromOffset(absSize.X, totalHeight),
					ZIndex = 530,
					Parent = PopupOverlay,
				})
				catPopup = pop
				ApplyCrispBorder(pop, "BorderInner", true)

				local scroll = Create("ScrollingFrame", {
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Position = UDim2.fromOffset(2, 2),
					Size = UDim2.new(1, -4, 1, -4),
					CanvasSize = UDim2.fromOffset(0, #options * itemHeight),
					ScrollBarThickness = 2,
					ScrollBarImageColor3 = argon.Theme.Accent,
					ZIndex = 531,
					Parent = pop,
				}, {
					Create("UIListLayout", {
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				})

				for idx, opt in ipairs(options) do
					local isSelected = TabObj.ActiveCategory == opt
					local optBtn = Create("TextButton", {
						LayoutOrder = idx,
						AutoButtonColor = false,
						BackgroundColor3 = isSelected and argon.Theme.ElementHover or argon.Theme.ElementBg,
						BorderSizePixel = 0,
						Size = UDim2.new(1, 0, 0, itemHeight),
						Font = argon.Font,
						Text = "  " .. opt,
						TextColor3 = isSelected and argon.Theme.Accent or argon.Theme.TextSecondary,
						TextSize = 12,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextXAlignment = Enum.TextXAlignment.Left,
						ZIndex = 532,
						Parent = scroll,
					})

					optBtn.MouseEnter:Connect(function()
						optBtn.BackgroundColor3 = argon.Theme.ElementHover
					end)

					optBtn.MouseLeave:Connect(function()
						local activeNow = TabObj.ActiveCategory == opt
						optBtn.BackgroundColor3 = activeNow and argon.Theme.ElementHover or argon.Theme.ElementBg
					end)

					optBtn.MouseButton1Click:Connect(function()
						CloseAllPopups()
						TabObj:SelectCategory(opt)
					end)
				end
			end

			TrackConnection(boxBtn.MouseButton1Click:Connect(OpenCatList))

			TabObj.CategorySelector = {
				SetText = function(_self: any, txt: string)
					displayLbl.Text = txt
				end,
				SetLabel = function(_self: any, lbl: string)
					titleLbl.Text = lbl
				end,
			}
		end

		function TabObj:SelectCategory(categoryName: string)
			local target = self.Categories[categoryName]
			if not target then
				return
			end
			CloseAllPopups()
			self.ActiveCategory = categoryName
			if self.CategorySelector then
				self.CategorySelector:SetText(categoryName)
			end
			for key, cat in pairs(self.Categories) do
				local vis = (key == categoryName)
				for _, sec in ipairs(cat.Sections) do
					if sec.Instance and sec.Instance.Parent then
						sec.Instance.Visible = vis
					end
				end
			end
			pageScroll.CanvasPosition = Vector2.zero
		end

		function TabObj:DeleteCategory(catOrName: any): boolean
			local catName = type(catOrName) == "table" and catOrName.Name or tostring(catOrName)
			local catObj = self.Categories[catName]
			if not catObj then
				return false
			end
			CloseAllPopups()
			for _, sec in ipairs(catObj.Sections) do
				if sec.Instance and sec.Instance.Parent then
					sec.Instance:Destroy()
				end
			end
			self.Categories[catName] = nil
			local removedIdx = table.find(self.CategoryOrder, catName)
			if removedIdx then
				table.remove(self.CategoryOrder, removedIdx)
			end
			if self.ActiveCategory == catName then
				self.ActiveCategory = nil
				if #self.CategoryOrder > 0 then
					local nextIdx = math.clamp(removedIdx or 1, 1, #self.CategoryOrder)
					self:SelectCategory(self.CategoryOrder[nextIdx])
				elseif self.CategorySelector then
					self.CategorySelector:SetText("")
				end
			end
			self:UpdateColumnLayout(self._singleColumn)
			return true
		end

		TabObj.RemoveCategory = TabObj.DeleteCategory

		function TabObj:AddCategory(categoryName: string, alwaysShowBar: boolean?)
			if alwaysShowBar ~= nil then
				self.AlwaysShowCategory = alwaysShowBar == true
			end
			if self.Categories[categoryName] then
				self:UpdateColumnLayout(self._singleColumn)
				return self.Categories[categoryName]
			end

			EnsureCategoryBar()

			local CategoryObj = {
				Name = categoryName,
				Tab = self,
				Sections = {} :: { any },
			}

			self.Categories[categoryName] = CategoryObj
			table.insert(self.CategoryOrder, categoryName)

			if not self.ActiveCategory then
				self.ActiveCategory = categoryName
				if self.CategorySelector then
					self.CategorySelector:SetText(categoryName)
				end
			end

			self:UpdateColumnLayout(self._singleColumn)

			function CategoryObj:AddSection(secCfg: SectionConfig | string, sideArg: string?)
				local sec = TabObj:AddSection(secCfg, sideArg)
				sec.Instance.Visible = (TabObj.ActiveCategory == categoryName)
				table.insert(self.Sections, sec)
				return sec
			end

			CategoryObj.AddGroupbox = CategoryObj.AddSection

			function CategoryObj:Select()
				TabObj:SelectCategory(categoryName)
			end

			function CategoryObj:Delete(): boolean
				return TabObj:DeleteCategory(categoryName)
			end

			CategoryObj.Remove = CategoryObj.Delete
			CategoryObj.Destroy = CategoryObj.Delete

			function CategoryObj:BuildDefaultSettings(sCfg: SettingsSectionConfig?)
				local built = TabObj:BuildDefaultSettings(sCfg)
				local vis = (TabObj.ActiveCategory == categoryName)
				if built.Interface then
					built.Interface.Instance.Visible = vis
					table.insert(self.Sections, built.Interface)
				end
				if built.Configuration then
					built.Configuration.Instance.Visible = vis
					table.insert(self.Sections, built.Configuration)
				end
				if built.ImportExport then
					built.ImportExport.Instance.Visible = vis
					table.insert(self.Sections, built.ImportExport)
				end
				if built.UnloadSection and built.UnloadSection ~= built.Interface then
					built.UnloadSection.Instance.Visible = vis
					if not table.find(self.Sections, built.UnloadSection) then
						table.insert(self.Sections, built.UnloadSection)
					end
				end
				return built
			end

			return CategoryObj
		end

		function TabObj:BuildDefaultSettings(sCfg: SettingsSectionConfig?)
			local cfg: SettingsSectionConfig = sCfg or {}
			if type(cfg.Folder) == "string" and cfg.Folder ~= "" then
				argon.Folder = cfg.Folder
			elseif type(cfg.ConfigFolder) == "string" and cfg.ConfigFolder ~= "" then
				argon.Folder = cfg.ConfigFolder
			end
			if cfg.UniversalConfigs ~= nil then
				argon.UniversalConfigs = cfg.UniversalConfigs == true
			end
			if type(cfg.UnloadCallback) == "function" then
				argon.UnloadCallback = cfg.UnloadCallback
			end

			local includeInterface   = cfg.IncludeInterface ~= false
			local includeConfig      = cfg.IncludeConfig ~= false
			local showImportExport   = (cfg.ConfigImportExport ~= false) and (cfg.ImportExport ~= false)

			local showThemePreset    = cfg.ThemePreset ~= false
			local showAccentColor    = cfg.AccentColor ~= false
			local showNotifyPos      = cfg.NotificationPosition ~= false
			local showUIScale        = cfg.UIScale ~= false
			local showBannerToggle   = cfg.InfoBannerToggle ~= false
			local showBannerScale    = cfg.InfoBannerScale ~= false
			local showMenuKey        = cfg.MenuKeybind ~= false
			local showUnload         = cfg.UnloadButton ~= false

			local sections = {
				Interface = nil :: any,
				Configuration = nil :: any,
				ImportExport = nil :: any,
				UnloadSection = nil :: any,
				Controls = {} :: { [string]: any },
			}

			if includeInterface then
				local themeGroup = self:AddSection(cfg.InterfaceTitle or "Interface", cfg.InterfaceSide or "Left")
				sections.Interface = themeGroup

				if showThemePreset then
					sections.Controls.ThemePreset = themeGroup:AddDropdown({
						Name = "Theme preset",
						Flag = "__argon_theme_preset",
						Options = { "Argon", "Crimson", "Emerald", "Ice" },
						Default = "Argon",
						Callback = function(presetName)
							argon:SetTheme(presetName)
						end,
					})
				end

				if showAccentColor then
					sections.Controls.AccentColor = themeGroup:AddColorPicker({
						Name = "Accent color",
						Flag = "__argon_accent_color",
						Default = argon.Theme.Accent,
						Callback = function(col)
							argon:SetTheme({
								Accent = col,
								AccentDark = DarkenColor(col, 0.65),
							})
						end,
					})
				end

				if showNotifyPos then
					sections.Controls.NotificationPosition = themeGroup:AddDropdown({
						Name = "Notification position",
						Flag = "__argon_notify_pos",
						Options = {
							"TopRight",
							"TopLeft",
							"BottomRight",
							"BottomLeft",
							"TopCenter",
							"BottomCenter",
						},
						Default = argon.NotificationPosition,
						Callback = function(pos)
							argon:SetNotificationPosition(pos)
						end,
					})
				end

				if showUIScale then
					sections.Controls.UIScale = themeGroup:AddSlider({
						Name = "UI Scale",
						Flag = "__argon_ui_scale",
						Min = 0.6,
						Max = 1.4,
						Decimals = 2,
						Default = argon.Scale,
						Callback = function(s)
							argon.AutoScale = false
							argon:SetScale(s, false)
						end,
					})
				end

				if showBannerToggle then
					sections.Controls.InfoBannerToggle = themeGroup:AddToggle({
						Name = "Info Banner",
						Flag = "__argon_info_banner_visible",
						Default = argon.InfoBannerVisible,
						Callback = function(state)
							argon:SetInfoBannerVisible(state)
						end,
					})
				end

				if showBannerScale then
					sections.Controls.InfoBannerScale = themeGroup:AddSlider({
						Name = "Info Banner Scale",
						Flag = "__argon_info_banner_scale",
						Min = 0.6,
						Max = 2.0,
						Decimals = 2,
						Default = argon.InfoBannerScale,
						Callback = function(s)
							argon:SetInfoBannerScale(s, false)
						end,
					})
				end

				if showMenuKey then
					sections.Controls.MenuKeybind = themeGroup:AddKeybind({
						Name = "Menu toggle key",
						Flag = "__argon_menu_key",
						Default = WindowObj.ToggleKey,
						OnChange = function(newKey)
							if newKey and newKey.EnumType == Enum.KeyCode then
								WindowObj.ToggleKey = newKey
							end
						end,
					})
				end
			end

			if showUnload then
				local targetUnloadSec: any = nil
				if type(cfg.UnloadSection) == "table" and type(cfg.UnloadSection.AddButton) == "function" then
					targetUnloadSec = cfg.UnloadSection
				elseif type(cfg.UnloadSection) == "string" and cfg.UnloadSection ~= "" then
					targetUnloadSec = self:AddSection(
						cfg.UnloadSection,
						cfg.UnloadSide or cfg.InterfaceSide or "Right"
					)
				else
					targetUnloadSec = sections.Interface
				end
				if targetUnloadSec then
					sections.UnloadSection = targetUnloadSec
					sections.Controls.UnloadButton = targetUnloadSec:AddUnloadButton({
						Name = cfg.UnloadText or "Unload",
						Confirm = cfg.UnloadConfirm ~= false,
						ConfirmText = cfg.UnloadConfirmText,
						Callback = cfg.UnloadCallback,
					})
				end
			end

			if includeConfig then
				argon:LoadPreferences()
				local cfgSide = cfg.ConfigSide or "Right"
				local cfgGroup = self:AddSection(cfg.ConfigTitle or "Configuration", cfgSide)
				sections.Configuration = cfgGroup

				local configName = argon.ActiveConfig or "default"
				local selectedConfig = configName
				local configInput: any
				local configDrop: any

				local function RefreshConfigList(targetSelection: string?)
					local list = argon:ListConfigs()
					configDrop:SetOptions(list)
					if targetSelection and table.find(list, targetSelection) then
						selectedConfig = targetSelection
						configDrop:SetValue(targetSelection)
					elseif #list > 0 then
						selectedConfig = list[1]
						configDrop:SetValue(selectedConfig)
					end
				end

				configInput = cfgGroup:AddInput({
					Name = "Config name",
					Flag = "__argon_config_name",
					Default = configName,
					Placeholder = "enter config name",
					Callback = function(txt)
						configName = txt
					end,
				})
				sections.Controls.ConfigName = configInput
				sections.Controls.ProfileName = configInput

				configDrop = cfgGroup:AddDropdown({
					Name = "Saved configs",
					Flag = "__argon_saved_configs",
					Options = argon:ListConfigs(),
					Default = selectedConfig,
					Callback = function(selected)
						if type(selected) == "string" and selected ~= "" then
							selectedConfig = selected
							configName = selected
							configInput:SetValue(selected)
						end
					end,
				})
				sections.Controls.SavedConfigs = configDrop
				sections.Controls.SavedProfiles = configDrop

				sections.Controls.SaveButton = cfgGroup:AddButton({
					Name = "Save config",
					Callback = function()
						local target = (configName ~= "" and configName) or selectedConfig or "default"
						local ok, err = argon:SaveConfig(target)
						if ok then
							argon.ActiveConfig = target
							argon._lastAutoSavedJSON = argon:GetConfigJSON()
							argon:SavePreferences()
							RefreshConfigList(target)
							argon:Notify({ Title = "Configuration", Content = "Saved config '" .. target .. "'." })
						else
							argon:Notify({ Title = "Config Error", Content = tostring(err), Color = argon.Theme.Danger })
						end
					end,
				})

				sections.Controls.LoadButton = cfgGroup:AddButton({
					Name = "Load config",
					Callback = function()
						local target = (selectedConfig ~= "" and selectedConfig) or configName or "default"
						local ok, err = argon:LoadConfig(target)
						if ok then
							argon.ActiveConfig = target
							argon:SavePreferences()
							argon:Notify({ Title = "Configuration", Content = "Loaded config '" .. target .. "'." })
						else
							argon:Notify({ Title = "Config Error", Content = tostring(err), Color = argon.Theme.Danger })
						end
					end,
				})

				sections.Controls.RenameButton = cfgGroup:AddButton({
					Name = "Rename config",
					Callback = function()
						local ok, err = argon:RenameConfig(selectedConfig, configName)
						if ok then
							RefreshConfigList(configName)
							argon:Notify({
								Title = "Configuration",
								Content = "Renamed '" .. tostring(selectedConfig) .. "' to '" .. tostring(configName) .. "'.",
							})
						else
							argon:Notify({ Title = "Config Error", Content = tostring(err), Color = argon.Theme.Danger })
						end
					end,
				})

				sections.Controls.DeleteButton = cfgGroup:AddButton({
					Name = "Delete config",
					Confirm = true,
					Callback = function()
						local target = selectedConfig
						local ok, err = argon:DeleteConfig(target)
						if ok then
							RefreshConfigList(nil)
							argon:Notify({ Title = "Configuration", Content = "Deleted config '" .. tostring(target) .. "'." })
						else
							argon:Notify({ Title = "Config Error", Content = tostring(err), Color = argon.Theme.Danger })
						end
					end,
				})

				sections.Controls.AutoSave = cfgGroup:AddToggle({
					Name = "Config autosave",
					Flag = "__argon_config_autosave",
					Default = argon.AutoSave,
					Callback = function(state)
						argon.AutoSave = state
						if state then
							argon.ActiveConfig = (configName ~= "" and configName) or selectedConfig or "default"
						end
						argon:SavePreferences()
					end,
				})

				sections.Controls.AutoLoad = cfgGroup:AddToggle({
					Name = "Config autoload",
					Flag = "__argon_config_autoload",
					Default = argon.AutoLoad,
					Callback = function(state)
						argon.AutoLoad = state
						if state then
							argon.ActiveConfig = (selectedConfig ~= "" and selectedConfig) or configName or "default"
						end
						argon:SavePreferences()
					end,
				})

				local lastAutoSaveCheck = os.clock()
				TrackConnection(RunService.Heartbeat:Connect(function()
					if argon.Unloaded or not argon.AutoSave or not HasFileSystem then
						return
					end
					local now = os.clock()
					if now - lastAutoSaveCheck < 3 then
						return
					end
					lastAutoSaveCheck = now
					local curJSON = argon:GetConfigJSON()
					if curJSON ~= argon._lastAutoSavedJSON then
						local target = (argon.ActiveConfig ~= "" and argon.ActiveConfig) or configName or "default"
						local ok = argon:SaveConfig(target)
						if ok then
							argon._lastAutoSavedJSON = curJSON
							argon:SavePreferences()
						end
					end
				end))

				if argon.AutoLoad and argon.ActiveConfig and argon.ActiveConfig ~= "" then
					task.defer(function()
						if not argon.Unloaded and HasFileSystem then
							local ok = argon:LoadConfig(argon.ActiveConfig)
							if ok then
								RefreshConfigList(argon.ActiveConfig)
								configInput:SetValue(argon.ActiveConfig)
							end
						end
					end)
				end

				if showImportExport then
					local ioGroup = self:AddSection(
						cfg.ImportExportTitle or "Import and export",
						cfg.ImportExportSide or cfgSide
					)
					sections.ImportExport = ioGroup

					local jsonText = ""
					local jsonInput = ioGroup:AddInput({
						Name = "Paste config JSON",
						Flag = "__argon_import_json",
						Default = "",
						Placeholder = "{ ... }",
						Callback = function(txt)
							jsonText = txt
						end,
					})
					sections.Controls.ConfigJSON = jsonInput

					sections.Controls.ImportJSONButton = ioGroup:AddButton({
						Name = "Import",
						Callback = function()
							local payload = (jsonText ~= "" and jsonText) or jsonInput:GetValue()
							local ok, err = argon:LoadConfigJSON(payload)
							if ok then
								argon:Notify({ Title = "Configuration", Content = "Imported config JSON." })
							else
								argon:Notify({ Title = "Import Error", Content = tostring(err), Color = argon.Theme.Danger })
							end
						end,
					})

					sections.Controls.ExportJSONButton = ioGroup:AddButton({
						Name = "Export to clipboard",
						Callback = function()
							local copied, jsonOrErr = argon:ExportConfigToClipboard()
							if copied then
								argon:Notify({ Title = "Configuration", Content = "Exported config JSON to clipboard." })
							else
								jsonInput:SetValue(jsonOrErr)
								jsonText = jsonOrErr
								argon:Notify({
									Title = "Configuration",
									Content = "Clipboard unavailable; exported JSON placed in input box.",
									Color = argon.Theme.Warning,
								})
							end
						end,
					})
				end
			end

			return sections
		end

		TabObj.BuildThemeAndConfigSections = TabObj.BuildDefaultSettings

		return TabObj
	end

	return WindowObj
end

function argon:Unload()
	if self.Unloaded then
		return
	end
	self.Unloaded = true
	CloseAllPopups()

	for _, conn in ipairs(self.Connections) do
		if conn and conn.Connected then
			pcall(function()
				conn:Disconnect()
			end)
		end
	end
	table.clear(self.Connections)
	table.clear(self.ThemeHooks)
	table.clear(self.ScaleHooks)
	table.clear(self.Items)

	if ScreenGui and ScreenGui.Parent then
		ScreenGui:Destroy()
	end
	if shared.argon == self then
		shared.argon = nil
	end
end

shared.argon = argon
return argon
