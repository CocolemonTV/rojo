local ConnectionControl = {}
ConnectionControl.__index = ConnectionControl

local attributes = {
	"RojoCommand",
	"RojoCommandResult",
	"RojoStatus",
	"RojoProject",
	"RojoHost",
	"RojoLastSync",
	"RojoVersion",
}

function ConnectionControl.matchesPlace(projectName, placeName)
	local basename = placeName:match("[^/\\]+$") or placeName
	return projectName == placeName or projectName == basename:gsub("%.[rR][bB][xX][lL][xX]?$", "")
end

function ConnectionControl.parseAddress(address)
	local host, port = address:match("^([^%s/:]+):(%d+)$")
	local number = tonumber(port)
	if not host or not number or number < 1 or number > 65535 then
		error("Expected connect <host>:<port> with a port from 1 to 65535", 0)
	end
	return host, port
end

function ConnectionControl.new(target, version, onCommand)
	local self = setmetatable({ target = target, previousArchivable = target.Archivable }, ConnectionControl)
	-- Attributes have no transient flag. Exclude their host from saved places,
	-- and restore it only after removing the control surface on unload.
	target.Archivable = false
	for _, name in attributes do
		target:SetAttribute(name, nil)
	end
	target:SetAttribute("RojoVersion", version)
	self:setStatus("disconnected")
	self.connection = target:GetAttributeChangedSignal("RojoCommand"):Connect(function()
		-- Deferred attribute signals can already be queued when the plugin unloads.
		if self.destroyed then
			return
		end
		local command = target:GetAttribute("RojoCommand")
		if command == nil then
			return
		end
		-- Acknowledge receipt before dispatch so writing the same command again works.
		target:SetAttribute("RojoCommand", nil)
		local ok, err = pcall(function()
			if type(command) ~= "string" then
				error("RojoCommand must be a string", 0)
			end
			local address = command:match("^connect%s+(.+)$")
			local host, port
			if address then
				host, port = ConnectionControl.parseAddress(address)
			elseif command ~= "disconnect" and command ~= "resync" then
				error("Expected connect <host>:<port>, disconnect, or resync", 0)
			end
			target:SetAttribute("RojoCommandResult", "pending: " .. command)
			onCommand(if address then "connect" else command, host, port)
		end)
		if not ok then
			target:SetAttribute("RojoCommandResult", "error: " .. tostring(err))
		end
	end)
	return self
end

function ConnectionControl:setStatus(status, project, host)
	if self.destroyed then
		return
	end
	self.target:SetAttribute("RojoStatus", status)
	self.target:SetAttribute("RojoProject", project or "")
	self.target:SetAttribute("RojoHost", host or "")
end

function ConnectionControl:didSync()
	if not self.destroyed then
		self.target:SetAttribute("RojoLastSync", os.time())
	end
end

function ConnectionControl:result(result)
	if not self.destroyed then
		self.target:SetAttribute("RojoCommandResult", result)
	end
end

function ConnectionControl:destroy()
	self.destroyed = true
	self.connection:Disconnect()
	for _, name in attributes do
		self.target:SetAttribute(name, nil)
	end
	self.target.Archivable = self.previousArchivable
end

return ConnectionControl
