--!strict
-- Signal: Lightweight, allocation-friendly signal implementation
-- (Connect / Once / DisconnectAll / Fire), safe for shared use.

export type Connection = {
    Connected: boolean,
    Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
    Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
    Once: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
    Fire: (self: Signal<T...>, T...) -> (),
    DisconnectAll: (self: Signal<T...>) -> (),
    Destroy: (self: Signal<T...>) -> (),
}

local Signal = {}
Signal.__index = Signal

function Signal.new()
    local self = setmetatable({}, Signal)
    self._handlers = {}
    self._firing = false
    self._toRemove = {}
    return self
end

function Signal:Connect(fn)
    assert(type(fn) == "function", "Signal:Connect expects a function")

    local connection = {
        Connected = true,
    }

    function connection.Disconnect(self)
        if not self.Connected then
            return
        end
        self.Connected = false

        if self._signal._firing then
            table.insert(self._signal._toRemove, self)
        else
            local index = table.find(self._signal._handlers, self)
            if index then
                table.remove(self._signal._handlers, index)
            end
        end
    end

    local wrapper = {
        _signal = self,
        _fn = fn,
    }

    -- Attach handler metadata: we store { connection, fn } records
    connection._fn = fn
    connection._signal = self

    table.insert(self._handlers, connection)
    return connection
end

function Signal:Once(fn)
    local connection
    connection = self:Connect(function(...)
        if connection.Connected then
            connection:Disconnect()
        end
        fn(...)
    end)
    return connection
end

function Signal:Fire(...)
    self._firing = true
    for _, connection in ipairs(self._handlers) do
        if connection.Connected then
            local ok, err = pcall(connection._fn, ...)
            if not ok then
                warn("[Signal] Handler error:", err)
            end
        end
    end
    self._firing = false

    -- Flush connections disconnected during fire
    if #self._toRemove > 0 then
        for _, connection in ipairs(self._toRemove) do
            local index = table.find(self._handlers, connection)
            if index then
                table.remove(self._handlers, index)
            end
        end
        table.clear(self._toRemove)
    end
end

function Signal:DisconnectAll()
    for _, connection in ipairs(self._handlers) do
        connection.Connected = false
    end
    table.clear(self._handlers)
end

function Signal:Destroy()
    self:DisconnectAll()
end

return table.freeze(Signal)
