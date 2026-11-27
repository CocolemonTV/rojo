return function()
	local Control = require(script.Parent.ConnectionControl)
	local target, control

	local function waitFor(predicate)
		local deadline = os.clock() + 3
		while not predicate() do
			assert(os.clock() < deadline, "Timed out waiting for control command")
			task.wait()
		end
	end

	afterEach(function()
		if control and not control.destroyed then
			control:destroy()
		end
		if target then
			target:Destroy()
		end
	end)

	it("matches only the exact project or place filename without its extension", function()
		expect(Control.matchesPlace("SoulSurvivor", "SoulSurvivor.rbxl")).to.equal(true)
		expect(Control.matchesPlace("SoulSurvivor", "/build/SoulSurvivor.rbxlx")).to.equal(true)
		expect(Control.matchesPlace("SoulSurvivor", "SoulSurvivor")).to.equal(true)
		expect(Control.matchesPlace("OtherProject", "SoulSurvivor.rbxl")).to.equal(false)
		expect(Control.matchesPlace("Soul", "SoulSurvivor.rbxl")).to.equal(false)
	end)

	it("rejects invalid endpoints before dispatch", function()
		for _, address in { "localhost", "localhost:0", "localhost:65536", "localhost:abc", "a b:80" } do
			expect(function()
				Control.parseAddress(address)
			end).to.throw()
		end
	end)

	it("acknowledges repeated commands, publishes status and removes transient state on unload", function()
		target = Instance.new("Folder")
		local calls = {}
		control = Control.new(target, "7.7.1-pipeline.2", function(command, host, port)
			table.insert(calls, { command, host, port })
			control:result("ok: " .. command)
		end)
		expect(target.Archivable).to.equal(false)
		expect(target:Clone()).to.equal(nil)
		expect(target:GetAttribute("RojoStatus")).to.equal("disconnected")
		for index, command in { "connect localhost:34872", "disconnect", "resync", "resync" } do
			target:SetAttribute("RojoCommand", command)
			waitFor(function()
				return #calls == index
			end)
			expect(target:GetAttribute("RojoCommand")).to.equal(nil)
		end
		expect(calls[1][1]).to.equal("connect")
		expect(calls[1][2]).to.equal("localhost")
		expect(calls[1][3]).to.equal("34872")
		control:setStatus("connected", "SoulSurvivor", "localhost:34872")
		control:didSync()
		expect(target:GetAttribute("RojoLastSync") > 0).to.equal(true)
		expect(target:GetAttribute("RojoProject")).to.equal("SoulSurvivor")
		control:destroy()
		expect(next(target:GetAttributes())).to.equal(nil)
		expect(target.Archivable).to.equal(true)
	end)

	it("reports invalid commands and callback errors without dispatching invalid input", function()
		target = Instance.new("Folder")
		control = Control.new(target, "test", function()
			error("Cannot resync while disconnected", 0)
		end)
		for _, command in { "invalid", "connect localhost:0", "resync", true } do
			target:SetAttribute("RojoCommandResult", nil)
			target:SetAttribute("RojoCommand", command)
			waitFor(function()
				return target:GetAttribute("RojoCommandResult") ~= nil and target:GetAttribute("RojoCommand") == nil
			end)
			expect(target:GetAttribute("RojoCommandResult"):sub(1, 7)).to.equal("error: ")
		end
	end)
end
