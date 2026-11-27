return function()
	local ConnectionSettings = require(script.Parent.ConnectionSettings)

	it("migrates old false preferences once and preserves later explicit choices", function()
		local values = { Rojo_autoReconnect = false, Rojo_autoConnect = false }
		local store = {}
		function store:GetSetting(name)
			return values[name]
		end
		function store:SetSetting(name, value)
			values[name] = value
		end
		ConnectionSettings.migrate(store)
		expect(values.Rojo_autoConnect).to.equal(true)
		expect(values.Rojo_autoReconnect).to.equal(true)
		values.Rojo_autoConnect = false
		values.Rojo_autoReconnect = false
		ConnectionSettings.migrate(store)
		expect(values.Rojo_autoConnect).to.equal(false)
		expect(values.Rojo_autoReconnect).to.equal(false)
	end)
end
