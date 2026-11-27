return function()
	local Rojo = script:FindFirstAncestor("Rojo")
	local App = require(script.Parent)({}).component
	local Settings = require(Rojo.Plugin.Settings)
	local Promise = require(Rojo.Packages.Promise)
	local oldAutoConnect, oldPort
	beforeEach(function()
		oldAutoConnect = Settings:get("autoConnect")
		oldPort = Settings:get("autoConnectPort")
		Settings:set("autoConnect", true)
		Settings:set("autoConnectPort", 34999)
	end)
	afterEach(function()
		Settings:set("autoConnect", oldAutoConnect)
		Settings:set("autoConnectPort", oldPort)
	end)

	local function appFor(projectName)
		return setmetatable({
			isSyncLockAvailable = function()
				return true
			end,
			findActiveServer = function(self, host, port)
				self.probedHost, self.probedPort = host, port
				return Promise.resolve({ projectName = projectName })
			end,
			setHost = function() end,
			setPort = function() end,
			startSession = function(self)
				self.started = true
			end,
		}, { __index = App })
	end

	it("connects matching places without prior sync info and uses the local port override", function()
		local app = appFor(game.Name)
		local ok, connected = app:tryAutoConnect():await()
		expect(ok and connected and app.started).to.equal(true)
		expect(app.probedHost).to.equal("localhost")
		expect(app.probedPort).to.equal("34999")
	end)

	it("keeps a different project out of the automatic sync path", function()
		local app = appFor(game.Name .. "Other")
		local _, connected = app:tryAutoConnect():await()
		expect(connected).to.equal(false)
		expect(app.started).to.equal(nil)
	end)

	it("honors disabled auto connect and discards probes overtaken by manual commands", function()
		local app = appFor(game.Name)
		Settings:set("autoConnect", false)
		app:tryAutoConnect():await()
		expect(app.probedHost).to.equal(nil)
		Settings:set("autoConnect", true)
		local resolveProbe
		app.findActiveServer = function()
			return Promise.new(function(resolve)
				resolveProbe = resolve
			end)
		end
		local probe = app:tryAutoConnect()
		app.connectionGeneration = 1
		resolveProbe({ projectName = game.Name })
		local _, connected = probe:await()
		expect(connected).to.equal(false)
		expect(app.started).to.equal(nil)
	end)
end
