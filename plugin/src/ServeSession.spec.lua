return function()
	local Packages = script.Parent.Parent.Packages
	local Promise = require(Packages.Promise)
	local ServeSession = require(script.Parent.ServeSession)
	local Settings = require(script.Parent.Settings)

	local session, retry, delays, oldDelay, oldAutoReconnect
	local function waitFor(predicate)
		local deadline = os.clock() + 3
		while not predicate() do
			assert(os.clock() < deadline, "Timed out waiting for session state")
			task.wait()
		end
	end

	local function newSession()
		local api = { attempts = 0, syncs = 0, projectName = "Example", sessionId = "first" }
		function api:connect()
			self.attempts += 1
			if self.offline then
				return Promise.reject("Connection refused")
			end
			return Promise.resolve({
				projectName = self.projectName,
				sessionId = self.sessionId,
				rootInstanceId = "root",
			})
		end
		function api:read()
			self.syncs += 1
			return Promise.resolve({ instances = {}, messageCursor = 0 })
		end
		function api:setMessageCursor() end
		function api:disconnect() end
		function api:connectWebSocket()
			return Promise.new(function(_, reject)
				self.drop = reject
			end)
		end
		local map = { fromInstances = {}, stop = function() end }
		session = setmetatable({
			__apiContext = api,
			__instanceMap = map,
			__reconciler = {
				hydrate = function() end,
				diff = function()
					return true, { added = {}, removed = {}, updated = {} }
				end,
			},
			__changeBatcher = { reset = function() end, stop = function() end },
			__connections = {},
			__retryDelay = 0.5,
			__updateLoadingText = function() end,
			__applyPatch = function() end,
			__applyGameAndPlaceId = function() end,
		}, ServeSession)
		return api
	end

	beforeEach(function()
		oldAutoReconnect = Settings:get("autoReconnect")
		Settings:set("autoReconnect", true)
		oldDelay = Promise.delay
		delays = {}
		Promise.delay = function(seconds)
			table.insert(delays, seconds)
			return Promise.new(function(resolve)
				retry = resolve
			end)
		end
	end)

	afterEach(function()
		if session then
			session:stop()
			session = nil
		end
		Promise.delay = oldDelay
		Settings:set("autoReconnect", oldAutoReconnect)
	end)

	it("retries indefinitely with capped exponential backoff", function()
		local api = newSession()
		api.offline = true
		session:start()
		for index, seconds in { 0.5, 1, 2, 4, 5, 5, 5 } do
			waitFor(function()
				return #delays == index
			end)
			expect(delays[index]).to.equal(seconds)
			expect(session:getStatus()).to.equal(ServeSession.Status.Reconnecting)
			retry()
		end
		api.offline = false
		waitFor(function()
			return #delays == 8
		end)
		retry()
		waitFor(function()
			return session:getStatus() == ServeSession.Status.Connected
		end)
		expect(api.syncs).to.equal(1)
	end)

	it("resyncs after a socket drop and identifies matching and changed projects", function()
		local api = newSession()
		local decisions = {}
		session:setConfirmCallback(function(_, _, info, isReconnect, sameProject)
			table.insert(decisions, { info.sessionId, isReconnect, sameProject })
			return "Accept"
		end)
		session:start()
		waitFor(function()
			return api.drop ~= nil
		end)
		expect(decisions[1][2]).to.equal(false)
		api.sessionId = "restarted"
		api.drop("WebSocket error: 400 - Failed ws recv")
		waitFor(function()
			return #delays == 1
		end)
		api.drop = nil
		retry()
		waitFor(function()
			return api.drop ~= nil
		end)
		expect(api.syncs).to.equal(2)
		expect(decisions[2][1]).to.equal("restarted")
		expect(decisions[2][2]).to.equal(true)
		expect(decisions[2][3]).to.equal(true)
		api.projectName = "Other"
		api.drop("Connection closed")
		waitFor(function()
			return #delays == 2
		end)
		api.drop = nil
		retry()
		waitFor(function()
			return api.drop ~= nil
		end)
		expect(decisions[3][2]).to.equal(true)
		expect(decisions[3][3]).to.equal(false)
	end)

	it("does not retry after an explicit disconnect during backoff", function()
		local api = newSession()
		api.offline = true
		session:start()
		waitFor(function()
			return #delays == 1
		end)
		session:stop()
		retry()
		task.wait()
		expect(api.attempts).to.equal(1)
		expect(session:getStatus()).to.equal(ServeSession.Status.Disconnected)
	end)

	it("keeps the existing error behavior when auto reconnect is disabled", function()
		Settings:set("autoReconnect", false)
		local api = newSession()
		api.offline = true
		session:start()
		waitFor(function()
			return session:getStatus() == ServeSession.Status.Disconnected
		end)
		expect(#delays).to.equal(0)
	end)

	it("does not retry when the user aborts confirmation", function()
		newSession()
		session:setConfirmCallback(function()
			return "Abort"
		end)
		session:start()
		waitFor(function()
			return session:getStatus() == ServeSession.Status.Disconnected
		end)
		expect(#delays).to.equal(0)
	end)
end
