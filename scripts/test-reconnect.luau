-- Run the recovery specs without opening or modifying a Roblox Studio session.
-- The transport, reconciler and services are mocked; Promise and session code are real.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")
local process = require("@lune/process")

local root = process.cwd
local function read(path)
	return fs.readFile(root .. "/" .. path)
end
local function node(name, parent)
	local value = { Name = name, Parent = parent }
	function value:FindFirstAncestor()
		return self.Rojo or parent
	end
	function value:FindFirstAncestorWhichIsA()
		return nil
	end
	return setmetatable(value, {
		__index = function(self, key)
			local child = node(key, self)
			rawset(self, key, child)
			return child
		end,
	})
end
local rojo = node("Rojo", nil)
local plugin = rojo.Plugin
plugin.Rojo = rojo
local modules = {}
local function register(name, value)
	modules[name] = value
end
local function evaluate(path, scriptNode, additions)
	local environment = {
		script = scriptNode,
		task = task,
		game = {
			Name = "RecoveryTest.rbxl",
			GetService = function()
				return {}
			end,
		},
		require = function(module)
			assert(modules[module.Name] ~= nil, "Unmocked module: " .. module.Name)
			return modules[module.Name]
		end,
	}
	for key, value in additions or {} do
		environment[key] = value
	end
	return luau.load(read(path), { debugName = path, environment = environment, injectGlobals = true })()
end
local noop = function() end
register(
	"Log",
	setmetatable({}, {
		__index = function()
			return noop
		end,
	})
)
register("Fmt", {
	debugify = function(value)
		return value
	end,
})
register("t", {
	strictInterface = function()
		return noop
	end,
})
register("Roact", {})
for _, name in { "Timer", "ChangeBatcher", "encodePatchUpdate", "InstanceMap", "PatchSet", "Reconciler", "orderSwaps" } do
	register(name, {})
end
register("strict", evaluate("plugin/src/strict.lua", plugin.strict))
register("Promise", evaluate("plugin/Packages/Promise/lib/init.lua", rojo.Packages.Promise))
register("Settings", evaluate("plugin/src/Settings.lua", plugin.Settings))
register("ServeSession", evaluate("plugin/src/ServeSession.lua", plugin.ServeSession))

local Expectation = evaluate("plugin/Packages/TestEZ/src/Expectation.lua", rojo.Packages.TestEZ.Expectation)
local before, after
local passed = 0
local suite = evaluate("plugin/src/ServeSession.spec.lua", plugin["ServeSession.spec"], {
	beforeEach = function(callback)
		before = callback
	end,
	afterEach = function(callback)
		after = callback
	end,
	it = function(name, callback)
		before()
		local success, err = pcall(callback)
		after()
		assert(success, name .. ": " .. tostring(err))
		passed += 1
		print("PASS " .. name)
	end,
	expect = function(value)
		return Expectation.new(value)
	end,
})
suite()
print(string.format("%d recovery specs passed (mocked services; no Studio changes)", passed))

-- Exercise the actual App confirmation callback without constructing its UI.
local appClass = {}
register("Roact", { Component = {
	extend = function()
		return appClass
	end,
} })
for _, name in
	{
		"Assets",
		"Version",
		"Config",
		"Dictionary",
		"PatchTree",
		"preloadAssets",
		"soundPlayer",
		"ignorePlaceIds",
		"timeUtil",
		"Theme",
		"Page",
		"Notifications",
		"Tooltip",
		"StudioPluginAction",
		"StudioToolbar",
		"StudioToggleButton",
		"StudioPluginGui",
		"StudioPluginContext",
		"StatusPages",
	}
do
	register(name, {})
