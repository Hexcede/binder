--!strict
--!optimize 2

local Packages = script.Parent.Parent.Parent

local Signal = require(Packages.Signal)

local Types = require(script.Parent.Parent.Types)

type Signal<T...> = Types.Signal<T...>

type Lifetime = Types.Lifetime

local function OwnedSignal<T...>(_, lifetime: Lifetime): Signal<T...>
    local signal = Signal.new()

    lifetime.Add(function()
        signal:Destroy()
    end)

    return signal
end

return OwnedSignal