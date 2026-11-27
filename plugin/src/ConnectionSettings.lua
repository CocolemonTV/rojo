local ConnectionSettings = {}

-- Use a separate marker so old saved false values get one fresh default, while
-- explicit choices made after this release survive future plugin loads.
function ConnectionSettings.migrate(store)
	if store:GetSetting("Rojo_connectionDefaultsPipeline2") then
		return
	end
	store:SetSetting("Rojo_autoConnect", true)
	store:SetSetting("Rojo_autoReconnect", true)
	store:SetSetting("Rojo_connectionDefaultsPipeline2", true)
end

return ConnectionSettings