end
register("Assets", { Images = {} })
register("PatchSet", {
	isEmpty = function()
		return true
	end,
})
register("PatchTree", {
	build = function()
		return {}
	end,
})
register("ApiContext", {
	new = function()
		return {}
	end,
})
register("ConnectionControl", evaluate("plugin/src/ConnectionControl.lua", plugin.ConnectionControl))
local confirmation
local fakeSession = {
	setUpdateLoadingTextCallback = noop,
	hookPrecommit = function()
		return noop
	end,
	hookPostcommit = function()
		return noop
	end,
	onStatusChanged = noop,
	setConfirmCallback = function(_, callback)
		confirmation = callback
	end,
	start = noop,
}
register("ServeSession", {
	new = function()
		return fakeSession
	end,
})
evaluate("plugin/src/App/init.lua", plugin.App)
local prompts = 0
local app = setmetatable({
	claimSyncLock = function()
		return true
	end,
	getHostAndPort = function()
		return "localhost", "34990"
	end,
	setState = noop,
	addNotification = noop,
	confirmationEvent = {
		Wait = function()
			prompts += 1
			return "Abort"
		end,
	},
}, { __index = appClass })
app:startSession()
local settings = modules.Settings
local priorBehavior = settings:get("confirmationBehavior")
for _, behavior in { "Always", "Initial", "Never", "Large Changes", "Unlisted PlaceId" } do
	settings:set("confirmationBehavior", behavior)
	assert(confirmation({}, {}, { projectName = "Same" }, true, true) == "Accept")
	assert(confirmation({}, {}, { projectName = "Other" }, true, false) == "Abort")
end
settings:set("confirmationBehavior", priorBehavior)
assert(prompts == 5)
print("PASS same-project recovery skips confirmation; different-project recovery prompts for all 5 preferences")

settings:set("confirmationBehavior", "Always")
assert(confirmation({}, {}, { projectName = "RecoveryTest" }, false, false) == "Accept")
settings:set("confirmationBehavior", priorBehavior)
assert(prompts == 5)
print("PASS initial sync accepts the matching place even with Always confirmation")

register("App", function()
	return { component = appClass }
end)
register("ConnectionSettings", evaluate("plugin/src/ConnectionSettings.lua", plugin.ConnectionSettings))
register("Http", {})
register("Version", evaluate("plugin/src/Version.lua", plugin.Version))
for _, spec in { "App/autoConnect", "ConnectionSettings", "Version" } do
	local setup, teardown
	local specNode = if spec == "App/autoConnect" then plugin.App["autoConnect.spec"] else plugin[spec .. ".spec"]
	local run = evaluate("plugin/src/" .. spec .. ".spec.lua", specNode, {
		beforeEach = function(callback)
			setup = callback
		end,
		afterEach = function(callback)
			teardown = callback
		end,
		it = function(name, callback)
			if setup then
				setup()
			end
			local ok, err = pcall(callback)
			if teardown then
				teardown()
			end
			assert(ok, name .. ": " .. tostring(err))
			print("PASS " .. name)
		end,
		expect = function(value)
			return Expectation.new(value)
		end,
	})
	run()
end

local function signal()
	local listeners = {}
	return {
		Connect = function(_, callback)
			local connection = { Connected = true }
			function connection:Disconnect()
				self.Connected = false
			end
			listeners[connection] = callback
			return connection
		end,
		Fire = function(_, ...)
			for connection, callback in listeners do
				if connection.Connected then
					callback(...)
				end
			end
		end,
	}
end
local socket
local httpService = {
	CreateWebStreamClient = function()
		socket = { MessageReceived = signal(), Closed = signal(), Error = signal() }
		function socket:Close()
			self.Closed:Fire()
		end
		return socket
	end,
}
register("Http", {
	get = function()
		return modules.Promise.resolve({ code = 200 })
	end,
	Response = {
		msgpack = function()
			return { protocolVersion = 1, sessionId = "restart" }
		end,
	},
})
register("Types", {
	ifEnabled = function()
		return function()
			return true
		end
	end,
})
register("Config", { protocolVersion = 1 })
local ApiContext = evaluate("plugin/src/ApiContext.lua", plugin.ApiContext, {
	game = {
		GetService = function()
			return httpService
		end,
	},
	Enum = { WebStreamClientType = { WebSocket = "WebSocket" } },
})
local api = ApiContext.new("http://localhost:34990")
api:disconnect()
api:connect():expect()
assert(api.__connected == true and api.__sessionId == "restart" and api.__messageCursor == -1)
local socketError
local connection = api:connectWebSocket({}):catch(function(err)
	socketError = err
end)
socket.Error:Fire(400, "Failed ws recv")
connection:expect()
assert(string.find(socketError, "Failed ws recv", 1, true))
api:disconnect()
api:connect():expect()
socketError = nil
connection = api:connectWebSocket({}):catch(function(err)
	socketError = err
end)
socket.Closed:Fire()
connection:expect()
assert(socketError == "WebSocket connection closed unexpectedly")
api:disconnect()
print("PASS ApiContext reopens after disconnect and reports socket errors and unexpected closes")
